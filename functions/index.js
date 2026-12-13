
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');
const { FieldValue, Timestamp } = require('firebase-admin/firestore');

const {
  haversineMeters,
  generateQuest,
  validateQuest,
  adaptDifficulty
} = require('./lib/questGenerator');

admin.initializeApp();

const db = admin.firestore();

const MAX_ACCURACY_M = 50;
const MIN_SECONDS_BETWEEN = 5;
const MAX_CLUES = 12;

// Master's feature: GPS quality thresholds.
const RELIABLE_GPS_M = 20;
const MAX_GENERATOR_GPS_M = 30;

function uidOf(req) {
  if (!req.auth) {
    throw new HttpsError(
      'unauthenticated',
      'Sign in required.'
    );
  }

  return req.auth.uid;
}

// Idempotent, server-authoritative clue completion.
exports.completeClue = onCall(async (req) => {
  const uid = uidOf(req);

  const {
    huntId,
    clueId,
    lat,
    lng,
    accuracy,
    method
  } = req.data || {};

  if (
    ![huntId, clueId].every(
      (s) => typeof s === 'string' && s
    ) ||
    ![lat, lng, accuracy].every(
      (n) => typeof n === 'number' && isFinite(n)
    )
  ) {
    throw new HttpsError(
      'invalid-argument',
      'Missing or invalid fields.'
    );
  }

  if (!['camera', 'manual'].includes(method)) {
    throw new HttpsError(
      'invalid-argument',
      'Unknown method.'
    );
  }

  if (accuracy < 0 || accuracy > MAX_ACCURACY_M) {
    throw new HttpsError(
      'failed-precondition',
      'GPS accuracy too low.'
    );
  }

  const [huntSnap, clueSnap] = await Promise.all([
    db.doc(`hunts/${huntId}`).get(),
    db.doc(`hunts/${huntId}/clues/${clueId}`).get()
  ]);

  if (!huntSnap.exists || !clueSnap.exists) {
    throw new HttpsError(
      'not-found',
      'Hunt or clue not found.'
    );
  }

  const hunt = huntSnap.data();
  const clue = clueSnap.data();

  if (
    hunt.status !== 'published' &&
    hunt.ownerUid !== uid
  ) {
    throw new HttpsError(
      'permission-denied',
      'Hunt not available.'
    );
  }

  const progRef = db.doc(`progress/${uid}_${huntId}`);

  const userSnap = await db.doc(`users/${uid}`).get();

  const displayName =
    (userSnap.exists && userSnap.data().displayName) ||
    'Player';

  return db.runTransaction(async (t) => {
    const progSnap = await t.get(progRef);

    if (!progSnap.exists) {
      throw new HttpsError(
        'failed-precondition',
        'Start the hunt first.'
      );
    }

    const p = progSnap.data();

    if (
      p.status === 'complete' ||
      p.completedClueIds.includes(clueId)
    ) {
      return {
        alreadyCompleted: true,
        status: p.status,
        score: p.score
      };
    }

    if (clue.order !== p.currentClueIndex) {
      throw new HttpsError(
        'failed-precondition',
        'Not the current clue.'
      );
    }

    const now = Timestamp.now();

    const sinceLast =
      (now.toMillis() - p.lastEventAt.toMillis()) / 1000;

    if (sinceLast < MIN_SECONDS_BETWEEN) {
      throw new HttpsError(
        'resource-exhausted',
        'Too fast. Try again in a moment.'
      );
    }

    const dist = haversineMeters(
      lat,
      lng,
      clue.lat,
      clue.lng
    );

    if (dist > clue.radiusMeters) {
      throw new HttpsError(
        'failed-precondition',
        `Too far from the target (${Math.round(dist)} m).`
      );
    }

    const base = method === 'manual' ? 50 : 100;

    const bonus = Math.max(
      0,
      60 - Math.floor(sinceLast / 10)
    );

    const score = p.score + base + bonus;

    const done =
      p.currentClueIndex + 1 >= hunt.clueCount;

    const update = {
      completedClueIds: [
        ...p.completedClueIds,
        clueId
      ],
      currentClueIndex: p.currentClueIndex + 1,
      score,
      lastEventAt: now,
      status: done ? 'complete' : 'active'
    };

    if (done) {
      update.completedAt = now;
    }

    let lbWrite = null;

    if (done) {
      const lbRef = db.doc(
        `leaderboards/${huntId}/entries/${uid}`
      );

      const lb = await t.get(lbRef);

      const durationSeconds = Math.round(
        (now.toMillis() - p.startedAt.toMillis()) / 1000
      );

      if (!lb.exists || score > lb.data().score) {
        lbWrite = {
          lbRef,
          data: {
            displayName,
            score,
            durationSeconds,
            completedAt: now
          }
        };
      }
    }

    t.update(progRef, update);

    if (lbWrite) {
      t.set(lbWrite.lbRef, lbWrite.data);
    }

    return {
      alreadyCompleted: false,
      status: update.status,
      score
    };
  });
});

// Validates a draft and publishes it.
exports.publishHunt = onCall(async (req) => {
  const uid = uidOf(req);

  const { huntId } = req.data || {};

  if (!huntId) {
    throw new HttpsError(
      'invalid-argument',
      'huntId required.'
    );
  }

  const ref = db.doc(`hunts/${huntId}`);
  const snap = await ref.get();

  if (!snap.exists) {
    throw new HttpsError(
      'not-found',
      'Hunt not found.'
    );
  }

  const h = snap.data();

  if (h.ownerUid !== uid) {
    throw new HttpsError(
      'permission-denied',
      'Only the owner can publish.'
    );
  }

  const clues = (
    await ref.collection('clues').orderBy('order').get()
  ).docs.map((d) => ({
    id: d.id,
    ...d.data()
  }));

  if (!h.title || h.title.length > 60) {
    throw new HttpsError(
      'invalid-argument',
      'Title must be 1-60 characters.'
    );
  }

  if (
    clues.length < 1 ||
    clues.length > MAX_CLUES
  ) {
    throw new HttpsError(
      'invalid-argument',
      `A hunt needs 1-${MAX_CLUES} clues.`
    );
  }

  const zones = (
    await db.collection('prohibitedZones').get()
  ).docs.map((d) => d.data());

  const report = validateQuest(
    {
      center: {
        lat: h.centerLat,
        lng: h.centerLng
      },
      radiusMeters: h.radiusMeters,
      difficulty: h.difficulty,
      clues
    },
    zones
  );

  // Manual hunts may have long legs.
  const blocking = report.failures.filter(
    (f) => !f.startsWith('leg_too_long')
  );

  if (blocking.length) {
    throw new HttpsError(
      'failed-precondition',
      `Cannot publish: ${blocking.join(', ')}`
    );
  }

  await ref.update({
    status: 'published',
    clueCount: clues.length,
    updatedAt: FieldValue.serverTimestamp()
  });

  return {
    published: true
  };
});

// Featured AI Logic + Master's feature:
// Bounded quest generation, gameplay personalization,
// GPS-aware adaptation, validation and safe abstention.
exports.generateQuest = onCall(async (req) => {
  const uid = uidOf(req);

  const {
    templateId = 'mixed',
    lat,
    lng,
    radiusMeters = 800,
    difficulty = 2,
    clueCount = 4,
    gpsAccuracy = null
  } = req.data || {};

  const allowedTemplates = [
    'mixed',
    'landmark_trail',
    'sign_hunt',
    'photo_and_find'
  ];

  // Validate all generator inputs.
  if (
    !allowedTemplates.includes(templateId) ||
    !Number.isFinite(lat) ||
    !Number.isFinite(lng) ||
    lat < -90 ||
    lat > 90 ||
    lng < -180 ||
    lng > 180 ||
    !Number.isFinite(radiusMeters) ||
    radiusMeters < 100 ||
    radiusMeters > 3000 ||
    !Number.isInteger(clueCount) ||
    clueCount < 2 ||
    clueCount > 8 ||
    !Number.isInteger(difficulty) ||
    difficulty < 1 ||
    difficulty > 5
  ) {
    throw new HttpsError(
      'invalid-argument',
      'Invalid generator inputs.'
    );
  }

  // Validate GPS accuracy when supplied.
  if (
    gpsAccuracy !== null &&
    (
      !Number.isFinite(gpsAccuracy) ||
      gpsAccuracy < 0
    )
  ) {
    throw new HttpsError(
      'invalid-argument',
      'Invalid GPS accuracy.'
    );
  }

  // Do not generate a quest using unreliable GPS.
  // Return before performing database reads or writes.
  if (
    gpsAccuracy !== null &&
    gpsAccuracy > MAX_GENERATOR_GPS_M
  ) {
    return {
      ok: false,
      reason: 'poor_gps_accuracy',
      adaptedDifficulty: difficulty,
      adaptationReason:
        'Generation paused until GPS accuracy improves.'
    };
  }

  const [
    poiSnap,
    zoneSnap,
    histSnap,
    activeSnap,
    pastReqSnap
  ] = await Promise.all([
    db.collection('poi').get(),

    db.collection('prohibitedZones').get(),

    db.collection('progress')
      .where('uid', '==', uid)
      .where('status', '==', 'complete')
      .limit(20)
      .get(),

    db.collection('progress')
      .where('uid', '==', uid)
      .where('status', '==', 'active')
      .limit(20)
      .get(),

    db.collection('generatedQuests')
      .where('requestUid', '==', uid)
      .limit(30)
      .get()
  ]);

  const pois = poiSnap.docs.map((d) => ({
    id: d.id,
    ...d.data()
  }));

  const zones = zoneSnap.docs.map((d) => d.data());

  // Gameplay history: average seconds per clue.
  let avg = null;

  if (!histSnap.empty) {
    const per = histSnap.docs
      .map((d) => {
        const p = d.data();

        if (
          !p.completedAt ||
          !p.startedAt ||
          !Array.isArray(p.completedClueIds)
        ) {
          return null;
        }

        return (
          (p.completedAt.toMillis() -
            p.startedAt.toMillis()) /
          1000 /
          Math.max(1, p.completedClueIds.length)
        );
      })
      .filter(
        (v) => Number.isFinite(v) && v >= 0
      );

    if (per.length > 0) {
      avg =
        per.reduce((a, b) => a + b, 0) /
        per.length;
    }
  }

  const completed = histSnap.size;

  // Proxy only: active hunts are unfinished,
  // not necessarily permanently abandoned.
  const abandoned = activeSnap.size;

  const abandonRate =
    completed + abandoned
      ? abandoned / (completed + abandoned)
      : 0;

  // Determine preferred theme from past requests.
  const themeCounts = {};

  pastReqSnap.docs.forEach((d) => {
    const t = d.data().templateId;

    if (allowedTemplates.includes(t)) {
      themeCounts[t] = (themeCounts[t] || 0) + 1;
    }
  });

  const preferredTheme =
    Object.entries(themeCounts)
      .sort((a, b) => b[1] - a[1])[0]?.[0] ||
    null;

  // Master's challenge: noise-aware difficulty.
  const moderateNoise =
    gpsAccuracy !== null &&
    gpsAccuracy > RELIABLE_GPS_M;

  const history = {
    completed,
    abandoned,
    abandonRate,
    avgSecondsPerClue: avg,
    preferredTheme
  };

  // If GPS is unavailable, conservatively hold difficulty.
  // Otherwise, apply the shared adaptive policy.
  const adapted =
    gpsAccuracy === null
      ? difficulty
      : adaptDifficulty(difficulty, {
          avgSecondsPerClue: avg,
          abandonRate,
          gpsAccuracy
        });

  let adaptationReason;

  if (gpsAccuracy === null) {
    adaptationReason =
      'GPS quality unavailable; requested difficulty retained.';
  } else if (moderateNoise) {
    adaptationReason =
      'Moderate GPS noise; requested difficulty retained.';
  } else if (adapted > difficulty) {
    adaptationReason =
      'Reliable GPS and gameplay history support a higher difficulty.';
  } else if (adapted < difficulty) {
    adaptationReason =
      'Reliable GPS and gameplay history support a lower difficulty.';
  } else if (avg === null && abandonRate <= 0.5) {
    adaptationReason =
      'Insufficient performance history; requested difficulty retained.';
  } else {
    adaptationReason =
      'Gameplay policy retained the requested difficulty.';
  }

  const usedTemplate =
    templateId === 'mixed' && preferredTheme
      ? preferredTheme
      : templateId;

  // Generate using the adapted difficulty.
  const result = generateQuest(
    {
      templateId: usedTemplate,
      center: {
        lat,
        lng
      },
      radiusMeters,
      difficulty: adapted,
      clueCount,
      seed: Date.now() % 2147483647
    },
    pois,
    zones
  );

  // Record evaluation evidence.
  // Store GPS quality category, not raw accuracy.
  await db.collection('generatedQuests').add({
    requestUid: uid,
    templateId: usedTemplate,

    inputs: {
      lat,
      lng,
      radiusMeters,
      difficulty,
      clueCount,
      adapted,
      history,

      gpsQuality:
        gpsAccuracy === null
          ? 'unknown'
          : moderateNoise
            ? 'moderate_noise'
            : 'reliable',

      adaptationReason
    },

    ok: result.ok,
    reason: result.reason || null,
    validatorReport: result.report || null,
    createdAt: FieldValue.serverTimestamp()
  });

  // Abstain rather than returning an invalid quest.
  if (!result.ok) {
    return {
      ok: false,
      reason: result.reason,
      available: result.available ?? null,
      report: result.report ?? null,
      adaptedDifficulty: adapted,
      adaptationReason
    };
  }

  const q = result.quest;

  const huntRef = db.collection('hunts').doc();
  const batch = db.batch();

  batch.set(huntRef, {
    ownerUid: uid,
    title: `Generated ${usedTemplate} quest`,
    description:
      'Generated from bounded templates and validated.',
    difficulty: adapted,
    status: 'draft',
    centerLat: lat,
    centerLng: lng,
    radiusMeters,
    clueCount: q.clues.length,
    source: 'generated',
    templateId: usedTemplate,
    createdAt: FieldValue.serverTimestamp(),
    updatedAt: FieldValue.serverTimestamp()
  });

  q.clues.forEach((c) => {
    batch.set(
      huntRef.collection('clues').doc(),
      {
        order: c.order,
        text: c.text,
        targetType: c.targetType,
        lat: c.lat,
        lng: c.lng,
        radiusMeters: c.radiusMeters,
        hint: c.hint
      }
    );
  });

  await batch.commit();

  return {
    ok: true,
    huntId: huntRef.id,
    report: result.report,
    adaptedDifficulty: adapted,
    adaptationReason,
    history
  };
});

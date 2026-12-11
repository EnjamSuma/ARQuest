const { onCall, HttpsError } = require('firebase-functions/v2/https');
const admin = require('firebase-admin');
const { FieldValue, Timestamp } = require('firebase-admin/firestore');
const { haversineMeters, generateQuest, validateQuest, adaptDifficulty } = require('./lib/questGenerator');

admin.initializeApp();
const db = admin.firestore();
const MAX_ACCURACY_M = 50;       // server-side hard limit (the client uses a stricter Remote Config value)
const MIN_SECONDS_BETWEEN = 5;   // abuse resistance: no instant back-to-back completions
const MAX_CLUES = 12;

function uidOf(req) {
  if (!req.auth) throw new HttpsError('unauthenticated', 'Sign in required.');
  return req.auth.uid;
}

// Idempotent, server-authoritative clue completion.
exports.completeClue = onCall(async (req) => {
  const uid = uidOf(req);
  const { huntId, clueId, lat, lng, accuracy, method } = req.data || {};
  if (![huntId, clueId].every((s) => typeof s === 'string' && s) || ![lat, lng, accuracy].every((n) => typeof n === 'number' && isFinite(n))) {
    throw new HttpsError('invalid-argument', 'Missing or invalid fields.');
  }
  if (!['camera', 'manual'].includes(method)) throw new HttpsError('invalid-argument', 'Unknown method.');
  if (accuracy > MAX_ACCURACY_M) throw new HttpsError('failed-precondition', 'GPS accuracy too low.');

  const [huntSnap, clueSnap] = await Promise.all([db.doc(`hunts/${huntId}`).get(), db.doc(`hunts/${huntId}/clues/${clueId}`).get()]);
  if (!huntSnap.exists || !clueSnap.exists) throw new HttpsError('not-found', 'Hunt or clue not found.');
  const hunt = huntSnap.data(), clue = clueSnap.data();
  if (hunt.status !== 'published' && hunt.ownerUid !== uid) throw new HttpsError('permission-denied', 'Hunt not available.');

  const progRef = db.doc(`progress/${uid}_${huntId}`);
  const userSnap = await db.doc(`users/${uid}`).get();
  const displayName = (userSnap.exists && userSnap.data().displayName) || 'Player';

  return db.runTransaction(async (t) => {
    const progSnap = await t.get(progRef);
    if (!progSnap.exists) throw new HttpsError('failed-precondition', 'Start the hunt first.');
    const p = progSnap.data();
    if (p.status === 'complete' || p.completedClueIds.includes(clueId)) {
      return { alreadyCompleted: true, status: p.status, score: p.score };
    }
    if (clue.order !== p.currentClueIndex) throw new HttpsError('failed-precondition', 'Not the current clue.');
    const now = Timestamp.now();
    const sinceLast = (now.toMillis() - p.lastEventAt.toMillis()) / 1000;
    if (sinceLast < MIN_SECONDS_BETWEEN) throw new HttpsError('resource-exhausted', 'Too fast. Try again in a moment.');
    const dist = haversineMeters(lat, lng, clue.lat, clue.lng);
    if (dist > clue.radiusMeters) throw new HttpsError('failed-precondition', `Too far from the target (${Math.round(dist)} m).`);

    const base = method === 'manual' ? 50 : 100;
    const bonus = Math.max(0, 60 - Math.floor(sinceLast / 10));
    const score = p.score + base + bonus;
    const done = p.currentClueIndex + 1 >= hunt.clueCount;
    const update = {
      completedClueIds: [...p.completedClueIds, clueId],
      currentClueIndex: p.currentClueIndex + 1,
      score,
      lastEventAt: now,
      status: done ? 'complete' : 'active',
    };
    if (done) update.completedAt = now;
    let lbWrite = null;
    if (done) {
      const lbRef = db.doc(`leaderboards/${huntId}/entries/${uid}`);
      const lb = await t.get(lbRef);
      const durationSeconds = Math.round((now.toMillis() - p.startedAt.toMillis()) / 1000);
      if (!lb.exists || score > lb.data().score) lbWrite = { lbRef, data: { displayName, score, durationSeconds, completedAt: now } };
    }
    t.update(progRef, update);
    if (lbWrite) t.set(lbWrite.lbRef, lbWrite.data);
    return { alreadyCompleted: false, status: update.status, score };
  });
});

// Validates a draft (boundary, prohibited zones, limits) and publishes it.
exports.publishHunt = onCall(async (req) => {
  const uid = uidOf(req);
  const { huntId } = req.data || {};
  if (!huntId) throw new HttpsError('invalid-argument', 'huntId required.');
  const ref = db.doc(`hunts/${huntId}`);
  const snap = await ref.get();
  if (!snap.exists) throw new HttpsError('not-found', 'Hunt not found.');
  const h = snap.data();
  if (h.ownerUid !== uid) throw new HttpsError('permission-denied', 'Only the owner can publish.');
  const clues = (await ref.collection('clues').orderBy('order').get()).docs.map((d) => ({ id: d.id, ...d.data() }));
  if (!h.title || h.title.length > 60) throw new HttpsError('invalid-argument', 'Title must be 1-60 characters.');
  if (clues.length < 1 || clues.length > MAX_CLUES) throw new HttpsError('invalid-argument', `A hunt needs 1-${MAX_CLUES} clues.`);
  const zones = (await db.collection('prohibitedZones').get()).docs.map((d) => d.data());
  const report = validateQuest({ center: { lat: h.centerLat, lng: h.centerLng }, radiusMeters: h.radiusMeters, difficulty: h.difficulty, clues }, zones);
  // Manual hunts may have long legs; only boundary/zone/type problems block publishing.
  const blocking = report.failures.filter((f) => !f.startsWith('leg_too_long'));
  if (blocking.length) throw new HttpsError('failed-precondition', `Cannot publish: ${blocking.join(', ')}`);
  await ref.update({ status: 'published', clueCount: clues.length, updatedAt: FieldValue.serverTimestamp() });
  return { published: true };
});

// Featured AI Logic + Master's feature entry point: bounded generation, validated, saved as a private draft.
exports.generateQuest = onCall(async (req) => {
  const uid = uidOf(req);
  const { templateId = 'mixed', lat, lng, radiusMeters = 800, difficulty = 2, clueCount = 4 } = req.data || {};
  if (![lat, lng].every((n) => typeof n === 'number') || radiusMeters < 100 || radiusMeters > 3000 || clueCount < 2 || clueCount > 8 || difficulty < 1 || difficulty > 5) {
    throw new HttpsError('invalid-argument', 'Invalid generator inputs.');
  }
  const [poiSnap, zoneSnap, histSnap] = await Promise.all([
    db.collection('poi').get(), db.collection('prohibitedZones').get(),
    db.collection('progress').where('uid', '==', uid).where('status', '==', 'complete').limit(20).get(),
  ]);
  const pois = poiSnap.docs.map((d) => ({ id: d.id, ...d.data() }));
  const zones = zoneSnap.docs.map((d) => d.data());
  let avg = null;
  if (!histSnap.empty) {
    const per = histSnap.docs.map((d) => { const p = d.data(); return (p.completedAt.toMillis() - p.startedAt.toMillis()) / 1000 / Math.max(1, p.completedClueIds.length); });
    avg = per.reduce((a, b) => a + b, 0) / per.length;
  }
  const adapted = adaptDifficulty(difficulty, { avgSecondsPerClue: avg });
  const result = generateQuest({ templateId, center: { lat, lng }, radiusMeters, difficulty: adapted, clueCount, seed: Date.now() % 2147483647 }, pois, zones);
  await db.collection('generatedQuests').add({ requestUid: uid, templateId, inputs: { lat, lng, radiusMeters, difficulty, clueCount, adapted }, ok: result.ok, reason: result.reason || null, validatorReport: result.report || null, createdAt: FieldValue.serverTimestamp() });
  if (!result.ok) return { ok: false, reason: result.reason, available: result.available ?? null };

  const q = result.quest;
  const huntRef = db.collection('hunts').doc();
  const batch = db.batch();
  batch.set(huntRef, { ownerUid: uid, title: `Generated ${templateId} quest`, description: 'Generated from bounded templates and validated.', difficulty: adapted, status: 'draft', centerLat: lat, centerLng: lng, radiusMeters, clueCount: q.clues.length, source: 'generated', templateId, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp() });
  q.clues.forEach((c) => batch.set(huntRef.collection('clues').doc(), { order: c.order, text: c.text, targetType: c.targetType, lat: c.lat, lng: c.lng, radiusMeters: c.radiusMeters, hint: c.hint }));
  await batch.commit();
  return { ok: true, huntId: huntRef.id, report: result.report, adaptedDifficulty: adapted };
});

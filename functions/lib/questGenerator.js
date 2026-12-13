
// Pure, testable quest generator, validator,
// baselines and GPS-aware adaptive difficulty.
// No Firebase imports.

const PERMITTED_TYPES = ['landmark', 'sign', 'object'];

const TEMPLATES = {
  landmark_trail: { types: ['landmark'] },
  sign_hunt: { types: ['sign'] },
  photo_and_find: { types: ['landmark', 'object'] },
  mixed: { types: ['landmark', 'sign', 'object'] },
};

function haversineMeters(lat1, lng1, lat2, lng2) {
  const R = 6371000;
  const rad = (d) => (d * Math.PI) / 180;

  const dLat = rad(lat2 - lat1);
  const dLng = rad(lng2 - lng1);

  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(rad(lat1)) *
      Math.cos(rad(lat2)) *
      Math.sin(dLng / 2) ** 2;

  return 2 * R * Math.asin(Math.sqrt(a));
}

function mulberry32(a) {
  return function () {
    a |= 0;
    a = (a + 0x6d2b79f5) | 0;

    let t = Math.imul(a ^ (a >>> 15), 1 | a);

    t =
      (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;

    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// Maximum distance between consecutive clues.
const legCap = (difficulty) =>
  150 + difficulty * 150;

const inAnyZone = (p, zones) =>
  zones.some(
    (z) =>
      haversineMeters(
        p.lat,
        p.lng,
        z.lat,
        z.lng
      ) <= z.radiusMeters
  );

function clueText(p, difficulty) {
  return difficulty <= 2
    ? `Find the ${p.category} called "${p.name}".`
    : `Somewhere near ${p.area || 'here'} there is a ${p.category}. Find it.`;
}

// Quest safety and solvability validator.
function validateQuest(quest, zones) {
  const failures = [];
  const ids = new Set();

  let prohibitedHit = 0;

  const {
    center,
    radiusMeters,
    difficulty,
    clues
  } = quest;

  if (!clues || clues.length < 1) {
    failures.push('no_clues');
  }

  (clues || []).forEach((c, i) => {
    if (!PERMITTED_TYPES.includes(c.targetType)) {
      failures.push(`bad_type:${c.id}`);
    }

    if (ids.has(c.id)) {
      failures.push(`duplicate:${c.id}`);
    }

    ids.add(c.id);

    if (
      haversineMeters(
        center.lat,
        center.lng,
        c.lat,
        c.lng
      ) > radiusMeters
    ) {
      failures.push(`outside_boundary:${c.id}`);
    }

    if (inAnyZone(c, zones)) {
      prohibitedHit++;
      failures.push(`prohibited_zone:${c.id}`);
    }

    if (i > 0) {
      const prev = clues[i - 1];

      if (
        haversineMeters(
          prev.lat,
          prev.lng,
          c.lat,
          c.lng
        ) > legCap(difficulty)
      ) {
        failures.push(`leg_too_long:${c.id}`);
      }
    }
  });

  return {
    solvable: failures.length === 0,
    prohibitedHit,
    failures
  };
}

function toClue(p, i, difficulty) {
  return {
    id: p.id,
    order: i,
    text: clueText(p, difficulty),
    targetType: p.category,
    lat: p.lat,
    lng: p.lng,
    radiusMeters: 30,
    hint: p.area || ''
  };
}

// Featured AI logic: bounded quest generation.
function generateQuest(opts, pois, zones) {
  const {
    templateId,
    center,
    radiusMeters,
    difficulty,
    clueCount,
    seed = 1
  } = opts;

  const tpl = TEMPLATES[templateId];

  if (!tpl) {
    return {
      ok: false,
      reason: 'unknown_template'
    };
  }

  const rng = mulberry32(seed);

  const cand = pois
    .filter((p) => tpl.types.includes(p.category))
    .filter(
      (p) =>
        haversineMeters(
          center.lat,
          center.lng,
          p.lat,
          p.lng
        ) <= radiusMeters
    )
    .filter((p) => !inAnyZone(p, zones))
    .sort(
      (a, b) =>
        haversineMeters(
          center.lat,
          center.lng,
          a.lat,
          a.lng
        ) -
        haversineMeters(
          center.lat,
          center.lng,
          b.lat,
          b.lng
        )
    );

  if (cand.length < clueCount) {
    return {
      ok: false,
      reason: 'insufficient_data',
      available: cand.length
    };
  }

  const route = [
    cand[
      Math.floor(
        rng() * Math.min(3, cand.length)
      )
    ]
  ];

  while (route.length < clueCount) {
    const last = route[route.length - 1];

    const options = cand
      .filter(
        (p) =>
          !route.includes(p) &&
          haversineMeters(
            last.lat,
            last.lng,
            p.lat,
            p.lng
          ) <= legCap(difficulty)
      )
      .sort(
        (a, b) =>
          haversineMeters(
            last.lat,
            last.lng,
            a.lat,
            a.lng
          ) -
          haversineMeters(
            last.lat,
            last.lng,
            b.lat,
            b.lng
          )
      );

    if (!options.length) {
      return {
        ok: false,
        reason: 'no_route'
      };
    }

    route.push(
      options[
        Math.floor(
          rng() * Math.min(3, options.length)
        )
      ]
    );
  }

  const quest = {
    templateId,
    center,
    radiusMeters,
    difficulty,
    clues: route.map(
      (p, i) => toClue(p, i, difficulty)
    )
  };

  const report = validateQuest(quest, zones);

  return report.solvable
    ? {
        ok: true,
        quest,
        report
      }
    : {
        ok: false,
        reason: 'validation_failed',
        report
      };
}

// Baseline 1: random POIs inside the radius.
// No zone filtering or route validation.
// Used only for offline evaluation.
function baselineQuest(opts, pois, seed) {
  const {
    center,
    radiusMeters,
    difficulty,
    clueCount
  } = opts;

  const rng = mulberry32(seed + 9973);

  const cand = pois.filter(
    (p) =>
      haversineMeters(
        center.lat,
        center.lng,
        p.lat,
        p.lng
      ) <= radiusMeters
  );

  if (cand.length < clueCount) {
    return {
      ok: false,
      reason: 'insufficient_data'
    };
  }

  const pool = [...cand];
  const route = [];

  while (route.length < clueCount) {
    route.push(
      pool.splice(
        Math.floor(rng() * pool.length),
        1
      )[0]
    );
  }

  return {
    ok: true,
    quest: {
      templateId: 'random',
      center,
      radiusMeters,
      difficulty,
      clues: route.map(
        (p, i) => toClue(p, i, difficulty)
      )
    }
  };
}

// Baseline 2: deterministic fixed-template quest.
// Same inputs produce the same selected POIs.
// Used only for offline evaluation.
function fixedTemplateQuest(opts, pois) {
  const {
    templateId,
    center,
    radiusMeters,
    difficulty,
    clueCount
  } = opts;

  const tpl = TEMPLATES[templateId];

  if (!tpl) {
    return {
      ok: false,
      reason: 'unknown_template'
    };
  }

  const cand = pois
    .filter((p) => tpl.types.includes(p.category))
    .filter(
      (p) =>
        haversineMeters(
          center.lat,
          center.lng,
          p.lat,
          p.lng
        ) <= radiusMeters
    )
    .sort(
      (a, b) =>
        String(a.id).localeCompare(String(b.id))
    );

  if (cand.length < clueCount) {
    return {
      ok: false,
      reason: 'insufficient_data',
      available: cand.length
    };
  }

  const route = cand.slice(0, clueCount);

  return {
    ok: true,
    quest: {
      templateId,
      center,
      radiusMeters,
      difficulty,
      clues: route.map(
        (p, i) => toClue(p, i, difficulty)
      )
    }
  };
}

// Master's challenge: GPS-aware adaptive difficulty.
function adaptDifficulty(difficulty, history) {
  const requested = Math.max(
    1,
    Math.min(5, difficulty)
  );

  const gpsAccuracy = history?.gpsAccuracy;

  // Hold difficulty when GPS quality is unknown
  // or environmental noise is significant.
  if (
    !Number.isFinite(gpsAccuracy) ||
    gpsAccuracy < 0 ||
    gpsAccuracy > 20
  ) {
    return requested;
  }

  let adapted = requested;

  const avg = history?.avgSecondsPerClue;

  // Performance-based adjustment.
  if (Number.isFinite(avg) && avg >= 0) {
    if (avg < 120) {
      adapted++;
    } else if (avg > 400) {
      adapted--;
    }
  }

  adapted = Math.max(
    1,
    Math.min(5, adapted)
  );

  // Unfinished hunts are a proxy for abandonment.
  if (history?.abandonRate > 0.5) {
    adapted--;
  }

  return Math.max(
    1,
    Math.min(5, adapted)
  );
}

// Export all functions for Firebase,
// evaluation scripts and automated tests.
module.exports = {
  PERMITTED_TYPES,
  TEMPLATES,
  haversineMeters,
  mulberry32,
  legCap,
  inAnyZone,
  validateQuest,
  generateQuest,
  baselineQuest,
  fixedTemplateQuest,
  adaptDifficulty
};

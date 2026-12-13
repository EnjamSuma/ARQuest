
// Master's challenge: SYNTHETIC players only.
// Assumptions, not real-user data.

const fs = require('fs');

const {
  generateQuest,
  haversineMeters,
  adaptDifficulty
} = require('../functions/lib/questGenerator');

const { scenarios } = require('./scenarios.json');

const SEEDS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
const SESSIONS = 40;

const usable = scenarios.filter(
  (s) => s.kind === 'dense' || s.kind === 'medium'
);

function rng(a) {
  return () => {
    a |= 0;
    a = (a + 0x6D2B79F5) | 0;

    let t = Math.imul(a ^ (a >>> 15), 1 | a);

    t =
      (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;

    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

const players = [
  {
    name: 'fast',
    comfortLeg: 650,
    speed: 1.6,
    gpsSd: 5,
    dropout: 0
  },
  {
    name: 'average',
    comfortLeg: 400,
    speed: 1.3,
    gpsSd: 5,
    dropout: 0
  },
  {
    name: 'struggling',
    comfortLeg: 220,
    speed: 0.9,
    gpsSd: 5,
    dropout: 0
  },
  {
    name: 'noisy-gps',
    comfortLeg: 400,
    speed: 1.3,
    gpsSd: 30,
    dropout: 0.2
  }
];

const policies = [
  'fixed-quest',
  'static',
  'adaptive',
  'adaptive-speed',
  'gps-aware-production'
];

function run(policy, p, SEED) {
  const R = rng(SEED + p.name.length * 7);

  let d = 3;
  let completed = 0;
  let abandoned = 0;
  let abstain = 0;
  let frustration = 0;
  let up = 0;
  let down = 0;
  let gpsPaused = 0;
  let prohibitedViolations = 0;

  const seen = new Set();
  const completedHistory = [];
  const unfinishedHistory = [];

  for (let i = 0; i < SESSIONS; i++) {
    const s = usable[i % usable.length];

    const seed =
      policy === 'fixed-quest'
        ? 1
        : i + 1 + SEED * 1000;

    // Synthetic proxy for reported GPS accuracy.
    const gpsAccuracy = p.gpsSd;

    if (policy === 'gps-aware-production') {
      // Mirror the backend GPS rejection threshold.
      if (gpsAccuracy > 30) {
        abstain++;
        gpsPaused++;
        continue;
      }

      const recent = completedHistory.slice(-20);

      const avgSecondsPerClue = recent.length
        ? recent.reduce((a, b) => a + b, 0) /
          recent.length
        : null;

      const completedCount = recent.length;

      const unfinishedCount =
        unfinishedHistory.slice(-20).length;

      const total =
        completedCount + unfinishedCount;

      const abandonRate = total
        ? unfinishedCount / total
        : 0;

      // Use the same adaptive function as Firebase.
      // Keep the requested difficulty fixed at 3
      // to mirror a user retaining the slider value.
      d = adaptDifficulty(3, {
        avgSecondsPerClue,
        abandonRate,
        gpsAccuracy
      });
    }

    const r = generateQuest(
      {
        templateId: 'mixed',
        center: s.center,
        radiusMeters: s.radiusMeters,
        difficulty: d,
        clueCount: 4,
        seed
      },
      s.pois,
      s.zones
    );

    if (!r.ok) {
      abstain++;
      continue;
    }

    prohibitedViolations +=
      r.report.prohibitedHit;

    const cl = r.quest.clues;

    let over = 0;
    let meters = 0;

    for (let k = 1; k < cl.length; k++) {
      const leg = haversineMeters(
        cl[k - 1].lat,
        cl[k - 1].lng,
        cl[k].lat,
        cl[k].lng
      );

      meters += leg;

      if (leg > p.comfortLeg) {
        over++;
      }
    }

    const pFail = Math.min(
      0.8,
      p.gpsSd / 100 + p.dropout
    );

    let failed = 0;

    for (let k = 0; k < cl.length; k++) {
      let t = 0;

      while (R() < pFail && t < 5) {
        failed++;
        t++;
      }
    }

    const seconds =
      meters / p.speed + failed * 20;

    const pace =
      meters / Math.max(1, seconds);

    const done =
      over <= 1 && failed < 6;

    frustration += over + failed;

    seen.add(
      cl.map((c) => c.id).join('|')
    );

    if (done) {
      completed++;
      completedHistory.push(seconds / cl.length);
    } else {
      abandoned++;
      unfinishedHistory.push(true);
    }

    const gpsNoisy = p.gpsSd >= 20;

    // Earlier experimental policy.
    if (policy === 'adaptive') {
      d =
        done && over === 0 && failed === 0
          ? Math.min(5, d + 1)
          : !done || failed >= 3
            ? Math.max(1, d - 1)
            : d;
    }

    // Earlier experimental pace-based policy.
    else if (policy === 'adaptive-speed') {
      const sig =
        !done && !(gpsNoisy && over <= 1)
          ? -1
          : pace >= 1.1 && over === 0
            ? 1
            : pace <= 0.7
              ? -1
              : 0;

      if (sig > 0) {
        up++;
        down = 0;
      } else if (sig < 0) {
        down++;
        up = 0;
      } else {
        up = 0;
        down = 0;
      }

      if (up >= 2) {
        d = Math.min(5, d + 1);
        up = 0;
      }

      if (down >= 2) {
        d = Math.max(1, d - 1);
        down = 0;
      }
    }
  }

  const played = SESSIONS - abstain;

  const pc = (n, dn) =>
    dn
      ? Math.round((1000 * n) / dn) / 10
      : null;

  return {
    policy,
    player: p.name,

    completionPct:
      pc(completed, played),

    frustrationPerSession:
      played
        ? Math.round(
            (100 * frustration) / played
          ) / 100
        : null,

    replayability:
      played
        ? Math.round(
            (100 * seen.size) / played
          ) / 100
        : null,

    failureRatePct:
      pc(abandoned + abstain, SESSIONS),

    finalDifficulty: d,

    gpsPaused,

    prohibitedViolations
  };
}

const keys = [
  'completionPct',
  'frustrationPerSession',
  'replayability',
  'failureRatePct',
  'finalDifficulty',
  'gpsPaused',
  'prohibitedViolations'
];

const avg = (a) =>
  Math.round(
    (100 * a.reduce((x, y) => x + y, 0)) /
      a.length
  ) / 100;

const sd = (a) => {
  const m =
    a.reduce((x, y) => x + y, 0) / a.length;

  return Math.round(
    100 *
      Math.sqrt(
        a.reduce(
          (s, x) => s + (x - m) ** 2,
          0
        ) / a.length
      )
  ) / 100;
};

const out = [];

for (const p of players) {
  for (const pol of policies) {
    const runs = SEEDS.map(
      (s) => run(pol, p, s)
    );

    const row = {
      policy: pol,
      player: p.name
    };

    for (const k of keys) {
      const v = runs
        .map((r) => r[k])
        .filter((x) => x != null);

      row[k] = v.length ? avg(v) : null;

      if (k === 'completionPct') {
        row.completionSd =
          v.length ? sd(v) : null;
      }
    }

    out.push(row);
  }
}

// Controlled GPS degradation and recovery experiment.
// Uses the actual adaptive difficulty function.

const recoveryCases = [
  {
    phase: 'Reliable GPS - fast player',
    gpsAccuracy: 5,
    avgSecondsPerClue: 80,
    abandonRate: 0,
    expectedDifficulty: 4
  },
  {
    phase: 'Moderate GPS noise',
    gpsAccuracy: 25,
    avgSecondsPerClue: 450,
    abandonRate: 0.8,
    expectedDifficulty: 3
  },
  {
    phase: 'Severe GPS noise',
    gpsAccuracy: 45,
    avgSecondsPerClue: 450,
    abandonRate: 0.8,
    expectedDifficulty: 3
  },
  {
    phase: 'GPS recovered',
    gpsAccuracy: 5,
    avgSecondsPerClue: 80,
    abandonRate: 0,
    expectedDifficulty: 4
  },
  {
    phase: 'Reliable GPS - struggling player',
    gpsAccuracy: 5,
    avgSecondsPerClue: 450,
    abandonRate: 0,
    expectedDifficulty: 2
  }
];

const recoveryResults = recoveryCases.map(
  (c) => {
    const paused = c.gpsAccuracy > 30;

    const actualDifficulty = paused
      ? 3
      : adaptDifficulty(3, {
          gpsAccuracy: c.gpsAccuracy,
          avgSecondsPerClue:
            c.avgSecondsPerClue,
          abandonRate: c.abandonRate
        });

    return {
      phase: c.phase,
      gpsAccuracy: c.gpsAccuracy,
      requestedDifficulty: 3,
      actualDifficulty,
      expectedDifficulty:
        c.expectedDifficulty,
      generationAllowed: !paused,
      passed:
        actualDifficulty ===
        c.expectedDifficulty
    };
  }
);

console.log('\nSYNTHETIC PLAYER EVALUATION\n');

console.table(out);

console.log('\nGPS DEGRADATION AND RECOVERY\n');

console.table(recoveryResults);

const recoveryPassed =
  recoveryResults.filter(
    (r) => r.passed
  ).length;

console.log(
  `Recovery checks: ${recoveryPassed}/${recoveryResults.length} passed`
);

fs.writeFileSync(
  __dirname + '/results_policy.json',
  JSON.stringify(
    {
      syntheticOnly: true,
      seeds: SEEDS,
      sessions: SESSIONS,
      totalSimulatedSessions:
        SEEDS.length *
        SESSIONS *
        players.length *
        policies.length,
      players,
      meanResults: out,
      recoveryResults
    },
    null,
    2
  )
);

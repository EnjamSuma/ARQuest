
const test = require('node:test');
const assert = require('node:assert');

const {
  generateQuest,
  validateQuest,
  haversineMeters,
  adaptDifficulty
} = require('../lib/questGenerator');

const center = {
  lat: 33.749,
  lng: -84.388
};

const mk = (
  id,
  dLat,
  dLng,
  category = 'landmark'
) => ({
  id,
  name: id,
  category,
  lat: center.lat + dLat,
  lng: center.lng + dLng
});

const pois = [
  mk('a', 0.0005, 0),
  mk('b', 0.001, 0.0005),
  mk('c', 0.0015, 0.001),
  mk('d', 0.002, 0.001),
  mk('e', -0.001, 0.001)
];

const opts = {
  templateId: 'landmark_trail',
  center,
  radiusMeters: 800,
  difficulty: 3,
  clueCount: 3,
  seed: 7
};

// Existing generator tests.

test('generates a solvable quest from enough POIs', () => {
  const r = generateQuest(opts, pois, []);

  assert.strictEqual(r.ok, true);
  assert.strictEqual(r.report.prohibitedHit, 0);
  assert.strictEqual(r.quest.clues.length, 3);
});

test('abstains with insufficient_data instead of inventing targets', () => {
  const r = generateQuest(
    { ...opts, clueCount: 9 },
    pois,
    []
  );

  assert.strictEqual(r.ok, false);
  assert.strictEqual(r.reason, 'insufficient_data');
});

test('never places clues inside a prohibited zone', () => {
  const zones = [{
    lat: pois[0].lat,
    lng: pois[0].lng,
    radiusMeters: 60
  }];

  const r = generateQuest(opts, pois, zones);

  if (r.ok) {
    r.quest.clues.forEach((c) =>
      assert.notStrictEqual(c.id, 'a')
    );
  }
});

test('validator flags prohibited zone, boundary and duplicate failures', () => {
  const quest = {
    center,
    radiusMeters: 100,
    difficulty: 3,
    clues: [
      {
        id: 'x',
        targetType: 'landmark',
        lat: pois[0].lat,
        lng: pois[0].lng
      },
      {
        id: 'x',
        targetType: 'landmark',
        lat: center.lat + 0.01,
        lng: center.lng
      }
    ]
  };

  const rep = validateQuest(quest, [{
    lat: pois[0].lat,
    lng: pois[0].lng,
    radiusMeters: 50
  }]);

  assert.strictEqual(rep.solvable, false);

  assert.ok(
    rep.failures.some(
      (f) => f.startsWith('prohibited_zone')
    )
  );

  assert.ok(
    rep.failures.some(
      (f) => f.startsWith('outside_boundary')
    )
  );

  assert.ok(
    rep.failures.some(
      (f) => f.startsWith('duplicate')
    )
  );
});

test('haversine: one degree latitude is about 111 km', () => {
  assert.ok(
    Math.abs(
      haversineMeters(0, 0, 1, 0) - 111195
    ) < 200
  );
});

// Master's challenge: adaptive difficulty tests.

test('reliable GPS increases difficulty for fast players', () => {
  const result = adaptDifficulty(3, {
    avgSecondsPerClue: 80,
    abandonRate: 0,
    gpsAccuracy: 5
  });

  assert.strictEqual(result, 4);
});

test('reliable GPS decreases difficulty for struggling players', () => {
  const result = adaptDifficulty(3, {
    avgSecondsPerClue: 450,
    abandonRate: 0,
    gpsAccuracy: 5
  });

  assert.strictEqual(result, 2);
});

test('average performance retains requested difficulty', () => {
  const result = adaptDifficulty(3, {
    avgSecondsPerClue: 250,
    abandonRate: 0,
    gpsAccuracy: 5
  });

  assert.strictEqual(result, 3);
});

test('moderate GPS noise prevents unfair difficulty changes', () => {
  for (const avg of [80, 450]) {
    const result = adaptDifficulty(3, {
      avgSecondsPerClue: avg,
      abandonRate: 0,
      gpsAccuracy: 25
    });

    assert.strictEqual(result, 3);
  }
});

test('GPS noise prevents unfinished-hunt penalty', () => {
  const result = adaptDifficulty(3, {
    avgSecondsPerClue: 450,
    abandonRate: 0.8,
    gpsAccuracy: 25
  });

  assert.strictEqual(result, 3);
});

test('difficulty remains within supported bounds', () => {
  assert.strictEqual(
    adaptDifficulty(5, {
      avgSecondsPerClue: 80,
      abandonRate: 0,
      gpsAccuracy: 5
    }),
    5
  );

  assert.strictEqual(
    adaptDifficulty(1, {
      avgSecondsPerClue: 500,
      abandonRate: 0.8,
      gpsAccuracy: 5
    }),
    1
  );
});

test('missing performance history retains difficulty', () => {
  const result = adaptDifficulty(3, {
    avgSecondsPerClue: null,
    abandonRate: 0,
    gpsAccuracy: 5
  });

  assert.strictEqual(result, 3);
});

test('adaptation resumes after GPS quality recovers', () => {
  const history = {
    avgSecondsPerClue: 80,
    abandonRate: 0
  };

  const noisy = adaptDifficulty(3, {
    ...history,
    gpsAccuracy: 25
  });

  assert.strictEqual(noisy, 3);

  const recovered = adaptDifficulty(noisy, {
    ...history,
    gpsAccuracy: 5
  });

  assert.strictEqual(recovered, 4);
});

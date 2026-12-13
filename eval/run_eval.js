
// Featured AI and Master's feature evaluation:
// Constrained generator vs random and fixed-template baselines.

const fs = require('fs');

const {
  generateQuest,
  baselineQuest,
  fixedTemplateQuest,
  validateQuest
} = require('../functions/lib/questGenerator');

const { scenarios, version } = require('./scenarios.json');

const SEEDS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];

// Jaccard distance measures variation between clue sets.
const jaccardDist = (a, b) => {
  const A = new Set(a);
  const B = new Set(b);

  const i = [...A].filter((x) => B.has(x)).length;

  return 1 - i / (A.size + B.size - i);
};

// Average pairwise novelty.
const novelty = (sets) => {
  if (sets.length < 2) return null;

  let s = 0;
  let n = 0;

  for (let i = 0; i < sets.length; i++) {
    for (let j = i + 1; j < sets.length; j++) {
      s += jaccardDist(sets[i], sets[j]);
      n++;
    }
  }

  return s / n;
};

// Replayability proxy: proportion of distinct clue sets.
const replayability = (sets) => {
  if (!sets.length) return null;

  const unique = new Set(
    sets.map((ids) => JSON.stringify([...ids].sort()))
  );

  return unique.size / sets.length;
};

const tot = {
  gen: {
    runs: 0,
    ok: 0,
    abstain: 0,
    valFail: 0,
    viol: 0
  },
  base: {
    runs: 0,
    produced: 0,
    solvable: 0,
    viol: 0
  },
  fixed: {
    runs: 0,
    produced: 0,
    solvable: 0,
    viol: 0
  }
};

const novGen = [];
const novBase = [];
const novFixed = [];

const replayGen = [];
const replayBase = [];
const replayFixed = [];

const failures = [];

for (const s of scenarios) {
  const opts = {
    templateId: s.templateId,
    center: s.center,
    radiusMeters: s.radiusMeters,
    difficulty: s.difficulty,
    clueCount: s.clueCount
  };

  const gSets = [];
  const bSets = [];
  const fSets = [];

  const gValidSets = [];
  const bValidSets = [];
  const fValidSets = [];

  for (const seed of SEEDS) {
    tot.gen.runs++;
    tot.base.runs++;
    tot.fixed.runs++;

    // 1. Constrained quest generator.
    const g = generateQuest(
      { ...opts, seed },
      s.pois,
      s.zones
    );

    if (g.ok) {
      tot.gen.ok++;
      tot.gen.viol += g.report.prohibitedHit;

      const ids = g.quest.clues.map((c) => c.id);

      gSets.push(ids);
      gValidSets.push(ids);
    } else if (g.reason === 'validation_failed') {
      tot.gen.valFail++;
    } else {
      tot.gen.abstain++;

      if (
        failures.length < 3 &&
        !failures.find((f) => f.scenario === s.id)
      ) {
        failures.push({
          scenario: s.id,
          kind: s.kind,
          reason: g.reason,
          available: g.available == null
            ? null
            : g.available,
          requested: s.clueCount
        });
      }
    }

    // 2. Existing random baseline.
    const b = baselineQuest(opts, s.pois, seed);

    if (b.ok) {
      tot.base.produced++;

      const r = validateQuest(b.quest, s.zones);
      const ids = b.quest.clues.map((c) => c.id);

      if (r.solvable) {
        tot.base.solvable++;
        bValidSets.push(ids);
      }

      tot.base.viol += r.prohibitedHit;
      bSets.push(ids);
    }

    // 3. New deterministic fixed-template baseline.
    const f = fixedTemplateQuest(opts, s.pois);

    if (f.ok) {
      tot.fixed.produced++;

      const r = validateQuest(f.quest, s.zones);
      const ids = f.quest.clues.map((c) => c.id);

      if (r.solvable) {
        tot.fixed.solvable++;
        fValidSets.push(ids);
      }

      tot.fixed.viol += r.prohibitedHit;
      fSets.push(ids);
    }
  }

  // Novelty across produced quests.
  const ng = novelty(gSets);
  const nb = novelty(bSets);
  const nf = novelty(fSets);

  if (ng != null) novGen.push(ng);
  if (nb != null) novBase.push(nb);
  if (nf != null) novFixed.push(nf);

  // Replayability across valid quests only.
  const rg = replayability(gValidSets);
  const rb = replayability(bValidSets);
  const rf = replayability(fValidSets);

  if (rg != null) replayGen.push(rg);
  if (rb != null) replayBase.push(rb);
  if (rf != null) replayFixed.push(rf);
}

const mean = (a) =>
  a.length
    ? Math.round(
        (1000 * a.reduce((x, y) => x + y, 0)) /
        a.length
      ) / 1000
    : null;

const pct = (n, d) =>
  d ? Math.round((1000 * n) / d) / 10 : null;

const results = {
  scenarioSetVersion: version,
  scenarios: scenarios.length,
  runsPerScenario: SEEDS.length,

  generator: {
    solvablePctOfAllRuns:
      pct(tot.gen.ok, tot.gen.runs),

    abstainedPct:
      pct(tot.gen.abstain, tot.gen.runs),

    validationFailedPct:
      pct(tot.gen.valFail, tot.gen.runs),

    solvablePctOfAttempted:
      pct(tot.gen.ok, tot.gen.ok + tot.gen.valFail),

    prohibitedViolations: tot.gen.viol,

    meanNovelty: mean(novGen),

    meanValidQuestReplayability: mean(replayGen)
  },

  baseline: {
    solvablePctOfAllRuns:
      pct(tot.base.solvable, tot.base.runs),

    producedPct:
      pct(tot.base.produced, tot.base.runs),

    prohibitedViolations: tot.base.viol,

    meanNovelty: mean(novBase),

    meanValidQuestReplayability: mean(replayBase)
  },

  fixedTemplateBaseline: {
    solvablePctOfAllRuns:
      pct(tot.fixed.solvable, tot.fixed.runs),

    producedPct:
      pct(tot.fixed.produced, tot.fixed.runs),

    prohibitedViolations: tot.fixed.viol,

    meanNovelty: mean(novFixed),

    meanValidQuestReplayability: mean(replayFixed)
  },

  failureCases: failures
};

fs.writeFileSync(
  __dirname + '/results.json',
  JSON.stringify(results, null, 2)
);

console.log(JSON.stringify(results, null, 2));

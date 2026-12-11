// Featured AI Logic evaluation: generator+validator vs random baseline on the fixed scenario set.
const fs = require('fs');
const { generateQuest, baselineQuest, validateQuest } = require('../functions/lib/questGenerator');
const { scenarios, version } = require('./scenarios.json');
const SEEDS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10];
const jaccardDist = (a, b) => { const A = new Set(a), B = new Set(b); const i = [...A].filter((x) => B.has(x)).length; return 1 - i / (A.size + B.size - i); };
const novelty = (sets) => { if (sets.length < 2) return null; let s = 0, n = 0; for (let i = 0; i < sets.length; i++) for (let j = i + 1; j < sets.length; j++) { s += jaccardDist(sets[i], sets[j]); n++; } return s / n; };

const tot = { gen: { runs: 0, ok: 0, abstain: 0, valFail: 0, viol: 0 }, base: { runs: 0, produced: 0, solvable: 0, viol: 0 } };
const novGen = [], novBase = [], failures = [];
for (const s of scenarios) {
  const opts = { templateId: s.templateId, center: s.center, radiusMeters: s.radiusMeters, difficulty: s.difficulty, clueCount: s.clueCount };
  const gSets = [], bSets = [];
  for (const seed of SEEDS) {
    tot.gen.runs++; tot.base.runs++;
    const g = generateQuest({ ...opts, seed }, s.pois, s.zones);
    if (g.ok) { tot.gen.ok++; tot.gen.viol += g.report.prohibitedHit; gSets.push(g.quest.clues.map((c) => c.id)); }
    else if (g.reason === 'validation_failed') tot.gen.valFail++;
    else {
      tot.gen.abstain++;
      if (failures.length < 3 && !failures.find((f) => f.scenario === s.id)) failures.push({ scenario: s.id, kind: s.kind, reason: g.reason, available: g.available == null ? null : g.available, requested: s.clueCount });
    }
    const b = baselineQuest(opts, s.pois, seed);
    if (b.ok) { tot.base.produced++; const r = validateQuest(b.quest, s.zones); if (r.solvable) tot.base.solvable++; tot.base.viol += r.prohibitedHit; bSets.push(b.quest.clues.map((c) => c.id)); }
  }
  const ng = novelty(gSets), nb = novelty(bSets);
  if (ng != null) novGen.push(ng);
  if (nb != null) novBase.push(nb);
}
const mean = (a) => (a.length ? Math.round((1000 * a.reduce((x, y) => x + y, 0)) / a.length) / 1000 : null);
const pct = (n, d) => (d ? Math.round((1000 * n) / d) / 10 : null);
const results = {
  scenarioSetVersion: version, scenarios: scenarios.length, runsPerScenario: SEEDS.length,
  generator: { solvablePctOfAllRuns: pct(tot.gen.ok, tot.gen.runs), abstainedPct: pct(tot.gen.abstain, tot.gen.runs), validationFailedPct: pct(tot.gen.valFail, tot.gen.runs), solvablePctOfAttempted: pct(tot.gen.ok, tot.gen.ok + tot.gen.valFail), prohibitedViolations: tot.gen.viol, meanNovelty: mean(novGen) },
  baseline: { solvablePctOfAllRuns: pct(tot.base.solvable, tot.base.runs), producedPct: pct(tot.base.produced, tot.base.runs), prohibitedViolations: tot.base.viol, meanNovelty: mean(novBase) },
  failureCases: failures,
};
fs.writeFileSync(__dirname + '/results.json', JSON.stringify(results, null, 2));
console.log(JSON.stringify(results, null, 2));

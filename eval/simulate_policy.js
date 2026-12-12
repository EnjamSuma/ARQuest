// Master's challenge: SYNTHETIC players only. Assumptions, not real-user data.
const fs = require('fs');
const { generateQuest, haversineMeters } = require('../functions/lib/questGenerator');
const { scenarios } = require('./scenarios.json');

const SEED = 42, SESSIONS = 40;
const usable = scenarios.filter((s) => s.kind === 'dense' || s.kind === 'medium');
function rng(a) { return () => { a |= 0; a = (a + 0x6D2B79F5) | 0; let t = Math.imul(a ^ (a >>> 15), 1 | a); t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t; return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

// comfortLeg: longest leg (m) the player tolerates; speed m/s; gpsSd: GPS noise (m); dropout: chance of signal loss per attempt.
const players = [
  { name: 'fast', comfortLeg: 650, speed: 1.6, gpsSd: 5, dropout: 0 },
  { name: 'average', comfortLeg: 400, speed: 1.3, gpsSd: 5, dropout: 0 },
  { name: 'struggling', comfortLeg: 220, speed: 0.9, gpsSd: 5, dropout: 0 },
  { name: 'noisy-gps', comfortLeg: 400, speed: 1.3, gpsSd: 30, dropout: 0.2 },
];

function run(policy, p) {
  const R = rng(SEED + p.name.length * 7);
  let d = 3, completed = 0, abandoned = 0, abstain = 0, frustration = 0, up = 0, down = 0;
  const seen = new Set();
  for (let i = 0; i < SESSIONS; i++) {
    const s = usable[i % usable.length];
    const seed = policy === 'fixed-quest' ? 1 : i + 1;               // baseline 1: the same quest every time
    const r = generateQuest({ templateId: 'mixed', center: s.center, radiusMeters: s.radiusMeters, difficulty: d, clueCount: 4, seed }, s.pois, s.zones);
    if (!r.ok) { abstain++; continue; }
    const cl = r.quest.clues;
    let over = 0, meters = 0;
    for (let k = 1; k < cl.length; k++) { const leg = haversineMeters(cl[k - 1].lat, cl[k - 1].lng, cl[k].lat, cl[k].lng); meters += leg; if (leg > p.comfortLeg) over++; }
    const pFail = Math.min(0.8, p.gpsSd / 100 + p.dropout);          // GPS noise causes failed attempts
    let failed = 0;
    for (let k = 0; k < cl.length; k++) { let t = 0; while (R() < pFail && t < 5) { failed++; t++; } }
    const seconds = meters / p.speed + failed * 20;
    const pace = meters / Math.max(1, seconds);                      // m/s the app could observe
    const done = over <= 1 && failed < 6;
    frustration += over + failed;
    seen.add(cl.map((c) => c.id).join('|'));
    if (done) completed++; else abandoned++;
    const gpsNoisy = p.gpsSd >= 20;                                  // the app can see the reported GPS accuracy

    if (policy === 'adaptive') {                                     // naive: reacts to every signal, including GPS noise
      d = done && over === 0 && failed === 0 ? Math.min(5, d + 1) : !done || failed >= 3 ? Math.max(1, d - 1) : d;
    } else if (policy === 'adaptive-speed') {                        // pace-based, hysteresis, ignores GPS-noise failures
      const sig = !done && !(gpsNoisy && over <= 1) ? -1 : pace >= 1.1 && over === 0 ? 1 : pace <= 0.7 ? -1 : 0;
      if (sig > 0) { up++; down = 0; } else if (sig < 0) { down++; up = 0; } else { up = 0; down = 0; }
      if (up >= 2) { d = Math.min(5, d + 1); up = 0; }
      if (down >= 2) { d = Math.max(1, d - 1); down = 0; }
    }
  }
  const played = SESSIONS - abstain;
  const pc = (n, dn) => (dn ? Math.round((1000 * n) / dn) / 10 : null);
  return { policy, player: p.name, completionPct: pc(completed, played), frustrationPerSession: played ? Math.round((100 * frustration) / played) / 100 : null, replayability: played ? Math.round((100 * seen.size) / played) / 100 : null, failureRatePct: pc(abandoned + abstain, SESSIONS), finalDifficulty: d };
}

const out = [];
for (const p of players) for (const pol of ['fixed-quest', 'static', 'adaptive', 'adaptive-speed']) out.push(run(pol, p));
console.table(out);
fs.writeFileSync(__dirname + '/results_policy.json', JSON.stringify({ seed: SEED, sessions: SESSIONS, players, results: out }, null, 2));
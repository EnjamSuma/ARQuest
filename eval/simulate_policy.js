// Master's challenge starter: static vs adaptive difficulty on SYNTHETIC players. Assumptions, not real-user data.
const { generateQuest, haversineMeters } = require('../functions/lib/questGenerator');
const { scenarios } = require('./scenarios.json');
const usable = scenarios.filter((s) => s.kind === 'dense' || s.kind === 'medium');
const players = [{ name: 'fast', comfortLeg: 650 }, { name: 'average', comfortLeg: 400 }, { name: 'struggling', comfortLeg: 220 }];
const SESSIONS = 40;

function run(policy, player) {
  let d = 3, completed = 0, frustration = 0, abstain = 0; const seen = new Set();
  for (let i = 0; i < SESSIONS; i++) {
    const s = usable[i % usable.length];
    const r = generateQuest({ templateId: 'mixed', center: s.center, radiusMeters: s.radiusMeters, difficulty: d, clueCount: 4, seed: i + 1 }, s.pois, s.zones);
    if (!r.ok) { abstain++; continue; }
    const cl = r.quest.clues;
    let over = 0;
    for (let k = 1; k < cl.length; k++) if (haversineMeters(cl[k - 1].lat, cl[k - 1].lng, cl[k].lat, cl[k].lng) > player.comfortLeg) over++;
    frustration += over; seen.add(cl.map((c) => c.id).join('|'));
    const done = over <= 1; if (done) completed++;
    if (policy === 'adaptive') d = done && over === 0 ? Math.min(5, d + 1) : done ? d : Math.max(1, d - 1);
  }
  const played = SESSIONS - abstain;
  return { policy, player: player.name, completionPct: Math.round((1000 * completed) / played) / 10, meanFrustrationPerSession: Math.round((100 * frustration) / played) / 100, distinctQuests: seen.size, abstained: abstain };
}
const out = [];
for (const p of players) for (const pol of ['static', 'adaptive']) out.push(run(pol, p));
console.table(out);

// Deterministic generator for the fixed evaluation set (20 scenarios). Re-run only if you change the design.
const fs = require('fs');
const { mulberry32 } = require('../functions/lib/questGenerator');
const rng = mulberry32(2026), center = { lat: 33.749, lng: -84.388 };
const cats = ['landmark', 'sign', 'object'], templates = ['landmark_trail', 'sign_hunt', 'photo_and_find', 'mixed'];
const off = (m, th) => ({ lat: center.lat + (m * Math.cos(th)) / 111320, lng: center.lng + (m * Math.sin(th)) / (111320 * Math.cos((center.lat * Math.PI) / 180)) });
const kinds = [].concat(Array(6).fill('dense'), Array(5).fill('medium'), Array(4).fill('sparse'), Array(3).fill('zoned'), Array(2).fill('tiny'));
const scenarios = kinds.map((kind, i) => {
  const radiusMeters = kind === 'tiny' ? 150 : kind === 'medium' || kind === 'sparse' ? 800 : 1000;
  const n = kind === 'dense' || kind === 'zoned' ? 70 : kind === 'tiny' ? 40 : kind === 'medium' ? 25 : 3;
  const pois = Array.from({ length: n }, (_, k) => {
    const p = off(radiusMeters * 1.1 * Math.sqrt(rng()), rng() * 2 * Math.PI);
    return { id: `s${i}_p${k}`, name: `POI ${i}-${k}`, category: cats[Math.floor(rng() * 3)], area: `zone ${Math.floor(rng() * 5)}`, ...p };
  });
  const zones = kind === 'zoned' ? [{ ...off(200, rng() * 6.28), radiusMeters: 350 }, { ...off(500, rng() * 6.28), radiusMeters: 250 }] : [];
  return { id: `scn${String(i + 1).padStart(2, '0')}`, kind, templateId: templates[i % 4], difficulty: (i % 5) + 1, clueCount: kind === 'sparse' ? 5 : 3 + (i % 4), center, radiusMeters, pois, zones };
});
fs.writeFileSync(__dirname + '/scenarios.json', JSON.stringify({ version: 1, scenarios }, null, 1));
console.log(`Wrote ${scenarios.length} scenarios`);

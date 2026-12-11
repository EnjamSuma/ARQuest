// Scatter synthetic demo POIs around YOUR test location (emulator or a dev project).
// Usage: node scripts/seed.js <lat> <lng> [count]
// Emulator: set FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 first. Real project: set GOOGLE_APPLICATION_CREDENTIALS.
const admin = require('firebase-admin');
const { mulberry32 } = require('../lib/questGenerator');
const [lat, lng, count = '30'] = process.argv.slice(2);
if (!lat || !lng) { console.error('Usage: node scripts/seed.js <lat> <lng> [count]'); process.exit(1); }
admin.initializeApp({ projectId: process.env.GCLOUD_PROJECT || 'demo-arquest' });
const db = admin.firestore();
(async () => {
  const rng = mulberry32(42), cats = ['landmark', 'sign', 'object'], batch = db.batch();
  for (let i = 0; i < Number(count); i++) {
    const r = 600 * Math.sqrt(rng()), th = rng() * 2 * Math.PI;
    batch.set(db.collection('poi').doc(`demo_${i}`), {
      name: `Demo ${cats[i % 3]} ${i}`, category: cats[i % 3], area: 'near your test location',
      lat: Number(lat) + (r * Math.cos(th)) / 111320,
      lng: Number(lng) + (r * Math.sin(th)) / (111320 * Math.cos((Number(lat) * Math.PI) / 180)),
    });
  }
  await batch.commit();
  console.log(`Seeded ${count} demo POIs. Replace them with real places for the final demo.`);
})();

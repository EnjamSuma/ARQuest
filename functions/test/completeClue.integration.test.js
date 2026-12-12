process.env.FIRESTORE_EMULATOR_HOST = '127.0.0.1:8080';
process.env.GCLOUD_PROJECT = 'mad-arquest';
const test = require('node:test');
const assert = require('node:assert');
const admin = require('firebase-admin');
const { Timestamp } = require('firebase-admin/firestore');
admin.initializeApp({ projectId: 'mad-arquest' });
const db = admin.firestore();

const FN = 'http://127.0.0.1:5001/mad-arquest/us-central1/completeClue';
const LAT = 40.7768063, LNG = -74.0342356;

async function signUp() {
  const email = `t${Date.now()}${Math.floor(Math.random() * 1e6)}@test.com`;
  const r = await fetch('http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signUp?key=fake', {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email, password: 'secret12', returnSecureToken: true }),
  });
  const j = await r.json();
  return { uid: j.localId, token: j.idToken };
}
async function call(token, data) {
  const r = await fetch(FN, { method: 'POST', headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${token}` }, body: JSON.stringify({ data }) });
  return r.json();
}
async function setup(uid, { secondsAgo = 60, index = 0, completed = [] } = {}) {
  const huntRef = db.collection('hunts').doc();
  await huntRef.set({ ownerUid: 'someone-else', status: 'published', clueCount: 2, title: 't' });
  const c0 = huntRef.collection('clues').doc(), c1 = huntRef.collection('clues').doc();
  await c0.set({ order: 0, lat: LAT, lng: LNG, radiusMeters: 30, targetType: 'sign' });
  await c1.set({ order: 1, lat: LAT + 0.001, lng: LNG, radiusMeters: 30, targetType: 'sign' });
  await db.doc(`progress/${uid}_${huntRef.id}`).set({
    uid, huntId: huntRef.id, currentClueIndex: index, completedClueIds: completed.map((n) => [c0, c1][n].id),
    score: 0, status: 'active', startedAt: Timestamp.now(),
    lastEventAt: Timestamp.fromMillis(Date.now() - secondsAgo * 1000),
  });
  return { huntId: huntRef.id, c0: c0.id, c1: c1.id };
}
const body = (h, clueId, over = {}) => ({ huntId: h, clueId, lat: LAT, lng: LNG, accuracy: 10, method: 'manual', ...over });

test('accepts a valid completion', async () => {
  const u = await signUp(); const h = await setup(u.uid);
  const r = await call(u.token, body(h.huntId, h.c0));
  assert.strictEqual(r.result?.alreadyCompleted, false);
  assert.ok(r.result.score >= 50);
});
test('rejects too far from the target', async () => {
  const u = await signUp(); const h = await setup(u.uid);
  const r = await call(u.token, body(h.huntId, h.c0, { lat: LAT + 0.01 }));
  assert.strictEqual(r.error?.status, 'FAILED_PRECONDITION');
});
test('rejects the wrong clue order', async () => {
  const u = await signUp(); const h = await setup(u.uid);
  const r = await call(u.token, body(h.huntId, h.c1, { lat: LAT + 0.001 }));
  assert.strictEqual(r.error?.status, 'FAILED_PRECONDITION');
});
test('rejects a completion that is too fast', async () => {
  const u = await signUp(); const h = await setup(u.uid, { secondsAgo: 0 });
  const r = await call(u.token, body(h.huntId, h.c0));
  assert.strictEqual(r.error?.status, 'RESOURCE_EXHAUSTED');
});
test('duplicate submit does not award points twice', async () => {
  const u = await signUp(); const h = await setup(u.uid, { index: 1, completed: [0] });
  const r = await call(u.token, body(h.huntId, h.c0));
  assert.strictEqual(r.result?.alreadyCompleted, true);
});
test('rejects poor GPS accuracy', async () => {
  const u = await signUp(); const h = await setup(u.uid);
  const r = await call(u.token, body(h.huntId, h.c0, { accuracy: 80 }));
  assert.strictEqual(r.error?.status, 'FAILED_PRECONDITION');
});
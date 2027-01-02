// node --test records.test.js   (the loads need the Firestore emulator; test/rules runs them)
const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');
const zlib = require('zlib');
const admin = require('firebase-admin');
const { FileRecords, stamped, KEY } = require('./records');

test('every write to a file record is stamped, or loads would miss it', () => {
  // Each script's writes: batch/bulk updates and sets, and doc.ref.update.
  const expected = { 'acad-drive-master.js': 4, 'enrich.js': 2, 'library.js': 1 };
  for (const file of fs.readdirSync(__dirname).filter((f) => f.endsWith('.js') && !f.endsWith('.test.js') && f !== 'records.js')) {
    const code = fs.readFileSync(path.join(__dirname, file), 'utf8');
    const writes = code.match(/(batch|writer)\.(update|set|create)\([^;]*?,\s*stamped\(|\.(update|set)\(stamped\(/g) ?? [];
    assert.strictEqual(writes.length, expected[file] ?? 0, file);
    // One that isn't stamped is either the pins on a drive's own entry, or a mistake.
    const plain = (code.match(/(batch|writer)\.(update|set|create)\((?![^;]*?,\s*stamped\()|(ref|doc\([^)]*\))\.(update|set)\((?!stamped\()/g) ?? []).length;
    assert.strictEqual(plain, file === 'acad-drive-master.js' ? 1 : 0, `${file} writes a record without stamped()`);
  }
});

const skip = !process.env.FIRESTORE_EMULATOR_HOST && 'needs the Firestore emulator';
const db = skip ? null : admin.initializeApp({ projectId: 'tabulr-records-test' }, 'records').firestore();
const col = db?.collection('acad_drives_files');
const store = () => { const kept = new Map(); return { kept, puts: 0, get: async (k) => kept.get(k) ?? null, async put(k, b) { this.puts++; kept.set(k, b); } }; };
const quiet = (r2, logs = [], full = false) => new FileRecords(db, r2, { full, log: (l) => logs.push(l) });
const wipe = async () => { for (const d of await col.listDocuments()) await d.delete(); };
const truth = async () => (await col.get()).docs.map((d) => [d.id, d.data()]);
const seen = (snap) => snap.docs.map((d) => [d.id, d.data()]);

test('a load is the same as reading everything, whatever two machines did', { skip, timeout: 60_000 }, async () => {
  await wipe();
  let seed = 7;
  const rnd = (n) => (seed = (seed * 48271) % 2147483647) % n;
  for (let i = 0; i < 40; i++) await col.doc(`f${i}`).set({ name: `n${i}`, size: i, uploadedAt: new admin.firestore.Timestamp(i, 5) }); // from before stamps
  const r2 = store(), logs = [];
  let machines = [quiet(r2, logs), quiet(r2, logs)];
  assert.deepStrictEqual(seen(await machines[0].load({ save: true })), await truth());
  for (let step = 0; step < 60; step++) {
    const id = `f${rnd(50)}`, m = machines[rnd(2)];
    const what = rnd(5);
    if (what === 0) await col.doc(id).set(stamped({ name: `new${step}`, course_codes: ['CS F211'] }), { merge: true });
    if (what === 1 && (await col.doc(id).get()).exists) await col.doc(id).update(stamped({ duplicateOf: 'private' }));
    if (what === 2 && (await col.doc(id).get()).exists) await col.doc(id).update(stamped({ duplicateOf: admin.firestore.FieldValue.delete() }));
    if (what === 3) { await col.doc(id).delete(); if (rnd(2)) m.forget(id); }
    if (what === 4) machines[rnd(2)] = quiet(r2, logs); // a fresh process
    if (rnd(3) === 0) assert.deepStrictEqual(seen(await m.load({ save: rnd(2) === 0 })), await truth(), `step ${step}`);
  }
  for (const m of machines) assert.deepStrictEqual(seen(await m.load()), await truth());
  assert.ok(logs.some((l) => /changed since/.test(l)) && logs.some((l) => /reading all of them/.test(l)), 'the run met both paths');
});

test('a later run reads only what changed, and a dry run saves nothing', { skip }, async () => {
  await wipe();
  for (let i = 0; i < 30; i++) await col.doc(`f${i}`).set({ name: `n${i}` });
  const r2 = store(), logs = [];
  await quiet(r2, logs).load();
  assert.strictEqual(r2.puts, 0);
  await quiet(r2, logs).load({ save: true });
  assert.strictEqual(r2.puts, 1);
  logs.length = 0;
  await col.doc('f3').update(stamped({ name: 'moved' }));
  const next = quiet(r2, logs);
  await next.load({ save: true });
  assert.deepStrictEqual(logs, ['File records: 30 saved, 1 changed since']);
  await next.load({ save: true }); // nothing new: nothing to write back
  assert.strictEqual(r2.puts, 2);
  // --full ignores the copy once, and then works as usual.
  logs.length = 0;
  const full = quiet(r2, logs, true);
  await full.load(); await full.load();
  assert.deepStrictEqual(logs, ['File records: read all 30', 'File records: 30 saved, 0 changed since']);
});

test('a file hidden or deleted behind its back means a full read', { skip }, async () => {
  await wipe();
  for (let i = 0; i < 5; i++) await col.doc(`f${i}`).set({ name: `n${i}` });
  const r2 = store(), logs = [];
  await quiet(r2, logs).load({ save: true });
  await col.doc('f1').update({ duplicateOf: 'private' }); // from the console, say: no stamp
  assert.strictEqual((await quiet(r2, logs).load()).docs.find((d) => d.id === 'f1').data().duplicateOf, 'private');
  await quiet(r2, logs).load({ save: true });
  await col.doc('f2').delete();
  assert.strictEqual((await quiet(r2, logs).load()).size, 4);
  assert.strictEqual(logs.filter((l) => /reading all of them/.test(l)).length, 3);
});

test('a damaged, old or unreachable copy is not trusted', { skip }, async () => {
  await wipe();
  await col.doc('a').set({ name: 'x', at: new admin.firestore.Timestamp(9, 9), deep: { list: [{ at: new admin.firestore.Timestamp(1, 2) }] } });
  const r2 = store();
  await quiet(r2).load({ save: true });
  const good = r2.kept.get(KEY), text = zlib.gunzipSync(good).toString();
  for (const bad of [Buffer.from('not gzip'), good.subarray(0, good.length - 9), zlib.gzipSync(text.split('\n')[0]), zlib.gzipSync(text.replace('"v":1', '"v":2'))]) {
    const logs = [];
    r2.kept.set(KEY, bad);
    assert.deepStrictEqual(seen(await quiet(r2, logs).load()), await truth());
    assert.match(logs[0], /unusable/);
  }
  const logs = [];
  assert.deepStrictEqual(seen(await quiet({ get: async () => { throw new Error('no network'); } }, logs).load()), await truth());
  r2.kept.set(KEY, zlib.gzipSync(text.replace(/"fullAt":\d+/, `"fullAt":${Date.now() - 36 * 864e5}`)));
  await quiet(r2, logs).load();
  assert.deepStrictEqual(logs.filter((l) => /read all/.test(l)).length, 2);
});

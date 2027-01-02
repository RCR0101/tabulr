// node --test workers/acad-drives/test
import test from 'node:test';
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

registerHooks({
  resolve: (s, ctx, next) => (s === 'cloudflare:workers'
    ? { shortCircuit: true, url: 'data:text/javascript,export class DurableObject{constructor(c,e){this.ctx=c;this.env=e}}' }
    : next(s, ctx)),
});
const { default: worker, signFileToken, verifyFileToken, userIdFor, contain, overDaily, isBlocked, isPublished, Meter } = await import('../src/index.js');
const { DAILY } = await import('../src/meter.js');

const S = 'secret';
globalThis.fetch = async url => {
  assert.match(String(url), /projects\/switch-fixture.*app_config/);
  return Response.json({fields: { drive_files_off: { booleanValue: String(url).includes('fixture-paused') } }});
};

test('a signed file token names its user until it expires', async () => {
  const t = await signFileToken('f20220123H', S, { now: 0 });
  assert.equal(await verifyFileToken(t, S, 'a.pdf', 1000), 'f20220123H');
  assert.equal(await verifyFileToken(t, S, 'a.pdf', 25 * 3600 * 1000), null);
});

test('an email with dots still gets working links', async () => {
  assert.equal(await verifyFileToken(await signFileToken('first.lastH', S), S, 'a.pdf'), 'first.lastH');
});

test('a token for one file opens only that file', async () => {
  const t = await signFileToken('f20220123H', S, { path: 'd/a b.pdf' });
  assert.equal(await verifyFileToken(t, S, 'd/a b.pdf'), 'f20220123H');
  assert.equal(await verifyFileToken(t, S, 'd/other.pdf'), null);
  assert.equal(await verifyFileToken(t, S), null);
});

test('a token cannot be moved to another user or forged', async () => {
  const [, exp, sig] = (await signFileToken('f20220123H', S)).split('.');
  assert.equal(await verifyFileToken(`f20229999H.${exp}.${sig}`, S, 'a'), null);
  assert.equal(await verifyFileToken(`f20220123H.${Number(exp) + 999}.${sig}`, S, 'a'), null);
  assert.equal(await verifyFileToken(await signFileToken('f20220123H', 'other'), S, 'a'), null);
  assert.equal(await verifyFileToken('', S, 'a'), null);
  assert.equal(await verifyFileToken(await signFileToken('x', S), undefined, 'a'), null);
});

test('only verified Google sign-ins get a user id', () => {
  const g = { firebase: { sign_in_provider: 'google.com' }, email_verified: true };
  assert.equal(userIdFor({ ...g, email: 'f20220123@hyderabad.bits-pilani.ac.in', sub: 'u' }), 'f20220123H');
  assert.equal(userIdFor({ ...g, email: 'a@gmail.com', sub: 'u1' }), 'ext_u1');
  assert.equal(userIdFor({ firebase: { sign_in_provider: 'google.com' }, email_verified: false, email: 'a@gmail.com', sub: 'u1' }), null);
  assert.equal(userIdFor({ firebase: { sign_in_provider: 'anonymous' }, email_verified: true, email: 'a@gmail.com', sub: 'u1' }), null);
});

test('contributed files cannot run script; PDFs and images open as before', () => {
  const h = (key, type) => { const x = new Headers(type ? { 'Content-Type': type } : {}); contain(x, key); return x; };
  for (const [k, t] of [['a.html'], ['a.html', 'text/html'], ['a.svg', 'image/svg+xml'], ['a.xml'], ['noext'], ['a.pdf', 'text/html']]) {
    assert.equal(h(k, t).get('Content-Security-Policy'), 'sandbox', `${k} ${t}`);
  }
  for (const k of ['a.pdf', 'A.PDF', 'b.png']) {
    assert.equal(h(k).get('Content-Security-Policy'), null);
    assert.equal(h(k).get('X-Content-Type-Options'), 'nosniff');
  }
  assert.equal(h('A.PDF').get('Content-Type'), 'application/pdf');
  // Stored as plain bytes: shown, not downloaded. HTML gets no such help.
  assert.equal(h('a.pdf', 'application/octet-stream').get('Content-Type'), 'application/pdf');
  assert.equal(h('a.pdf', 'application/octet-stream').get('Content-Security-Policy'), null);
  assert.equal(h('a.html', 'application/octet-stream').get('Content-Security-Policy'), 'sandbox');
});

test('a day\'s use is counted per person and for everyone', async () => {
  const store = new Map();
  const ctx = { storage: { get: async (k) => structuredClone(store.get(k)), put: async (k, v) => store.set(k, structuredClone(v)) } };
  let meter = new Meter(ctx, {});
  for (let i = 0; i < DAILY.file; i++) assert.equal(await meter.take('a', 'file'), null);
  assert.equal(await meter.take('a', 'file'), 'you');
  assert.equal(await meter.take('a', 'meta'), null); // browsing still works
  assert.equal(await meter.take('b', 'file'), null);
  meter = new Meter(ctx, {}); // evicted and started again
  assert.equal(await meter.take('a', 'file'), 'you');
  assert.deepEqual((await meter.left('b')).files, { left: DAILY.file - 1, of: DAILY.file });
  const counted = DAILY.everyone - (await meter.left('b')).everyone.left; // may trail by nine after a restart
  assert.ok(counted <= DAILY.file + 2 && counted > DAILY.file + 2 - 10, `${counted}`);
  store.set('total', DAILY.everyone);
  assert.equal(await new Meter(ctx, {}).take('c', 'file'), 'everyone');
  store.set('day', '2020-01-01');
  assert.equal(await new Meter(ctx, {}).take('a', 'file'), null);
});

test('a refusal is remembered, and a broken counter lets people in', async () => {
  let asked = 0;
  const env = (take) => ({ METER: { idFromName: () => 0, get: () => ({ take: async () => { asked++; return take(); } }) } });
  assert.equal(await overDaily(env(() => 'you'), 'z', 'file'), 'you');
  assert.equal(await overDaily(env(() => 'you'), 'z', 'file'), 'you');
  assert.equal(asked, 1);
  assert.equal(await overDaily(env(() => { throw new Error('down'); }), 'y', 'file'), null);
});

/** The Worker over a bucket that, like R2, finds an object under any Unicode spelling of its key. */
async function site(objects, list, project = 'switch-fixture') {
  const stored = new Map(Object.entries(objects).map(([k, v]) => [k.normalize('NFC'), v]));
  const env = {
    FILE_SECRET: S, FIREBASE_PROJECT_ID: project,
    FILE_LIMIT: { limit: async () => ({ success: true }) }, META_LIMIT: { limit: async () => ({ success: true }) },
    METER: { idFromName: () => 0, get: () => ({ take: async () => null }) },
    BUCKET: { get: async (k) => {
      if (k === 'tabulr_private/published.json') return {
        json: () => Promise.all([...stored.keys()].filter(key => !key.includes('unlisted')).map(hashOf)),
      };
      if (k === 'tabulr_private/blocked.json') return list();
      const body = stored.get(k.normalize('NFC'));
      return body ? { body, size: body.length, httpEtag: '"e"', writeHttpMetadata() {} } : null;
    } },
  };
  const t = encodeURIComponent(await signFileToken('f20230001H', S));
  const call = async (path, init) => (await worker.fetch(new Request(`https://x/${path}?t=${t}`, init), env, { waitUntil() {} })).status;
  return Object.assign(call, { env });
}
const hashOf = async (p) => (await import('node:crypto')).createHash('sha256').update(p.normalize('NFC')).digest('hex').slice(0, 16);

// First: the list is remembered once read, for every later test in this file.
test('no file opens until the list of hidden files has been read once', async (t) => {
  const logged = [];
  t.mock.method(console, 'error', (m) => logged.push(m));
  let list = async () => { throw new Error('down'); };
  const get = await site({ 'tabulr_drives/notes.pdf': 'NOTES' }, () => list());
  assert.equal(await get('tabulr_drives/notes.pdf'), 503);
  list = async () => null;
  assert.equal(await get('tabulr_drives/notes.pdf'), 503);
  assert.match(logged[0], /unreadable/);
  assert.match(logged[1], /missing/);
  list = async () => ({ json: async () => [] }); // nothing hidden is a list too
  assert.equal(await get('tabulr_drives/notes.pdf'), 200);
});

test('a hidden file stays shut under every spelling of its address', async (t) => {
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() + 3_600_000 }); // the list above is stale
  const marks = 'tabulr_drives/K1/marks \u00e9.xlsx';
  const list = [await hashOf(marks)];
  const get = await site({ [marks]: 'MARKS', 'tabulr_drives/K1/notes \u00e9.pdf': 'NOTES' }, async () => ({ json: async () => list }));
  const url = encodeURI(marks);
  for (const init of [{}, { method: 'HEAD' }, { headers: { Range: 'bytes=0-1' } }]) assert.equal(await get(url, init), 404);
  assert.equal(await get(encodeURI(marks.normalize('NFD'))), 404);
  assert.equal(await get(encodeURI(marks.replace('K', '\u212a'))), 404); // Kelvin sign
  for (const other of [encodeURIComponent(marks), encodeURIComponent(url), url.toLowerCase(), `${url}/`, `/${url}`]) assert.equal(await get(other), 404);
  assert.equal(await get(encodeURI('tabulr_drives/K1/notes \u00e9.pdf'.normalize('NFD'))), 200);
});

test("files' extracted text is not served", async () => {
  // 401 would mean the address is open to anyone signed in.
  const get = await site({ 'tabulr_meta/acad-drives/text/f1.txt': 'MARKS' }, async () => ({ json: async () => [] }));
  assert.equal(await get('tabulr_meta/acad-drives/text/f1.txt'), 404);
  assert.equal(await get('tabulr_meta/acad-drives-index.json'), 401);
});

test('a file taken down stays shut to people who kept its address', async () => {
  const { createHash } = await import('node:crypto');
  // As pathHash in scripts/acad-drives/acad-drive-master.js.
  const hash = (p) => createHash('sha256').update(p).digest('hex').slice(0, 16);
  let list = [hash('tabulr_drives/CS_F111/D1/marks é.xlsx')];
  let broken = false;
  const env = { BUCKET: { get: async () => { if (broken) throw new Error('down'); return { json: async () => list }; } } };
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/marks é.xlsx', 3e12), true);
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/notes.pdf', 3e12), false);
  broken = true; // a failed refresh keeps the last list
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/marks é.xlsx', 4e12), true);
});

test('only published Drive object families are served, even with a valid file token', async () => {
  const paths = ['mcp/example.json', 'tabulr_private/staging.json',
    'tabulr_meta/unpublished.json', 'tabulr_meta/acad-drives/files/staged/example.json',
    'tabulr_drives/unlisted.pdf', 'tabulr_private/published.json', 'backups/example.pdf'];
  const objects = Object.fromEntries(paths.map(path => [path, 'private']));
  const get = await site(objects, async () => ({ json: async () => [] }));
  for (const path of paths) {
    for (const method of ['GET','HEAD']) assert.equal(await get(path, {method}), 404);
  }
  for (const path of ['tabulr_meta/token', 'tabulr_meta/acad-drives-index.json',
    'tabulr_meta/acad-drives/files/CS_F111.json', 'tabulr_meta/acad-drives/words/CS_F111.json']) assert.equal(await get(path), 401);
});

test('an expired publication cannot authorize removed files or stale search indexes', async () => {
  const key = 'tabulr_drives/notes.pdf';
  const words = 'tabulr_meta/acad-drives/words/CS_F111.json';
  let rows = await Promise.all([key, words].map(hashOf));
  let reads = 0;
  const env = { BUCKET: { get: async () => {
    reads++;
    return { json: async () => rows };
  } } };
  const check = now => Promise.all([key, words].map(k => isPublished(env.BUCKET, k, now)));
  assert.deepEqual(await check(5e12), [true, true]);
  assert.equal(reads, 1);
  rows = [];
  assert.deepEqual(await check(5e12 + 600000), [false, false]);
  rows = null;
  await assert.rejects(check(5e12 + 1200000), /publication/);
});

test('emergency stop blocks an already signed link, including HEAD requests', async () => {
  const get = await site({ 'tabulr_drives/notes.pdf': 'NOTES' }, () => null, 'switch-fixture-paused');
  assert.equal(await get('tabulr_drives/notes.pdf'), 503);
  assert.equal(await get('tabulr_drives/notes.pdf', { method: 'HEAD' }), 503);
});

test('everything a file waits for starts at once, and a refusal still gives nothing away', async () => {
  const get = await site({ 'tabulr_drives/a.pdf': 'A' }, async () => ({ json: async () => [] }));
  const { env } = get;
  await get('tabulr_drives/a.pdf'); // the lists are in memory now
  let open, cancelled = 0;
  const started = [];
  env.METER.get = () => ({ take: () => { started.push('count'); return new Promise((r) => { open = r; }); } });
  const read = env.BUCKET.get;
  env.BUCKET.get = async (k) => {
    started.push('file');
    const o = await read(k);
    return o && { ...o, body: { cancel: async () => { cancelled++; } } };
  };
  const waiting = get('tabulr_drives/a.pdf');
  while (started.length < 2) await new Promise((r) => setTimeout(r));
  assert.deepEqual(started.sort(), ['count', 'file']); // neither waited for the other
  open('you');
  assert.equal(await waiting, 429);
  await new Promise((r) => setTimeout(r));
  assert.equal(cancelled, 1);
});

test('the day counter is asked for near India, by a name not yet placed elsewhere', async () => {
  const asked = [];
  const METER = { idFromName: (n) => n, get: (id, options) => { asked.push([id, options]); return { take: async () => null }; } };
  await overDaily({ METER }, 'someone new', 'file');
  assert.deepEqual(asked, [['all-apac', { locationHint: 'apac' }]]);
});

test('the total is saved every tenth request, and survives a restart but for the last few', async () => {
  const rows = new Map();
  let writes = 0;
  const storage = { get: async (k) => rows.get(k), put: async (k, v) => { writes++; rows.set(k, structuredClone(v)); }, list: async () => new Map(), delete: async () => {} };
  const first = new Meter({ storage });
  await first.take('a', 'file');
  writes = 0;
  for (let i = 0; i < 24; i++) await first.take(i % 2 ? 'a' : 'b', 'file');
  assert.equal(writes, 26); // 24 people rows, 2 totals
  const again = new Meter({ storage });
  assert.equal((await again.left('a')).everyone.left, DAILY.everyone - 20); // 25 counted, 20 saved
  assert.equal((await again.left('a')).files.left, DAILY.file - 13); // a person's own count is exact
});

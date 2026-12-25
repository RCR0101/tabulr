// node --test workers/acad-drives/test
import test from 'node:test';
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';

registerHooks({
  resolve: (s, ctx, next) => (s === 'cloudflare:workers'
    ? { shortCircuit: true, url: 'data:text/javascript,export class DurableObject{constructor(c,e){this.ctx=c;this.env=e}}' }
    : next(s, ctx)),
});
const { signFileToken, verifyFileToken, userIdFor, contain, overDaily, isBlocked, Meter } = await import('../src/index.js');
const { DAILY } = await import('../src/meter.js');

const S = 'secret';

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
  assert.equal((await meter.left('b')).everyone.left, DAILY.everyone - DAILY.file - 2);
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

test('a file taken down stays shut to people who kept its address', async () => {
  const { createHash } = await import('node:crypto');
  // As pathHash in scripts/acad-drives/acad-drive-master.js.
  const hash = (p) => createHash('sha256').update(p).digest('hex').slice(0, 16);
  let list = [hash('tabulr_drives/CS_F111/D1/marks é.xlsx')];
  let broken = false;
  const env = { BUCKET: { get: async () => { if (broken) throw new Error('down'); return { json: async () => list }; } } };
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/marks é.xlsx', 1e12), true);
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/notes.pdf', 1e12), false);
  broken = true; // a failed refresh keeps the last list
  assert.equal(await isBlocked(env, 'tabulr_drives/CS_F111/D1/marks é.xlsx', 2e12), true);
});

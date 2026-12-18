// node --test workers/acad-drives/test
import test from 'node:test';
import assert from 'node:assert/strict';
import { signFileToken, verifyFileToken, userIdFor, contain } from '../src/index.js';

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

test('only Google sign-ins get a user id', () => {
  const g = { firebase: { sign_in_provider: 'google.com' } };
  assert.equal(userIdFor({ ...g, email: 'f20220123@hyderabad.bits-pilani.ac.in', sub: 'u' }), 'f20220123H');
  assert.equal(userIdFor({ ...g, email: 'a@gmail.com', sub: 'u1' }), 'ext_u1');
  assert.equal(userIdFor({ firebase: { sign_in_provider: 'anonymous' }, email: 'a@gmail.com', sub: 'u1' }), null);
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
});

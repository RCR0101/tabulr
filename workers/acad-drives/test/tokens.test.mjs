// node --test workers/acad-drives/test
import test from 'node:test';
import assert from 'node:assert/strict';
import { signFileToken, verifyFileToken, userIdFor } from '../src/index.js';

const S = 'secret';

test('a signed file token names its user until it expires', async () => {
  const t = await signFileToken('f20220123H', S, 0);
  assert.equal(await verifyFileToken(t, S, 1000), 'f20220123H');
  assert.equal(await verifyFileToken(t, S, 25 * 3600 * 1000), null);
});

test('a token cannot be moved to another user or forged', async () => {
  const [, exp, sig] = (await signFileToken('f20220123H', S)).split('.');
  assert.equal(await verifyFileToken(`f20229999H.${exp}.${sig}`, S), null);
  assert.equal(await verifyFileToken(await signFileToken('f20220123H', 'other'), S), null);
  assert.equal(await verifyFileToken('', S), null);
  assert.equal(await verifyFileToken(await signFileToken('x', S), undefined), null);
});

test('only Google sign-ins get a user id', () => {
  const g = { firebase: { sign_in_provider: 'google.com' } };
  assert.equal(userIdFor({ ...g, email: 'f20220123@hyderabad.bits-pilani.ac.in', sub: 'u' }), 'f20220123H');
  assert.equal(userIdFor({ ...g, email: 'a@gmail.com', sub: 'u1' }), 'ext_u1');
  assert.equal(userIdFor({ firebase: { sign_in_provider: 'anonymous' }, email: 'a@gmail.com', sub: 'u1' }), null);
});

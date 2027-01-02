// node --test workers/test-logger/test/logger.test.mjs
import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/index.js';

const site = (over = {}) => {
  const saved = [];
  const env = { API_KEY: 'k'.repeat(20), ALLOWED_ORIGIN: 'https://tabulr.net', LOGS_BUCKET: { put: async (key, body) => saved.push([key, JSON.parse(body)]) }, ...over };
  const send = (path, body, headers = {}) => worker.fetch(new Request(`https://x${path}`, { method: 'POST', headers: { Origin: 'https://tabulr.net', ...headers }, body: typeof body === 'string' ? body : JSON.stringify(body) }), env);
  return { saved, send, env };
};
const key = 'k'.repeat(20);

test('takes the key in the body, as the app sends it, and never stores it', async () => {
  const { saved, send } = site();
  for (const [path, batch] of [['/perf', { metrics: [{ operation: 'x' }] }], ['/log', { entries: [{ message: 'x' }] }]]) {
    const r = await send(path, { key, ...batch, metadata: { session: 's' } }, { 'Content-Type': 'text/plain' });
    assert.equal(r.status, 200);
    assert.equal(r.headers.get('Access-Control-Allow-Origin'), 'https://tabulr.net');
  }
  assert.deepEqual(saved.map(([k]) => k.match(/\/(perf|log)-/)[1]), ['perf', 'log']);
  assert.equal(saved[0][1].metadata.session, 's');
  assert.ok(!JSON.stringify(saved).includes(key));
});

test('still takes the header, from tabs on an older version', async () => {
  const { saved, send } = site();
  const r = await send('/perf', { metrics: [] }, { 'Content-Type': 'application/json', Authorization: `Bearer ${key}` });
  assert.equal(r.status, 200);
  assert.equal(saved.length, 1);
});

test('refuses a wrong or missing key, junk, and anything too big', async () => {
  const { saved, send } = site();
  const status = async (...a) => (await send(...a)).status;
  assert.equal(await status('/perf', { metrics: [] }), 401);
  assert.equal(await status('/perf', { key: 'wrong', metrics: [] }), 401);
  assert.equal(await status('/perf', { key: [key], metrics: [] }), 401);
  assert.equal(await status('/perf', { key, metrics: [] }, { Authorization: 'Bearer wrong' }), 401);
  assert.equal(await status('/perf', 'null'), 401);
  assert.equal(await status('/perf', 'not json'), 400);
  assert.equal(await status('/perf', { key, metrics: 'x' }), 400);
  assert.equal(await status('/perf', { key, metrics: ['x'.repeat(1_000_001)] }), 413);
  assert.equal(await status('/other', { key }), 404);
  assert.equal(saved.length, 0);
  assert.equal((await site({ API_KEY: undefined }).send('/perf', { key, metrics: [] })).status, 503);
});

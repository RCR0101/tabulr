// The MCP endpoint as Claude calls it: both protocol versions and the form
// round trip, through the real handler and Engine with Cloudflare stubbed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { registerHooks } from 'node:module';
import { readFileSync } from 'node:fs';

registerHooks({
  resolve: (s, ctx, next) => (s === 'cloudflare:workers'
    ? { shortCircuit: true, url: 'data:text/javascript,export class DurableObject{constructor(c,e){this.ctx=c;this.env=e}};export class WorkerEntrypoint{};export const env={}' }
    : next(s, ctx)),
});
globalThis.self ??= globalThis;
const { Engine, handleMcp } = await import('../src/index.js');

const fx = (f) => JSON.parse(readFileSync(new URL(`./fixtures/${f}`, import.meta.url)));
const snap = fx('hyderabad-mini.json');
snap.titles['EEE F215'] = 'DIGITAL DESIGN';
snap.courses['EEE F215'] = snap.courses['CS F215'];
let admin = false;
globalThis.fetch = async (url) => Response.json(String(url).includes('mcpIsAdmin') ? { admin } : { fields: {} });

function connect(email = 'f20230001@hyderabad.bits-pilani.ac.in') {
  const store = new Map();
  const env = {
    CALL_LIMIT: { limit: async () => ({ success: true }) }, GEN_LIMIT: { limit: async () => ({ success: true }) },
    QUOTA: { idFromName: () => 0, get: () => ({ take: async () => true }) },
    SNAPSHOTS: { get: async (k) => ({ json: async () => (k.includes('reference') ? fx('reference-mini.json') : { ...snap, campus: k.slice(4, -5) }) }) },
    ENGINE: { idFromName: () => 0, get: () => engine },
  };
  const engine = new Engine({ storage: { get: async (k) => store.get(k), put: async (k, v) => store.set(k, v) } }, env);
  const ctx = { props: { userId: 'f20230001H', campus: 'hyderabad', email } };
  const post = async (method, params, headers = {}) => {
    const r = await handleMcp(new Request('https://x/mcp', { method: 'POST', headers, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) }), env, ctx);
    return { status: r.status, ...(await r.json()) };
  };
  const modern = (method, params = {}, capabilities = { elicitation: { form: {} } }) => post(method, {
    ...params, _meta: { 'io.modelcontextprotocol/protocolVersion': '2026-07-28', 'io.modelcontextprotocol/clientCapabilities': capabilities },
  }, { 'MCP-Protocol-Version': '2026-07-28', 'Mcp-Method': method, ...(params.name ? { 'Mcp-Name': params.name } : {}) });
  return { post, modern, used: () => store.get('used') };
}
const body = (r) => JSON.parse(r.result.content[0].text);
const build = { name: 'generate_timetables', arguments: { mandatory: ['DBMS', 'Digital Design', 'M3'] } };

test('an older assistant still gets its handshake, and questions as text', async () => {
  const c = connect();
  const hello = await c.post('initialize', { protocolVersion: '2025-06-18' });
  assert.equal(hello.result.protocolVersion, '2025-06-18');
  assert.equal(hello.result.resultType, undefined);
  assert.match(hello.result.instructions, /ask once/);
  assert.equal((await c.post('tools/list', {})).result.tools.length, 7);
  const r = await c.post('tools/call', build);
  assert.equal(r.result.resultType, undefined);
  assert.equal(body(r).questions[0].ask, 'Which "Digital Design" do you mean?');
});

test('discovery offers the modern version and matches its advice to the assistant', async () => {
  const c = connect();
  const { result } = await c.modern('server/discover');
  assert.equal(result.resultType, 'complete');
  assert.ok(result.supportedVersions.includes('2026-07-28'));
  assert.match(result.instructions, /short form/);
  assert.match((await c.modern('server/discover', {}, {})).result.instructions, /ask once/);
});

test('one form asks what is unclear, and its answers build the timetable', async () => {
  const c = connect();
  const asked = (await c.modern('tools/call', build)).result;
  assert.equal(asked.resultType, 'input_required');
  const { method, params } = asked.inputRequests.student;
  assert.equal(method, 'elicitation/create');
  assert.match(params.message, /Hyderabad campus/);
  assert.deepEqual(Object.keys(params.requestedSchema.properties), ['course_DIGITALDESIGN', 'free_day', 'earliest', 'lunch', 'compact']);
  assert.deepEqual(params.requestedSchema.required, ['course_DIGITALDESIGN']);
  assert.deepEqual([c.used().gen, c.used().call], [0, 1]); // a question isn't a generation
  const r = await c.modern('tools/call', {
    ...build, requestState: asked.requestState,
    inputResponses: { student: { action: 'accept', content: { course_DIGITALDESIGN: 'EEE F215', free_day: 'S', earliest: 'any' } } },
  });
  assert.equal(r.result.resultType, 'complete');
  const out = body(r);
  assert.match(out.timetable_for, /^Hyderabad campus, First semester 2026-27/);
  assert.equal(out.student_answers.course_DIGITALDESIGN, 'EEE F215');
  assert.ok(out.options[0].sections.some((s) => s.course === 'EEE F215' && s.title === 'DIGITAL DESIGN'));
  assert.ok(out.options[0].sections.every((s) => s.times.every((t) => !t.startsWith('S '))));
  assert.equal(c.used().gen, 1);
});

test('closing the form is respected', async () => {
  const c = connect();
  const closed = { inputResponses: { student: { action: 'decline' } } };
  assert.match(body(await c.modern('tools/call', { ...build, ...closed })).questions[0].ask, /Digital Design/);
  const clear = { name: build.name, arguments: { mandatory: ['DBMS', 'M3'] } };
  assert.equal((await c.modern('tools/call', clear)).result.resultType, 'input_required');
  assert.ok(body(await c.modern('tools/call', { ...clear, ...closed })).options.length);
  // An assistant that can't show forms is never sent one.
  assert.ok(body(await c.modern('tools/call', clear, {})).options.length);
});

test('an admin on a personal account is asked for the campus, and keeps it', async () => {
  admin = true;
  const c = connect('someone@gmail.com');
  const first = (await c.modern('tools/call', build)).result;
  assert.deepEqual(first.inputRequests.student.params.requestedSchema.required, ['campus']);
  const answer = (from, content) => c.modern('tools/call', { ...build, requestState: from.requestState, inputResponses: { student: { action: 'accept', content } } });
  const second = (await answer(first, { campus: 'goa' })).result;
  assert.deepEqual(Object.keys(second.inputRequests.student.params.requestedSchema.properties), ['course_DIGITALDESIGN', 'free_day', 'earliest', 'lunch', 'compact']);
  assert.match(second.inputRequests.student.params.message, /Goa campus/);
  assert.match(body(await answer(second, { course_DIGITALDESIGN: 'CS F215' })).timetable_for, /^Goa campus/);
});

test('a malformed modern request is refused as the spec says', async () => {
  const c = connect();
  const meta = (v) => ({ _meta: { 'io.modelcontextprotocol/protocolVersion': v, 'io.modelcontextprotocol/clientCapabilities': {} } });
  const missing = await c.post('tools/list', meta('2026-07-28'));
  assert.deepEqual([missing.status, missing.error.code], [400, -32020]);
  const old = await c.post('tools/list', meta('1900-01-01'), { 'MCP-Protocol-Version': '1900-01-01', 'Mcp-Method': 'tools/list' });
  assert.deepEqual([old.status, old.error.code, old.error.data.supported[0]], [400, -32022, '2026-07-28']);
  const unknown = await c.modern('resources/list');
  assert.deepEqual([unknown.status, unknown.error.code], [404, -32601]);
  assert.ok(body(await c.modern('tools/call', { ...build, requestState: 'not json' }, {})).questions);
});

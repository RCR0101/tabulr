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
let student = { on: false };
let dataDown = false;
const asked = [];
globalThis.fetch = async (url, init) => {
  if (!String(url).includes('mcpData')) return Response.json(String(url).includes('mcpIsAdmin') ? { admin } : { fields: {} });
  asked.push([JSON.parse(init.body), init.headers.Authorization]);
  return dataDown ? new Response('', { status: 500 }) : Response.json(student);
};

function connect(email = 'f20230001@hyderabad.bits-pilani.ac.in') {
  const store = new Map();
  const env = {
    CALL_LIMIT: { limit: async () => ({ success: true }) }, GEN_LIMIT: { limit: async () => ({ success: true }) },
    MCP_CHECK_SECRET: 's3cret',
    QUOTA: { idFromName: () => 0, get: () => ({ take: async () => true }) },
    SNAPSHOTS: { get: async (k) => ({ json: async () => (k.includes('reference') ? fx('reference-mini.json') : k.includes('extra') ? { history: [], calendar: [], seating: {} } : { ...snap, campus: k.slice(4, -5) }) }) },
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
  }, { 'MCP-Protocol-Version': '2026-07-28', 'Mcp-Method': method, ...(params.name ?? params.uri ? { 'Mcp-Name': params.name ?? params.uri } : {}) });
  return { post, modern, used: () => store.get('used'), branch: () => store.get('branch') };
}
const body = (r) => JSON.parse(r.result.content[0].text);
const build = { name: 'generate_timetables', arguments: { mandatory: ['DBMS', 'Digital Design', 'M3'] } };

test('an older assistant still gets its handshake, and questions as text', async () => {
  const c = connect();
  const hello = await c.post('initialize', { protocolVersion: '2025-06-18' });
  assert.equal(hello.result.protocolVersion, '2025-06-18');
  assert.equal(hello.result.resultType, undefined);
  assert.match(hello.result.instructions, /ask once/);
  assert.equal((await c.post('tools/list', {})).result.tools.length, 14);
  const r = await c.post('tools/call', build);
  assert.equal(r.result.resultType, undefined);
  assert.match(body(r).questions[0].ask, /^Your branch/);
  // Naming the branch once is enough, then and later.
  assert.deepEqual(body(await c.post('tools/call', { ...build, arguments: { ...build.arguments, branch: 'eee' } })).error?.slice(0, 15), 'No branch "eee"');
  assert.deepEqual(body(await c.post('tools/call', { ...build, arguments: { ...build.arguments, branch: 'A3' } })).chosen_for_branch, { 'Digital Design': 'DIGITAL DESIGN (EEE F215)' });
  assert.ok(body(await c.post('tools/call', build)).options);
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
  assert.deepEqual(Object.keys(params.requestedSchema.properties), ['branch', 'branch2', 'campus', 'free_day', 'earliest', 'lunch', 'compact']);
  assert.equal(params.requestedSchema.properties.campus.default, 'hyderabad'); // from the BITS email, but shown
  assert.deepEqual(params.requestedSchema.required, ['branch']);
  assert.deepEqual([c.used().gen, c.used().call], [0, 1]); // a question isn't a generation
  const r = await c.modern('tools/call', {
    ...build, requestState: asked.requestState,
    inputResponses: { student: { action: 'accept', content: { branch: 'A3', free_day: 'S', earliest: 'any' } } },
  });
  assert.equal(r.result.resultType, 'complete');
  const out = body(r);
  assert.match(out.timetable_for, /^Hyderabad campus, First semester 2026-27/);
  assert.equal(out.student_answers.free_day, 'S');
  assert.equal(out.chosen_for_branch['Digital Design'], 'DIGITAL DESIGN (EEE F215)');
  assert.ok(out.options[0].sections.some((s) => s.course === 'EEE F215' && s.title === 'DIGITAL DESIGN'));
  assert.ok(out.options[0].sections.every((s) => s.times.every((t) => !t.startsWith('S '))));
  assert.equal(c.used().gen, 1);
});

test('closing the form is respected', async () => {
  const c = connect();
  const closed = { inputResponses: { student: { action: 'decline' } } };
  assert.match(body(await c.modern('tools/call', { ...build, ...closed })).questions[0].ask, /^Your branch/);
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
  assert.deepEqual(Object.keys(second.inputRequests.student.params.requestedSchema.properties), ['branch', 'branch2', 'free_day', 'earliest', 'lunch', 'compact']);
  assert.match(second.inputRequests.student.params.message, /Goa campus/);
  assert.match(body(await answer(second, { branch: 'A7' })).timetable_for, /^Goa campus/);
});

test('a malformed modern request is refused as the spec says', async () => {
  const c = connect();
  const meta = (v) => ({ _meta: { 'io.modelcontextprotocol/protocolVersion': v, 'io.modelcontextprotocol/clientCapabilities': {} } });
  const missing = await c.post('tools/list', meta('2026-07-28'));
  assert.deepEqual([missing.status, missing.error.code], [400, -32020]);
  const old = await c.post('tools/list', meta('1900-01-01'), { 'MCP-Protocol-Version': '1900-01-01', 'Mcp-Method': 'tools/list' });
  assert.deepEqual([old.status, old.error.code, old.error.data.supported[0]], [400, -32022, '2026-07-28']);
  const unknown = await c.modern('prompts/list');
  assert.deepEqual([unknown.status, unknown.error.code], [404, -32601]);
  assert.ok(body(await c.modern('tools/call', { ...build, requestState: 'not json' }, {})).questions);
});

test('saved timetables need the student\'s own switch, and fill in the branch', async () => {
  const mine = { name: 'my_timetables', arguments: {} };
  student = { on: false };
  assert.match(body(await connect().modern('tools/call', mine)).error, /Use my saved timetables/);
  student = { on: true, studentId: null, branches: ['A3'], timetables: [{ name: 'Plan A', campus: 'hyderabad', updated: '2026-08-01', picks: [['CS F212', 'L1'], ['CS F212', 'P1']] }] };
  const c = connect();
  const r = body(await c.modern('tools/call', mine));
  assert.equal(r.name, 'Plan A');
  assert.equal(r.clash_free, true);
  assert.equal(r.open_in_tabulr, undefined);
  assert.deepEqual(asked.at(-1), [{ want: 'student', email: 'f20230001@hyderabad.bits-pilani.ac.in' }, 'Bearer s3cret']);
  // The profile's branch answers the question before the student has to.
  const form = (await connect().modern('tools/call', build)).result.inputRequests.student.params.requestedSchema;
  assert.deepEqual(form.required, []);
  student = { on: false };
  // Tabulr unreachable: only the tool that needs the account fails.
  dataDown = true;
  assert.equal((await connect().modern('tools/call', build)).result.resultType, 'input_required');
  assert.match(body(await connect().modern('tools/call', mine)).error, /Could not reach/);
  dataDown = false;
});

test('timetable tools point at a view that can be read and declares no outside origins', async () => {
  const c = connect();
  const tools = (await c.modern('tools/list')).result.tools;
  const drawn = tools.filter((t) => t._meta?.ui?.resourceUri);
  assert.deepEqual(drawn.map((t) => t.name), ['check_timetable', 'generate_timetables', 'my_timetables']);
  const { contents: [page] } = (await c.modern('resources/read', { uri: drawn[0]._meta.ui.resourceUri })).result;
  assert.equal(page.mimeType, 'text/html;profile=mcp-app');
  assert.equal(page._meta.ui.csp, undefined);
  assert.doesNotMatch(page.text, /innerHTML|https?:\/\/(?!tabulr\.net\/s\/)/);
  assert.equal((await c.modern('resources/read', { uri: 'ui://other' })).error.code, -32602);
  assert.equal((await c.post('resources/list', {})).result.resources.length, 1);
});

test('an assistant with last week\'s tool list still gets answers', async () => {
  const r = body(await connect().post('tools/call', { name: 'get_sections', arguments: { course: 'DBMS' } }));
  assert.equal(r.courses[0].code, 'CS F212');
});

test('when nothing that runs has times, it says so instead of asking what to drop', async () => {
  const keep = snap.courses['CS F212'];
  snap.courses['CS F212'] = { ...keep, sections: keep.sections.map((s) => ({ ...s, schedule: [] })) };
  const r = body(await connect().post('tools/call', { name: 'generate_timetables', arguments: { core: '2-2', branch: 'A7' } }));
  assert.match(r.error, /^No timetable can be drawn: DATABASE SYSTEMS \(CS F212\): the timetable does not give its times yet\. Not running this semester: .*DATA STRUCTURES/);
  snap.courses['CS F212'] = keep;
});

test('"build my 2-1 timetable" takes one call and one form', async () => {
  const c = connect();
  const mine = { name: 'generate_timetables', arguments: { core: '2-1' } };
  const first = (await c.modern('tools/call', mine)).result;
  assert.deepEqual(first.inputRequests.student.params.requestedSchema.required, ['branch']);
  const reply = (from, content) => c.modern('tools/call', { ...mine, requestState: from.requestState, inputResponses: { student: { action: 'accept', content } } });
  const second = (await reply(first, { branch: 'A7', branch2: 'none' })).result;
  const form = second.inputRequests.student.params.requestedSchema;
  assert.deepEqual(Object.keys(form.properties), ['choice_ECONF211MGTSF211', 'campus', 'free_day', 'earliest', 'lunch', 'compact']);
  const out = body(await reply(second, { choice_ECONF211MGTSF211: 'ECON F211', free_day: 'any', earliest: 'any' }));
  assert.deepEqual([...new Set(out.options[0].sections.map((s) => s.course))].sort(), ['CS F213', 'CS F214', 'CS F215', 'ECON F211', 'MATH F211']);
  assert.deepEqual(out.compulsory_but_not_running, ['DISCR STRUC FOR COMP SCI (CS F222)']);
  // A dual degree is kept whole, for next time too.
  const dual = connect();
  await dual.modern('tools/call', { name: 'core_courses', arguments: {}, inputResponses: { student: { action: 'accept', content: { branch: 'A7', branch2: 'B4' } } } });
  assert.equal(dual.branch(), 'A7+B4');
});

test('the campus on the form can be changed, and a named one is not asked about', async () => {
  const c = connect();
  const clear = { name: 'generate_timetables', arguments: { mandatory: ['DBMS', 'M3'] } };
  const first = (await c.modern('tools/call', clear)).result;
  const r = await c.modern('tools/call', {
    ...clear, requestState: first.requestState,
    inputResponses: { student: { action: 'accept', content: { campus: 'goa', free_day: 'any', earliest: 'any' } } },
  });
  assert.match(body(r).timetable_for, /^Goa campus/);
  const named = (await c.modern('tools/call', { ...clear, arguments: { ...clear.arguments, campus: 'pilani' } })).result.inputRequests.student.params;
  assert.match(named.message, /Pilani campus/);
  assert.equal(named.requestedSchema.properties.campus, undefined);
});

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
const { Engine, Quota, handleMcp } = await import('../src/index.js');

const fx = (f) => JSON.parse(readFileSync(new URL(`./fixtures/${f}`, import.meta.url)));
const snap = fx('hyderabad-mini.json');
snap.titles['EEE F215'] = 'DIGITAL DESIGN';
snap.courses['EEE F215'] = snap.courses['CS F215'];
let admin = false;
let switches = {};
let student = { on: false };
let dataDown = false;
let profs = [];
const drives = new Map();
const asked = [];
const waits = [];
const missing = new Set();
const past = {};
globalThis.fetch = async (url, init) => {
  if (!String(url).includes('mcpData')) return Response.json(String(url).includes('mcpIsAdmin') ? { admin } : { fields: switches });
  const body = JSON.parse(init.body);
  asked.push([body, init.headers.Authorization]);
  if (dataDown) return new Response('', { status: 500 });
  return Response.json(student);
};

function connect(email = 'f20230001@hyderabad.bits-pilani.ac.in') {
  const store = new Map();
  const shared = new Map();
  const quota = new Quota({ storage: { get: async (k) => shared.get(k), put: async (k, v) => shared.set(k, v) } }, {});
  const env = {
    CALL_LIMIT: { limit: async () => ({ success: true }) }, GEN_LIMIT: { limit: async () => ({ success: true }) },
    MCP_CHECK_SECRET: 's3cret',
    FILE_SECRET: 'file-s3cret',
    LOGS_BUCKET: { put: async () => {} },
    DRIVES: { get: async (k) => (drives.has(k) ? { json: async () => drives.get(k), text: async () => drives.get(k) } : null) },
    QUOTA: { idFromName: () => 0, get: () => quota },
    DRIVES_METER: { idFromName: () => 0, get: () => ({ left: async () => ({ files: { left: 1490, of: 1500 }, everyone: { left: 49000, of: 50000 } }) }) },
    SNAPSHOTS: { get: async (k) => (missing.has(k) ? null : { json: async () => (k.includes('reference') ? { ...fx('reference-mini.json'), duplicates: { 'CS F215': ['EEE F215'] } } : k.includes('changes') ? { term: '2026-1', updates: [{ on: '2026-09-01T00:00:00Z', version: '2', courses: { 'CS F212': { sections: { L1: { room: ['F101', 'F102'] } } } } }] } : k.includes('professors') ? profs : k.includes('extra') ? { history: past[k] ?? [], calendar: [], seating: {} } : { ...snap, campus: k.slice(4, -5) }) }) },
    ENGINE: { idFromName: () => 0, get: () => engine },
  };
  const engine = new Engine({ waitUntil: (p) => waits.push(p), storage: { get: async (k) => store.get(k), put: async (k, v) => store.set(k, v) } }, env);
  const ctx = { props: { userId: 'f20230001H', campus: 'hyderabad', email } };
  const post = async (method, params, headers = {}) => {
    const r = await handleMcp(new Request('https://x/mcp', { method: 'POST', headers, body: JSON.stringify({ jsonrpc: '2.0', id: 1, method, params }) }), env, ctx);
    return { status: r.status, ...(await r.json()) };
  };
  const modern = (method, params = {}, capabilities = { elicitation: { form: {} } }) => post(method, {
    ...params, _meta: { 'io.modelcontextprotocol/protocolVersion': '2026-07-28', 'io.modelcontextprotocol/clientCapabilities': capabilities },
  }, { 'MCP-Protocol-Version': '2026-07-28', 'Mcp-Method': method, ...(params.name ?? params.uri ? { 'Mcp-Name': params.name ?? params.uri } : {}) });
  return { post, modern, used: () => store.get('used'), branch: () => store.get('branch'), store, quota, engine };
}
const body = (r) => JSON.parse(r.result.content[0].text);
const build = { name: 'generate_timetables', arguments: { mandatory: ['DBMS', 'Digital Design', 'M3'] } };

test('an older assistant still gets its handshake, and questions as text', async () => {
  const c = connect();
  const hello = await c.post('initialize', { protocolVersion: '2025-06-18' });
  assert.equal(hello.result.protocolVersion, '2025-06-18');
  assert.equal(hello.result.resultType, undefined);
  assert.match(hello.result.instructions, /ask once/);
  assert.equal((await c.post('tools/list', {})).result.tools.length, 18);
  const r = await c.post('tools/call', build);
  assert.equal(r.result.resultType, undefined);
  assert.match(body(r).questions[0].ask, /^Your branch/);
  // Naming the branch once is enough, then and later.
  assert.deepEqual(body(await c.post('tools/call', { ...build, arguments: { ...build.arguments, branch: 'eee' } })).error?.slice(0, 15), 'No branch "eee"');
  assert.deepEqual(body(await c.post('tools/call', { ...build, arguments: { ...build.arguments, branch: 'A3' } })).chosen_for_branch, { 'Digital Design': 'Digital Design (EEE F215)' });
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
  assert.equal(out.chosen_for_branch['Digital Design'], 'Digital Design (EEE F215)');
  assert.ok(out.options[0].sections.some((s) => s.course === 'EEE F215' && s.title === 'Digital Design'));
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
  const unknown = await c.modern('sampling/createMessage');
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
  assert.deepEqual(drawn.map((t) => t.name), ['check_timetable', 'swap_section', 'generate_timetables', 'my_timetables']);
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

test('what is left of a degree, and what changed, through the endpoint', async () => {
  const c = connect();
  const left = body(await c.post('tools/call', { name: 'degree_progress', arguments: { completed_through: '2-1', branch: 'A7' } }));
  assert.equal(left.error, undefined);
  assert.ok(left.compulsory.done > 0 && left.compulsory.done < left.compulsory.of);
  const r = body(await c.post('tools/call', { name: 'check_timetable', arguments: { sections: ['DBMS L1'] } }));
  assert.deepEqual(r.changed, ['Database Systems (CS F212) L1: room was F101, now F102 (timetable update of Tue 1 Sep)']);
  missing.add('mcp/changes-goa.json'); // nothing has changed there: no file, no error
  assert.equal(body(await c.post('tools/call', { name: 'check_timetable', arguments: { sections: ['DBMS L1'], campus: 'goa' } })).changed, undefined);
});

test('when nothing that runs has times, it says so instead of asking what to drop', async () => {
  const keep = snap.courses['CS F212'];
  snap.courses['CS F212'] = { ...keep, sections: keep.sections.map((s) => ({ ...s, schedule: [] })) };
  const r = body(await connect().post('tools/call', { name: 'generate_timetables', arguments: { core: '2-2', branch: 'A7' } }));
  assert.match(r.error, /^No timetable can be drawn: Database Systems \(CS F212\): the timetable does not give its times yet\. Not running this semester: .*Data Structures/);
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
  assert.deepEqual(out.compulsory_but_not_running, ['Discrete Structures for Computer Science (CS F222)']);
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

test('usage left: the student\'s own, free to ask, and everyone\'s only for an admin', async () => {
  admin = false;
  const c = connect();
  const day = new Date().toISOString().slice(0, 10);
  await c.modern('tools/call', { name: 'search_courses', arguments: { query: 'dbms' } });
  const ask = async (x) => body(await x.modern('tools/call', { name: 'usage_left', arguments: {} }));
  const mine = await ask(c);
  assert.deepEqual([mine.lookups.left, mine.timetable_builds.left, mine.acad_drives_files.left], [199, 30, 1490]);
  assert.deepEqual((await ask(c)).lookups.left, 199);
  assert.equal(mine.everyone_admin_only, undefined);
  // Still answers once the day's lookups are gone, and near the end it warns.
  c.store.set('used', { day, gen: 0, call: 199 });
  const last = body(await c.modern('tools/call', { name: 'search_courses', arguments: { query: 'dbms' } }));
  assert.match(last.usage_low, /^0 lookups left today/);
  assert.match(body(await c.modern('tools/call', { name: 'search_courses', arguments: { query: 'dbms' } })).error, /Daily limit reached \(200 lookups\)/);
  assert.equal((await ask(c)).lookups.left, 0);
  admin = true;
  const boss = connect('boss@gmail.com');
  const all = (await ask(boss)).everyone_admin_only;
  assert.equal(all.ai_requests.left, 10_000);
  assert.equal(all.new_connections.of, 140);
});

test('new connections have their own count, apart from tool calls', async () => {
  const { quota } = connect();
  assert.equal(await quota.take('d1', 2, 'authorize'), true);
  assert.equal(await quota.take('d1', 2, 'authorize'), true);
  assert.equal(await quota.take('d1', 2, 'authorize'), false);
  assert.equal(await quota.take('d1', 2), true);
  assert.deepEqual(await quota.peek('d1'), { day: 'd1', calls: 1, authorize: 2, register: 0 });
  assert.equal(await quota.take('d2', 2, 'authorize'), true);
});

test('data that is missing is fetched when someone asks, once', async () => {
  missing.add('mcp/minors.json');
  const c = connect();
  let refreshes = 0;
  c.engine.refresh = async () => { refreshes++; return []; };
  const r = body(await c.modern('tools/call', { name: 'minor_requirements', arguments: {} }));
  assert.match(r.error, /loading this data now/);
  await Promise.all(waits);
  assert.equal(refreshes, 1);
  missing.clear();
  delete c.engine.refresh;
  c.engine.refreshedAt = Date.now();
  assert.deepEqual(await c.engine.refresh(), []); // too soon to go again
});

test('an assistant that lists the semester from memory is told what it forgot', async () => {
  const recalled = ['OOP', 'CS F214', 'CS F215', 'CS F222', 'M3'].filter((c) => c !== 'CS F222'); // not in the small fixture
  const c = connect();
  const built = body(await c.post('tools/call', { name: 'generate_timetables', arguments: { mandatory: recalled } }));
  assert.match(built.compulsory_missing, /Principles of Economics/);
  assert.ok(built.options.length);
  const checked = body(await c.post('tools/call', { name: 'check_timetable', arguments: { sections: ['OOP L1', 'CS F214 L1', 'CS F215 L1', 'M3 L1'] } }));
  assert.match(checked.compulsory_missing, /Principles of Economics/);
  assert.equal(checked.codes, undefined);
  const whole = body(await c.post('tools/call', { name: 'generate_timetables', arguments: { core: '2-1', branch: 'A7', mandatory: ['principles of economics'] } }));
  assert.equal(whole.compulsory_missing, undefined);
});

test('a friend\'s shared link is opened by the server and compared', async () => {
  student = { campus: 'goa', picks: [['CS F213', 'L1']] }; // what mcpData answers for the share
  const c = connect();
  const mine = ['DBMS L1', 'DBMS P1'];
  const r = body(await c.modern('tools/call', { name: 'check_timetable', arguments: { sections: mine, friend: ['https://tabulr.net/s/5f2c9b1a-0000-4000-8000-abcdefabcdef'] } }));
  assert.deepEqual(asked.at(-1)[0], { want: 'share', code: '5f2c9b1a-0000-4000-8000-abcdefabcdef', email: 'f20230001@hyderabad.bits-pilani.ac.in' });
  assert.match(r.timetable_for, /^Hyderabad/);
  assert.equal(r.with_friend.friend_campus, 'Goa');
  // As one's own timetable, the link decides the campus.
  const own = body(await c.modern('tools/call', { name: 'check_timetable', arguments: { sections: ['tabulr.net/s/5f2c9b1a-0000-4000-8000-abcdefabcdef'] } }));
  assert.match(own.timetable_for, /^Goa/);
  student = { picks: [] };
  assert.match(body(await c.modern('tools/call', { name: 'check_timetable', arguments: { sections: ['tabulr.net/s/5f2c9b1a-0000-4000-8000-abcdefabcdef'] } })).error, /doesn't open a timetable/);
  student = { on: false };
});

test('a whole timetable\'s link, as the server writes it, can be pasted back', async () => {
  const c = connect();
  const call = async (name, args) => body(await c.modern('tools/call', { name, arguments: args }));
  const built = await call('generate_timetables', { core: '2-1', branch: 'A7', mandatory: ['principles of economics'], askPreferences: false });
  const link = built.options[0].open_in_tabulr;
  assert.ok(link.length > 100, link);
  const checked = await call('check_timetable', { sections: [link] });
  assert.equal(checked.sections?.length, built.options[0].sections.length, checked.error);
  assert.ok((await call('swap_section', { sections: [link], course: 'OOP', type: 'practical' })).changes);
  assert.deepEqual((await call('check_timetable', { sections: ['DBMS L1'], friend: [link] })).with_friend.classes_together, []);
  assert.match((await call('check_timetable', { sections: ['x'.repeat(500)] })).error, /isn't a section pick/);
});

test('Pilani is judged by Hyderabad\'s record, and the answer says so', async () => {
  const term = (id, ...codes) => ({ term: id, courses: Object.fromEntries(codes.map((c) => [c, { ic: [] }])) });
  past['mcp/extra-hyderabad.json'] = [term('2025-26-2', 'CS_F212'), term('2026-27-1', 'CS_F213')];
  past['mcp/extra-pilani.json'] = [term('2026-27-1', 'CS_F213')];
  const r = body(await connect().modern('tools/call', { name: 'course_history', arguments: { courses: ['DBMS'], campus: 'pilani' } }));
  assert.equal(r.campus, 'Pilani');
  assert.equal(r.courses[0].ran_in, '1 of the last 1 second semesters on record at Hyderabad');
  assert.match(r.judged_from, /Pilani/);
});

test('prompts list and expand safely, and invalid arguments do not burn quota', async () => {
  const c = connect();
  const list = (await c.modern('prompts/list')).result;
  assert.equal(list.prompts.length, 5);
  const got = (await c.modern('prompts/get', { name: 'plan_semester', arguments: { year_semester: '2-1', branch: 'A7' } })).result;
  assert.match(got.messages[0].content.text, /2-1.*branch A7/);
  assert.equal((await c.modern('prompts/get', { name: 'plan_semester', arguments: {} })).error.code, -32602);
  assert.equal((await c.modern('prompts/get', { name: 'nope' })).error.code, -32602);
  // Validation failure on generate_timetables must not burn the student's daily gen quota.
  const bad = body(await c.modern('tools/call', { name: 'generate_timetables', arguments: {} }));
  assert.match(bad.error, /Pass core/);
  assert.equal(c.used(), undefined);
  // Legacy `course` still works even if `courses` is explicitly null.
  const legacy = body(await c.post('tools/call', { name: 'get_sections', arguments: { course: 'DBMS', courses: null } }));
  assert.equal(legacy.courses[0].code, 'CS F212');
});

test('missing snapshot load refunds quota and global limit does not eat student quota', async () => {
  const c = connect();
  missing.add('mcp/minors.json');
  c.engine.refresh = async () => [];
  const cold = body(await c.modern('tools/call', { name: 'minor_requirements', arguments: {} }));
  assert.match(cold.error, /loading this data now/);
  await Promise.all(waits);
  assert.equal(c.used().call, 0);
  missing.clear();
  const blocked = await c.quota.take('d-full', 0);
  assert.equal(blocked, false);
});

test('find_professor, multi-friend links and cross-listed past papers', async () => {
  profs = [{ name: 'Manik Gupta', chamber: 'H-210', email: 'manik@hyderabad.bits-pilani.ac.in', schedule: [{ courseCode: 'CS F212', sectionId: 'L1', room: 'F102', days: ['M'], hours: [3] }] }];
  const c = connect();
  const prof = body(await c.modern('tools/call', { name: 'find_professor', arguments: { query: 'Manik' } }));
  assert.equal(prof.results[0].chamber, 'H-210');
  // Cross-listed past papers resolve via reference.json duplicates.
  drives.set('tabulr_meta/acad-drives/files/EEE_F215.json', {
    files: [{ id: 'p1', resource_type: 'pyq', name: 'DD-Midsem.pdf', exam: 'midsem', acad_year: 2024, semester: 1, storagePath: 'dd/DD-Midsem.pdf' }],
  });
  const papers = body(await c.modern('tools/call', { name: 'find_past_papers', arguments: { courses: ['CS F215'] } }));
  assert.equal(papers.courses[0].filed_under, 'EEE F215');
  assert.match(papers.courses[0].papers[0].link, /^https:\/\/acad-drives\.dalmia-aryan\.workers\.dev\/dd\/DD-Midsem\.pdf\?t=/);
  // Multiple friends compared via `friends`.
  const built = body(await c.modern('tools/call', { name: 'generate_timetables', arguments: { core: '2-1', branch: 'A7', mandatory: ['principles of economics'], askPreferences: false } }));
  const link = built.options[0].open_in_tabulr;
  const multi = body(await c.modern('tools/call', { name: 'check_timetable', arguments: { sections: ['DBMS L1'], friends: [link, link] } }));
  assert.ok(multi.with_friends.all_free.M);
  assert.equal(multi.with_friends.friends.length, 2);
});

test('read_file gives no text of a hidden file, and none at all without the list of them', async (t) => {
  const logged = [];
  t.mock.method(console, 'error', (m) => logged.push(m));
  const { createHash } = await import('node:crypto');
  const LIST = 'tabulr_private/blocked.json';
  const key = (id) => `tabulr_meta/acad-drives/text/${id}.txt`;
  drives.set(key('open'), 'Q1. Heaps').set(key('marks'), 'MARKS');
  const c = connect();
  const read = async (id) => body(await c.modern('tools/call', { name: 'read_file', arguments: { id } }));
  assert.match((await read('open')).error, /Try again/);
  assert.match(logged[0], /missing/);
  assert.equal(c.used().call, 0); // not the student's fault, so not counted
  // As pathHash in scripts/acad-drives/acad-drive-master.js.
  drives.set(LIST, [createHash('sha256').update(key('marks')).digest('hex').slice(0, 16)]);
  assert.match((await read('open')).error, /Try again/);
  drives.set('tabulr_private/published-text.json', ['open', 'marks'].map(id =>
    createHash('sha256').update(key(id)).digest('hex').slice(0, 16)));
  drives.set(key('orphan'), 'Expired');
  assert.match((await read('orphan')).error, /no text/);
  assert.equal((await read('open')).text, 'Q1. Heaps');
  assert.match((await read('marks')).error, /no text/);
});

test('ten calls use ten of the shared limit, even if the object restarts between them', async () => {
  const c = connect();
  const again = () => { c.engine.refilling = undefined; delete c.engine.quotaGrant; };
  for (let i = 0; i < 10; i++) { again(); await c.modern('tools/call', { name: 'search_courses', arguments: { query: 'dbms' } }); }
  const day = new Date().toISOString().slice(0, 10);
  assert.equal((await c.quota.peek(day)).calls, 10);
  assert.equal(c.used().call, 10);
});

test('asking about a friend\'s branch does not replace the student\'s own', async () => {
  const c = connect();
  const core = (branch) => c.modern('tools/call', { name: 'core_courses', arguments: { branch, year_semester: '2-1' } });
  await core('A7');
  const mine = c.branch();
  await core('A3');
  assert.deepEqual(c.branch(), mine);
});

test('the consent page may redirect to Google', async () => {
  // Chrome and Safari apply form-action to redirects: with it, Allow did nothing
  // and a second press said "not started in this browser".
  const { readFile } = await import('node:fs/promises');
  const src = await readFile(new URL('../src/index.js', import.meta.url), 'utf8');
  assert.doesNotMatch(src.match(/'Content-Security-Policy': .*/)[0], /form-action/);
});

test('a saved plan requires consent and a unique current name for checks, comparisons and repairs', async () => {
  const call = async (name, args) => body(await connect().modern('tools/call', { name, arguments: args }));
  const q = { savedPlan: 'Plan A' };
  const plan = { name: 'Plan A', campus: 'hyderabad', picks: [['CS F212', 'L1'], ['CS F212', 'P1']] };
  student = { on: false };
  assert.ok((await call('check_timetable', q)).error);
  try {
    student = { on: true, branches: [], timetables: [plan, { ...plan, name: 'Plan B' }] };
    const check = await call('check_timetable', q);
    assert.equal(check.draft, false);
    assert.equal(check.change_history, 'available');
    assert.match(check.changed[0], /F101/);
    const other = await call('check_timetable', { ...q, compareSaved: 'Plan B' });
    assert.deepEqual(other.differences, []);
    const repair = await call('swap_section', { ...q, course: 'DBMS', unavailable: ['P1'] });
    assert.ok(repair.options.length > 0);
    student.timetables = [{ ...plan, updated: '2026-09-03' }];
    assert.equal((await call('check_timetable', q)).changed, undefined);
    student.timetables = [plan, plan];
    assert.match((await call('check_timetable', q)).error, /unique/);
    student.timetables = [{ ...plan, term: '2024-1' }];
    assert.match((await call('check_timetable', q)).error, /semester/);
  } finally { student = { on: false }; }
});

test('assistant uses the same campus and file switches before returning cached data', async t => {
  const off = { booleanValue: true };
  switches = { drive_files_off: off, seating_hyderabad_off: off, degree_audit_hyderabad_off: off };
  t.mock.timers.enable({ apis: ['Date'], now: Date.now() + 120_000 });
  const c = connect();
  const run = async (name, args) => body(await c.modern('tools/call', { name, arguments: args }));
  try {
    assert.match((await run('read_file', { id: 'open' })).error, /paused/);
    assert.match((await run('find_past_papers', { courses: ['CS F215'] })).error, /paused/);
    assert.match((await run('exam_seating', {})).error, /paused/);
    assert.match((await run('degree_progress', { completed_through: '2-1', branch: 'A7' })).error, /paused/);
    assert.doesNotMatch((await run('exam_seating', { campus: 'goa' })).error || '', /paused/);
  } finally {
    switches = {};
  }
});

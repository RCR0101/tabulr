import test from 'node:test';
import assert from 'node:assert/strict';
import { changesTo, recordChanges } from '../src/changes.js';
import { degreeProgress, savedTimetables } from '../src/planning.js';
import { checkTimetable, coreCourses, listElectives } from '../src/tools.js';
import { refresh } from '../src/snapshot.js';

const section = (sectionId, day, hour, more = {}) => ({ sectionId, type: sectionId[0], instructor: 'A', room: 'F1', schedule: [{ days: [day], hours: [hour] }], ...more });
const exam = (date) => ({ date: `${date}T00:00:00.000Z`, timeSlot: 'FN' });
const at = (courses, campus = 'goa') => ({ campus, titles: {}, courses });
const first = at({ 'CS F1': { end_sem_exam: exam('2026-12-01'), sections: [section('L1', 'M', 2), section('P1', 'T', 3), section('P2', 'W', 3)] } });
const second = at({ 'CS F1': { end_sem_exam: exam('2026-12-03'), sections: [section('L1', 'M', 2, { instructor: 'a ' }), section('P1', 'Th', 3)] } });
const picks = [{ code: 'CS F1', id: 'L1' }, { code: 'CS F1', id: 'P1' }];
const upload = (n) => ({ on: `2026-09-0${n}T10:00:00Z`, version: String(n) });

test('an upload records what moved, and only that', () => {
  const log = recordChanges(null, first, second, upload(1));
  assert.deepEqual(changesTo(second, log, picks), [
    'CS F1: compre was Tue 1 Dec, 10:00AM-1:00PM, now Thu 3 Dec, 10:00AM-1:00PM (timetable update of Tue 1 Sep)',
    'CS F1 P1: time was T 10AM, now Th 10AM (timetable update of Tue 1 Sep)',
  ]);
  assert.equal(recordChanges(null, first, first, upload(1)), null); // nothing to write
  assert.equal(recordChanges(log, first, second, upload(1)).updates.length, 1); // run twice
  const back = recordChanges(log, second, first, upload(2));
  assert.deepEqual(changesTo(first, back, picks), []); // moved and moved back
  assert.equal(changesTo(first, back, picks, '2026-09-01T12:00:00Z').length, 2); // unless they looked in between
  const later = at({ 'CS F1': { ...first.courses['CS F1'], end_sem_exam: exam('2027-05-01') } });
  assert.deepEqual(recordChanges(log, second, later, upload(3)), { term: '2026-2', updates: [] });
  assert.deepEqual(changesTo(later, log, picks), []);
});

test('a timetable says what changed in it, and why a section is gone', () => {
  const log = recordChanges(null, first, second, upload(1));
  assert.equal(checkTimetable(second, { sections: ['CS F1 L1', 'CS F1 P1'] }, {}, null, log).changed.length, 2);
  assert.throws(() => checkTimetable(second, { sections: ['CS F1 P2'] }, {}, null, log), /has no section P2\. It was removed in the timetable update of Tue 1 Sep\. Its sections/);
  const saved = (updated) => savedTimetables(second, {}, { on: true, timetables: [{ name: 'A', campus: 'goa', updated, picks: [['CS F1', 'P1']] }] }, log);
  assert.equal(saved('2026-08-30T00:00:00Z').changed_since_saved.length, 2);
  assert.equal(saved('2026-09-02T00:00:00Z').changed_since_saved, undefined);
});

test('the refresh keeps the record beside the new snapshot', async () => {
  const value = (v) => (v === null ? { nullValue: null } : Array.isArray(v) ? { arrayValue: { values: v.map(value) } }
    : typeof v === 'object' ? { mapValue: { fields: Object.fromEntries(Object.entries(v).map(([k, x]) => [k, value(x)])) } }
      : typeof v === 'number' ? { integerValue: String(v) } : { stringValue: v });
  const doc = (o) => ({ fields: value(o).mapValue.fields });
  const real = globalThis.fetch;
  const bucket = new Map([['mcp/goa.json', { body: JSON.stringify(first), version: '1' }]]);
  const SNAPSHOTS = {
    head: async (k) => (bucket.has(k) ? { customMetadata: { version: bucket.get(k).version } } : null),
    get: async (k) => (bucket.has(k) ? { json: async () => JSON.parse(bucket.get(k).body) } : null),
    put: async (k, body, o) => { bucket.set(k, { body, version: o?.customMetadata?.version }); },
  };
  globalThis.fetch = async (url) => {
    const u = String(url);
    if (u.includes('mcpData')) return Response.json({});
    if (u.includes('/goa/metadata/current')) return Response.json(doc({ version: '2', lastUpdated: upload(1).on }));
    if (u.includes('/goa/timetable')) return Response.json({ documents: [{ name: 'x/CS_F1', ...doc(second.courses['CS F1']) }] });
    return u.includes('pageSize') ? Response.json({}) : new Response('', { status: 404 });
  };
  try {
    assert.ok((await refresh({ SNAPSHOTS })).includes('mcp/changes-goa.json'));
    assert.equal(JSON.parse(bucket.get('mcp/goa.json').body).version, '2');
    assert.equal(changesTo(second, JSON.parse(bucket.get('mcp/changes-goa.json').body), picks).length, 2);
    // A damaged record must not stop the timetable going out.
    bucket.set('mcp/goa.json', { body: '{', version: '1' });
    await refresh({ SNAPSHOTS });
    assert.equal(bucket.get('mcp/goa.json').version, '2');
  } finally { globalThis.fetch = real; }
});

const group = (...codes) => ({ options: codes.map((c) => { const [course_code, type = 'pre'] = c.split(':'); return { course_code, type }; }) });
const ref = {
  branches: { A7: { cdcs: { '1-1': ['MATH F111'], '2-1': ['CS F211', 'ECON F211|MGTS F211'], '2-2': ['CS F212', 'CS F241', 'CS F303'] }, dels: ['CS F407'], huels: ['HSS F221'] } },
  duplicates: { 'IS F211': ['CS F211'] },
  prereqs: {
    'CS F212': { groups: [group('CS F211')], erp_groups: [group('CS F999')] },
    'CS F241': { groups: [group('CS F215'), group('CS F215')] },
    'CS F303': { groups: [group('CS F241:co/pre')] },
  },
};
const now = at({ 'CS F212': {}, 'CS F241': {}, 'CS F303': {}, 'MGTS F211': {} });
now.titles = Object.fromEntries(['MATH F111', 'IS F211', 'CS F407', 'HSS F221', 'CS F211'].map((c) => [c, '']));

test('what is left of a degree comes from the chart, prerequisites included', () => {
  const r = degreeProgress(now, ref, { branch: 'A7', completed_through: '1-1', completed: ['IS F211', 'CS F407'] });
  assert.deepEqual(r.compulsory, { done: 2, of: 6, remaining: { '2-1': ['ECON F211 or MGTS F211'], '2-2': ['CS F212', 'CS F241', 'CS F303'] } });
  assert.deepEqual(r.can_take_now, ['MGTS F211', 'CS F212, though the ERP also asks for CS F999', 'CS F303']);
  assert.deepEqual(r.waiting_on_prerequisites, [{ course: 'CS F241', needs: ['CS F215'] }]);
  assert.deepEqual(r.electives_done, { discipline: ['CS F407'], humanities: [] });
  assert.match(r.note, /doesn't know how many electives/);
  assert.throws(() => degreeProgress(now, ref, { branch: 'A7' }), /completed_through/);
  assert.throws(() => degreeProgress(now, ref, { branch: 'A7', completed_through: 'second year' }), /like "2-2"/);
});

test('next semester counts what they are taking now', () => {
  const ask = (taking) => degreeProgress(now, ref, { branch: 'A7', completed_through: '1-1', taking }).next_semester;
  const open = ask(['CS F211']).compulsory_open;
  assert.ok(open.some((c) => c.startsWith('CS F212')));
  assert.ok(!open.some((c) => c.startsWith('CS F211')));
  assert.ok(!ask(['HSS F221']).compulsory_open.some((c) => c.startsWith('CS F212')));
  assert.equal(degreeProgress(now, ref, { branch: 'A7', completed_through: '1-1' }).next_semester, undefined);
});

test('each batch gets its own curriculum', () => {
  const A7 = { ...ref.branches.A7, by_batch: { 2024: { '1-1': ['MATH F112'] }, 2026: { '2-1': [], '2-2': [] } } };
  const r = (batch, through = '1-1') => degreeProgress(now, { ...ref, branches: { A7 } }, { branch: 'A7', completed_through: through }, { batch });
  assert.deepEqual([r(2023).batch, r(2023).compulsory.of], ['2024 and earlier', 6]);
  assert.equal(r(2025).not_published_yet, undefined);
  assert.deepEqual(r(2027).compulsory, { done: 1, of: 1, remaining: {} });
  assert.match(r(2027).not_published_yet, /not published years 2 to 4/);
  const core = (batch, sem) => coreCourses(now, { ...ref, branches: { A7 } }, { branch: 'A7', year_semester: sem }, { batch });
  assert.deepEqual(core(2021, '1-1').compulsory.map((c) => c.code), ['MATH F112']);
  assert.throws(() => core(2026, '2-1'), /not published years 2 to 4/);
});

test('progress towards a minor counts alternatives', () => {
  const minors = [{ name: 'Finance', minCourses: 5, verified: true, groups: [{ name: 'Core', required: 2, courses: [{ code: 'ECON F9', alternatives: ['CS F407'] }, { code: 'FIN F1' }] }] }];
  const { minor } = degreeProgress(now, ref, { branch: 'A7', completed: ['CS F407', 'HSS F221'], minor: 'finance' }, {}, minors);
  assert.deepEqual([minor.courses_done, minor.groups[0].done, minor.groups[0].not_done], [1, ['ECON F9'], ['FIN F1']]);
});

test('electives with room around their compre come first', () => {
  const s = at({
    'CS F1': { end_sem_exam: exam('2026-12-05'), sections: [section('L1', 'M', 1)] },
    'HSS F1': { end_sem_exam: exam('2026-12-06'), sections: [section('L1', 'T', 1)] },
    'HSS F2': { end_sem_exam: exam('2026-12-15'), sections: [section('L1', 'T', 2)] },
  });
  const r = listElectives(s, { branches: { A7: { cdcs: {}, huels: ['HSS F1', 'HSS F2'] } }, prereqs: {} }, { branch: 'A7', kind: 'HUEL', sections: ['CS F1 L1'] });
  assert.deepEqual(r.fits.map((f) => [f.code, f.nearest_compre]), [['HSS F2', undefined], ['HSS F1', '1 day from CS F1']]);
});

test('a timetable saved in IST just before a UTC-stamped upload is told about it', () => {
  const log = recordChanges(null, first, second, upload(1)); // 10:00Z, 3:30PM in India
  assert.equal(changesTo(second, log, picks, '2026-09-01T14:00:00.000').length, 2);
  assert.equal(changesTo(second, log, picks, '2026-09-01T16:00:00.000').length, 0);
});

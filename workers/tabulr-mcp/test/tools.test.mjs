// npm test (in workers/tabulr-mcp). Real Hyderabad data, trimmed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import {
  ToolError, validate, normCode, searchCourses, getSections, checkTimetable, listElectives,
  getPrerequisites, findPastPapers, shardId,
} from '../src/tools.js';

globalThis.self ??= globalThis;
await import('../src/generator.js');

const fx = (f) => JSON.parse(readFileSync(new URL(`./fixtures/${f}`, import.meta.url)));
const snap = fx('hyderabad-mini.json');
const ref = fx('reference-mini.json');
const err = (fn, re) => assert.throws(fn, (e) => e instanceof ToolError && re.test(e.message));

test('codes are normalised however they are typed', () => {
  for (const s of ['cs f212', 'CSF212', 'cs-f212', ' CS  F212 ']) assert.equal(normCode(s), 'CS F212');
  assert.equal(shardId('BITS F/A'), 'BITS_F-A');
});

test('hostile arguments are refused before any tool runs', () => {
  const schema = {
    properties: {
      query: { type: 'string', description: 'words' }, kind: { type: 'string', enum: ['DEL'] },
      n: { type: 'integer', minimum: 1, maximum: 3 }, list: { type: 'array', maxItems: 2, items: { type: 'string' } },
    },
    required: ['query'],
  };
  assert.deepEqual(validate(schema, { query: 'a', n: 2, extra: 1 }), { query: 'a', n: 2 });
  for (const [bad, re] of [
    [null, /object/], [[], /object/], [{}, /query is required/], [{ query: 1 }, /text/], [{ query: 'q'.repeat(101) }, /too long/],
    [{ query: 'a', kind: 'x' }, /one of DEL/], [{ query: 'a', n: 9 }, /from 1 to 3/], [{ query: 'a', n: 1.5 }, /whole number/],
    [{ query: 'a', list: ['a', 'b', 'c'] }, /at most 2/], [{ query: 'a', list: [{}] }, /text/], [{ query: 'a', list: 'ab' }, /list/],
  ]) err(() => validate(schema, bad), re);
});

test('search finds by code prefix and title words, offered first', () => {
  const r = searchCourses(snap, { query: 'cs f21' });
  assert.ok(r.results.slice(0, 4).every((c) => c.offered_this_semester));
  assert.ok(r.results.some((c) => c.code === 'CS F211' && !c.offered_this_semester));
  const t = searchCourses(snap, { query: 'object oriented' });
  assert.equal(t.results[0].code, 'CS F213');
  err(() => searchCourses(snap, { query: 'x' }), /at least 2/);
});

test('sections come grouped by type with exam dates', () => {
  const r = getSections(snap, { course: 'cs f212' });
  assert.deepEqual(r.pick_one_each_of, ['L', 'P']);
  assert.equal(r.lectures[0].id, 'L1');
  assert.match(r.lectures[0].times[0], /^MWF 10AM$/);
  assert.match(r.midsem, /^\d{4}-\d{2}-\d{2} /);
});

test('a course not offered says so, and a typo gets suggestions', () => {
  err(() => getSections(snap, { course: 'CS F211' }), /not offered at hyderabad/);
  err(() => getSections(snap, { course: 'CS F2l2' }), /Did you mean CS F212/);
});

test('check_timetable finds class clashes, exam clashes and missing types', () => {
  const ok = checkTimetable(snap, { sections: ['CS F212 L1', 'CS F212 P1', 'MATH F211 L1', 'MATH F211 T1'] });
  assert.equal(ok.clash_free, true);
  assert.deepEqual(ok.incomplete, []);
  const exam = checkTimetable(snap, { sections: ['ECON F211 L4', 'MGTS F211 L1'] });
  assert.equal(exam.clash_free, false);
  assert.match(exam.exam_clashes[0], /^Midsem .*ECON F211|MGTS F211/);
  const part = checkTimetable(snap, { sections: ['CS F212 L1'] });
  assert.deepEqual(part.incomplete, ['CS F212 needs a practical section']);
  err(() => checkTimetable(snap, { sections: ['CS F212 L9'] }), /has no section L9. Its sections: /);
  err(() => checkTimetable(snap, { sections: ['CS F212'] }), /like "CS F211 L1"/);
});

test('electives are filtered to what is offered', () => {
  const r = listElectives(snap, ref, { branch: 'a7', kind: 'huel' });
  assert.equal(r.branch, 'A7');
  assert.ok(r.offered_this_semester.every((c) => snap.courses[c.code]));
  err(() => listElectives(snap, ref, { branch: 'Z9', kind: 'DEL' }), /Branch codes: A7/);
  err(() => listElectives(snap, ref, { branch: 'A7', kind: 'OPEL' }), /DEL.*HUEL/);
});

test('prerequisites read as all_of any_of', () => {
  const r = getPrerequisites(ref, snap, { course: 'CS F211' });
  assert.deepEqual(r.all_of, [{ any_of: ['CS F222', 'MATH F213'] }]);
});

test('past papers: filtered, newest first, solutions paired by the app\'s rule', () => {
  const shard = { files: [
    { id: 'q1', resource_type: 'pyq', name: 'Quiz-1.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-1.pdf' },
    { id: 'q2', resource_type: 'pyq', name: 'Quiz-2.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-2.pdf' },
    { id: 's2', resource_type: 'solutions', name: 'Quiz-2-soln.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-2-soln.pdf' },
    { id: 'm', resource_type: 'pyq', name: 'Midsem.pdf', exam: 'midsem', acad_year: 2023, semester: 2, storagePath: 'd/Midsem.pdf' },
  ] };
  const pairs = (files) => JSON.parse(globalThis.tabulrSolutions(JSON.stringify(files)));
  const link = (p) => `L:${p}`;
  const r = findPastPapers(shard, pairs, { course: 'CS F211' }, link);
  assert.deepEqual(r.papers.map((p) => p.name), ['Midsem.pdf', 'Quiz-1.pdf', 'Quiz-2.pdf']);
  assert.equal(r.papers[2].solution.link, 'L:d/Quiz-2-soln.pdf');
  assert.equal(r.papers[1].solution, undefined);
  assert.equal(findPastPapers(shard, pairs, { course: 'CS F211', exam: 'midsem' }, link).papers.length, 1);
  err(() => findPastPapers(shard, pairs, { course: 'CS F211', exam: 'compre' }, link), /Exams it has: quiz, midsem/);
  err(() => findPastPapers(null, pairs, { course: 'CS F211' }, link), /No past papers filed/);
});

// The Dart test test/tool/mcp_generator_golden_test.dart checks the app's
// generator against this same file, so the two can't drift unnoticed.
test('the compiled generator matches the golden options', async () => {
  const req = { mandatory: ['CS F212', 'MATH F211', 'ECON F211', 'CS F213'], freeDays: ['S'], campus: 'hyderabad', limit: 3 };
  const out = JSON.parse(await globalThis.tabulrGenerate(JSON.stringify(snap.courses), JSON.stringify(req)));
  const got = out.options.map((o) => o.sections.map((s) => `${s.course} ${s.section}`).sort());
  const file = new URL('./fixtures/generator-golden.json', import.meta.url);
  if (!existsSync(file)) writeFileSync(file, JSON.stringify({ request: req, options: got }, null, 1));
  assert.deepEqual(got, JSON.parse(readFileSync(file)).options);
  const clash = JSON.parse(await globalThis.tabulrGenerate(JSON.stringify(snap.courses), JSON.stringify({ mandatory: ['ECON F211', 'MGTS F211'] })));
  assert.match(clash.error, /Midsem clash/);
});

// npm test (in workers/tabulr-mcp). Real Hyderabad data, trimmed.
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, writeFileSync, existsSync } from 'node:fs';
import { Ask, SETTLED, ToolError, askAsText, normCode, parseBranch, resolveCourses } from '../src/names.js';
import {
  termOf, validate, coreChart, coreCourses, forgottenCore, linkIn, checkTerm, searchCourses, getSections, compareWeeks, checkTimetable, listElectives, getPrerequisites,
  findPastPapers, readFile, shardId, semesterOf, openLink, generateRequest, describeOptions, swapSection, askWhatToDrop, unplaceable, withOtherWeeks,
} from '../src/tools.js';

globalThis.self ??= globalThis;
await import('../src/generator.js');

const fx = (f) => JSON.parse(readFileSync(new URL(`./fixtures/${f}`, import.meta.url)));
const snap = fx('hyderabad-mini.json');
const ref = fx('reference-mini.json');
const err = (fn, re) => assert.throws(fn, (e) => e instanceof ToolError && re.test(e.message));

test('codes are normalised however they are typed', () => {
  for (const s of ['cs f212', 'CSF212', 'cs-f212', ' CS  F212 ']) assert.equal(normCode(s), 'CS F212');
  assert.equal(normCode('cs fg513'), 'CS FG513');
  assert.equal(normCode('bits f240(rmit)'), 'BITS F240 (RMIT)');
  assert.equal(shardId('BITS F/A'), 'BITS_F-A');
});

test('hostile arguments are refused before any tool runs', () => {
  const schema = {
    properties: {
      query: { type: 'string', description: 'words' }, kind: { type: 'string', enum: ['DEL'] },
      n: { type: 'integer', minimum: 1, maximum: 3 }, on: { type: 'boolean' }, list: { type: 'array', maxItems: 2, items: { type: 'string' } },
    },
    required: ['query'],
  };
  assert.deepEqual(validate(schema, { query: 'a', n: 2, extra: 1 }), { query: 'a', n: 2 });
  // Sent as text by an assistant that has an old tool list.
  assert.deepEqual(validate(schema, { query: 'a', n: '2', on: 'true', list: 'ab' }), { query: 'a', n: 2, on: true, list: ['ab'] });
  assert.deepEqual(validate(schema, { query: 'a', list: '["x","y"]' }).list, ['x', 'y']);
  for (const [bad, re] of [
    [null, /object/], [[], /object/], [{}, /query is required/], [{ query: 1 }, /text/], [{ query: 'q'.repeat(101) }, /too long/],
    [{ query: 'a', kind: 'x' }, /one of DEL/], [{ query: 'a', n: 9 }, /from 1 to 3/], [{ query: 'a', n: 1.5 }, /whole number/],
    [{ query: 'a', list: ['a', 'b', 'c'] }, /at most 2/], [{ query: 'a', list: [{}] }, /text/], [{ query: 'a', list: '[oops' }, /list/],
    [{ query: 'a', n: 'two' }, /whole number/], [{ query: 'a', on: 'yes' }, /true or false/],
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
  const r = getSections(snap, { courses: ['cs f212'] }).courses[0];
  assert.deepEqual(r.pick_one_each_of, ['L', 'P']);
  assert.equal(r.lectures[0].id, 'L1');
  assert.match(r.lectures[0].times[0], /^MWF 10AM$/);
  assert.match(r.midsem, /^\d{4}-\d{2}-\d{2} /);
});

// Digital Design runs under two departments' codes, as it does for real.
const shared = {
  ...snap,
  titles: { ...snap.titles, 'EEE F215': 'DIGITAL DESIGN', 'CS F372': 'OPERATING SYSTEMS', 'BITS F316': 'NONLINEAR DYNA & CHAOS' },
  courses: { ...snap.courses, 'EEE F215': snap.courses['CS F215'], 'BITS F316': snap.courses['CS F215'] },
};

test('courses are found the way students say them', () => {
  const one = (raw) => resolveCourses(shared, [raw])[0];
  for (const [said, code] of [
    ['DBMS', 'CS F212'], ['database systems', 'CS F212'], ['databases', 'CS F212'], ['OOP', 'CS F213'],
    ['object oriented programming', 'CS F213'], ['m3', 'MATH F211'], ['POM', 'MGTS F211'], ['cs f214', 'CS F214'],
    ['logic in computer science', 'CS F214'], ['principles of economics', 'ECON F211'],
  ]) assert.equal(one(said), code, said);
  // "OS" is Operating Systems, never chaOS.
  err(() => one('os'), /^Operating Systems \(CS F372\) is not offered at Hyderabad/);
  // A longer title that happens to be running isn't what was meant.
  const macro = { ...shared, titles: { ...shared.titles, 'ECON C321': 'MACROECONOMICS', 'ECON F420': 'APPLIED MACROECONOMETRICS' }, courses: { ...shared.courses, 'ECON F420': snap.courses['ECON F211'] } };
  err(() => resolveCourses(macro, ['macro']), /^Macroeconomics \(ECON F243\) is not offered .* Applied Macroeconometrics \(ECON F420\)/);
  err(() => one('mathematics ii'), /No course/);
  err(() => one('micro economics'), /^Microeconomics \(ECON F242\) is not offered/);
  err(() => one('basket weaving'), /No course BASKET WEAVING/);
  assert.equal(resolveCourses(shared, ['DSA'], {}, { offered: false })[0], 'CS F211');
  assert.equal(searchCourses(shared, { query: 'dbms' }).results[0].code, 'CS F212');
  assert.equal(getSections(snap, { courses: ['dbms'] }).courses[0].title, 'Database Systems');
  assert.equal(checkTimetable(snap, { sections: ['DBMS L1', 'database systems P1'] }).courses[0], 'Database Systems (CS F212)');
});

test('a name that fits several courses is asked about, never guessed', () => {
  const ask = (answers) => { try { return resolveCourses(shared, ['DBMS', 'Digital Design'], answers); } catch (e) { assert.ok(e instanceof Ask, e); return e; } };
  // First the branch, which settles this name and later ones.
  assert.deepEqual(Object.keys(ask({}).fields), ['branch', 'branch2']);
  const mech = { branch: 'A4' };
  const field = ask(mech).fields.course_DIGITALDESIGN;
  assert.deepEqual(field.oneOf.map((o) => o.title), ['Digital Design (CS F215)', 'Digital Design (EEE F215)']);
  assert.deepEqual(ask({ ...mech, course_DIGITALDESIGN: 'EEE F215' }), ['CS F212', 'EEE F215']);
  // An answer that wasn't one of the choices is no answer.
  assert.ok(ask({ ...mech, course_DIGITALDESIGN: 'MGTS F211' }) instanceof Ask);
  assert.deepEqual(askAsText(ask(mech)).questions[0].options, ['Digital Design (CS F215)', 'Digital Design (EEE F215)']);
});

test('a nickname for something not running now still means one course', () => {
  const s = { ...snap, titles: { ...snap.titles, 'ECOM F211': 'DATA STRUCTURES & ALGO', 'MAC F244': 'DATA STRUCTURES & ALGO' } };
  assert.deepEqual(resolveCourses(s, ['DSA'], {}, { offered: false }), ['CS F211']);
});

test('a known branch picks its own department\'s course, and says so', () => {
  const answers = { branch: 'B4+A7' };
  assert.deepEqual(resolveCourses(shared, ['Digital Design', 'Principles of Economics (ECON F211)'], answers), ['CS F215', 'ECON F211']);
  assert.deepEqual(answers[SETTLED], { 'Digital Design': 'Digital Design (CS F215)' });
  assert.equal(JSON.stringify(answers), '{"branch":"B4+A7"}');
  assert.equal(parseBranch('computer science'), 'A7');
  assert.equal(parseBranch('b4 + a7'), 'B4+A7');
  assert.equal(parseBranch('economics'), 'B3');
  err(() => parseBranch('wizardry'), /No branch "wizardry"\. Branches: A1 Chemical/);
});

test('two exams in one slot become a choice, not a dead end', () => {
  const args = { mandatory: ['ECON F211', 'MGTS F211', 'DBMS'], askPreferences: false };
  let ask;
  try { generateRequest(snap, args, {}, true); } catch (e) { ask = e; }
  const [key, ...more] = Object.keys(ask.fields);
  assert.deepEqual(more, []); // these two clash in both exams; asked once
  assert.match(key, /^midsem_\w+$/);
  assert.deepEqual(ask.fields[key].oneOf.map((o) => o.const), ['ECON F211', 'MGTS F211']);
  assert.deepEqual(generateRequest(snap, args, { [key]: 'MGTS F211' }).mandatory, ['MGTS F211', 'CS F212']);
  assert.deepEqual(generateRequest(snap, { ...args, mandatory: ['DBMS', 'OOP'] }, { give_up: 'CS F213' }).mandatory, ['CS F212']);
});

test('courses that can\'t share a week: only the ones worth dropping are offered', async () => {
  const req = { mandatory: ['CS F212', 'CS F213', 'MATH F211'], campus: 'hyderabad' };
  const withoutOop = async (r) => ({ options: r.mandatory.includes('CS F213') ? [] : [{}] });
  const ask = await askWhatToDrop(snap, req, withoutOop);
  assert.deepEqual(ask.fields.give_up.oneOf.map((o) => o.const), ['CS F213']);
  assert.ok(await askWhatToDrop(snap, req, async () => ({ options: [] })) instanceof ToolError);
});

test('other kinds of week are looked for, without breaking what was asked', async () => {
  const section = (sectionId, day, hour) => ({ sectionId, type: 'L', schedule: [{ days: [day], hours: [hour] }] });
  const s = { campus: 'goa', titles: {}, courses: { A: { sections: [section('L1', 'M', 1), section('L2', 'F', 4)] }, B: { sections: [section('L1', 'M', 5), section('L2', 'F', 5)] } } };
  const week = (a, b) => ({ rank: 1, pros: [], cons: [], exams: {}, sections: [{ course: 'A', section: a }, ...(b ? [{ course: 'B', section: b }] : [])] });
  const tried = [];
  const generate = async (r) => { tried.push(r); return { options: [week('L2', 'L2'), week('L2', null)] }; };
  const out = await withOtherWeeks(s, { earliest: undefined }, { options: [week('L1', 'L1')] }, generate);
  assert.deepEqual(tried.map(({ minimizeGaps, earliest, freeDays }) => minimizeGaps ?? earliest ?? freeDays), [true, 2, ['M']]);
  const shown = describeOptions(s, out).options;
  // The one-course week would win every goal; it isn't the same timetable.
  assert.deepEqual(shown.map((o) => o.best_for), ['Best match overall', 'No 8AM classes; Fewest gaps (0 free hours between classes a week)']);
  // Asked for Friday free: a Friday week is no alternative.
  const kept = await withOtherWeeks(s, { freeDays: ['F'] }, { options: [week('L1', 'L1')] }, generate);
  assert.equal(kept.options.length, 1);
});

test('a timetable comes with a sorted list to register from, exams included', () => {
  const r = checkTimetable(snap, { sections: ['MATH F211 T2', 'CS F212 P2', 'MATH F211 L1', 'CS F212 L1'] });
  assert.deepEqual(r.registration.map((x) => [x.code, x.sections.join(' ')]), [['CS F212', 'L1 P2'], ['MATH F211', 'L1 T2']]);
  assert.equal(r.registration[0].midsem, 'Wed 7 Oct, 4:00PM-5:30PM');
  const lines = r.registration_table.split('\n');
  assert.equal(lines[0], '**Course registration list** (2 courses, 7 units)');
  assert.equal(lines[2], '| Code | Course | Sections | If full | Units | Midsem | Compre |');
  assert.match(lines[4], /^\| \*\*CS F212\*\* \| Database Systems \| \*\*L1, P2\*\* \| P2 → P\d.* \| 4 \| Wed 7 Oct, 4:00PM-5:30PM \| Tue 8 Dec, 9:30AM-12:30PM \|$/);
  // Every backup really does fit, one swap at a time.
  let tried = 0;
  for (const row of r.registration) for (const [id, to] of Object.entries(row.if_full)) for (const other of to) {
    const picks = r.registration.flatMap((x) => x.sections.map((s) => `${x.code} ${x === row && s === id ? other : s}`));
    const again = checkTimetable(snap, { sections: picks });
    assert.deepEqual([again.class_clashes, again.incomplete], [[], []], `${row.code} ${id} -> ${other}`);
    tried++;
  }
  assert.ok(tried >= 3);
  // Ids broken over two lines, kinds that aren't L/T/P, and no exams yet.
  const odd = { campus: 'goa', titles: {}, courses: { 'X F2': { sections: [{ sectionId: 'R1', type: 'R' }, { sectionId: 'L2R\nM', type: 'L' }] } } };
  const [row] = checkTimetable(odd, { sections: [['X F2', 'R1'], ['X F2', 'L2R\nM']] }).registration;
  assert.deepEqual([row.sections, row.midsem, row.units], [['L2RM', 'R1'], 'none listed', null]);
});

test('a 2026 timetable is counted in credit hours', () => {
  const lab = (type) => [{ sectionId: `${type}1`, type, schedule: [{ days: ['M'], hours: [type === 'L' ? 1 : 2] }] }];
  const s = { campus: 'goa', titles: {}, courses: {
    'MATH U101': { total_credits: 0, total_credit_hours: 10, sections: lab('L') },
    'ME U103': { total_credits: 3, total_credit_hours: 12, sections: lab('P') },
    'CS F211': { total_credits: 4, sections: [{ sectionId: 'L1', type: 'L', schedule: [{ days: ['T'], hours: [1] }] }] },
  } };
  const r = checkTimetable(s, { sections: [['MATH U101', 'L1'], ['ME U103', 'P1']] });
  assert.deepEqual([r.credit_hours, r.units], [22, undefined]);
  assert.match(r.registration_table, /2 courses, 22 credit hours/);
  assert.match(r.registration_table, /\| Credit hours \| Midsem/);
  assert.equal(checkTimetable(s, { sections: [['CS F211', 'L1']] }).units, 4);
  // Goa's code for what the chart calls BITS U103.
  const ref = { branches: { A7: { cdcs: { '1-1': ['MATH U101', 'BITS U103'] } } }, prereqs: {} };
  const core = coreCourses(s, ref, { branch: 'A7', year_semester: '1-1' }).compulsory;
  assert.deepEqual(core.map((c) => [c.code, c.credit_hours, c.offered_this_semester]), [['MATH U101', 10, true], ['ME U103', 12, true]]);
});

test('exams that crowd together are pointed out', () => {
  const day = (d) => ({ date: `2026-12-${d}T00:00:00.000Z`, timeSlot: 'FN' });
  const at = (...days) => {
    const s = { campus: 'goa', titles: {}, courses: Object.fromEntries(days.map((d, i) => [`X F${i}`, { end_sem_exam: day(d), sections: [{ sectionId: 'L1', type: 'L' }] }])) };
    return checkTimetable(s, { sections: days.map((_, i) => [`X F${i}`, 'L1']) }).exam_crunch;
  };
  assert.deepEqual(at('01', '02', '03', '09'), ['3 compres in 3 days, Tue 1 Dec to Thu 3 Dec']);
  assert.deepEqual(at('01', '01'), ['2 compres on Tue 1 Dec: X F0, X F1']);
  assert.equal(at('01', '02', '05', '08'), undefined);
});

test('one section is swapped around the rest', () => {
  const section = (sectionId, day, hour, instructor = 'X') => ({ sectionId, type: sectionId[0], instructor, schedule: [{ days: [day], hours: [hour] }] });
  const s = {
    campus: 'goa', titles: { 'CS F111': 'PROGRAMMING', 'MATH F111': 'MATHS' },
    courses: {
      'CS F111': { sections: [section('L1', 'M', 1)] },
      'MATH F111': { sections: [section('L1', 'T', 2), section('T1', 'W', 3), section('T2', 'M', 1), section('T3', 'Th', 4, 'A'), section('T4', 'Th', 4, 'B')] },
    },
  };
  const now = ['CS F111 L1', 'MATH F111 L1', 'MATH F111 T1'];
  const r = swapSection(s, { sections: now, course: 'maths', type: 'tutorial' });
  const links = r.changes[0].fits[0].section_links;
  assert.ok(linkIn([links.T4]).picks.some(([, id]) => id === 'T4'));
  assert.equal(links.T3, r.changes[0].fits[0].open_in_tabulr);
  assert.deepEqual(r.changes, [{
    type: 'tutorial', now: 'T1 W 10AM',
    fits: [{ section_links: links, sections: ['T3 (A)', 'T4 (B)'], times: 'Th 11AM', open_in_tabulr: 'https://tabulr.net/s/goa-x.CSF111_L1.MATHF111_L1_T3.833qg9.~My_timetable' }],
    clash: [{ sections: ['T2 (X)'], times: 'M 8AM', clashes_with: ['Programming (CS F111) L1'] }],
  }]);
  const add = swapSection(s, { sections: ['CS F111 L1'], course: 'maths' });
  assert.deepEqual(add.changes.map((c) => [c.type, c.now, c.fits.length]), [['lecture', null, 1], ['tutorial', null, 2]]);
  err(() => swapSection(s, { sections: now, course: 'maths', type: 'practical' }), /no practical sections/);
});

test('the week is asked about once, and only if nothing was said', () => {
  const args = { mandatory: ['DBMS'], optional: ['CS F212', 'OOP'] };
  const asks = (a, answers, can = true) => { try { generateRequest(snap, a, answers, can); return false; } catch (e) { assert.ok(e instanceof Ask, e); return e; } };
  assert.match(asks(args, {}).message, /^Building for the Hyderabad campus\. How would/);
  assert.equal(asks({ ...args, freeDays: ['S'] }, {}), false);
  assert.equal(asks({ ...args, askPreferences: false }, {}), false);
  assert.equal(asks(args, {}, false), false);
  assert.deepEqual(generateRequest(snap, args, { asked: true, free_day: 'F', earliest: '2', lunch: true, compact: false }, true),
    { mandatory: ['CS F212'], optional: ['CS F213'], freeDays: ['F'], earliest: 2, protectLunch: true, campus: 'hyderabad' });
  assert.deepEqual(generateRequest(snap, args, { asked: true, free_day: 'any', earliest: 'any' }, true),
    { mandatory: ['CS F212'], optional: ['CS F213'], campus: 'hyderabad' });
});

test('a course not offered says so, and a typo gets suggestions', () => {
  err(() => getSections(snap, { courses: ['CS F211'] }), /^Data Structures & Algorithms \(CS F211\) is not offered at Hyderabad/);
  err(() => getSections(snap, { courses: ['CS F2l2'] }), /Did you mean Database Systems \(CS F212\)/);
});

test('one practical per course on typed picks, links and swaps', () => {
  const sections = ['DBMS L1', 'DBMS P1', 'CS F212 P2'];
  const linked = [['CSF212', 'L1'], ['CSF212', 'P1'], ['CSF212', 'P2']];
  for (const input of [sections, linked]) {
    err(() => checkTimetable(snap, { sections: input }), /P1.*P2/);
    err(() => swapSection(snap, { sections: input, course: 'DBMS' }), /P1.*P2/);
  }
  const clean = checkTimetable(snap, { sections: ['DBMS L1', 'DBMS P1', 'CS F212 P1'] });
  assert.equal(clean.sections.length, 2);
  assert.equal(clean.draft, false);
  const partial = checkTimetable(snap, { sections: ['DBMS L1'] });
  assert.equal(partial.draft, true);
  assert.equal(partial.clash_free, true);
});

test('check_timetable finds class clashes, exam clashes and missing types', () => {
  const ok = checkTimetable(snap, { sections: ['CS F212 L1', 'CS F212 P1', 'MATH F211 L1', 'MATH F211 T1'] });
  assert.equal(ok.clash_free, true);
  assert.deepEqual(ok.incomplete, []);
  const exam = checkTimetable(snap, { sections: ['ECON F211 L4', 'MGTS F211 L1'] });
  assert.equal(exam.clash_free, false);
  assert.match(exam.exam_clashes[0], /^Midsem .*Principles of Economics \(ECON F211\) and Principles of Management \(MGTS F211\)/);
  const part = checkTimetable(snap, { sections: ['CS F212 L1'] });
  assert.deepEqual(part.incomplete, ['Database Systems (CS F212) needs a practical section']);
  err(() => checkTimetable(snap, { sections: ['CS F212 L9'] }), /has no section L9. Its sections: /);
  err(() => checkTimetable(snap, { sections: ['CS F212'] }), /like "CS F211 L1"/);
});

test('the semester comes from the exam dates, and says when it is over', () => {
  const at = (d) => Date.parse(`${d}T12:00:00Z`);
  const of = (...dates) => ({ courses: Object.fromEntries(dates.map((d, i) => [i, { end_sem_exam: d && { date: `${d}T00:00:00.000` } }])) });
  assert.equal(semesterOf(of('2026-12-01', null, '2026-12-16'), at('2026-12-16')), 'First semester 2026-27');
  assert.match(semesterOf(of('2026-12-01', '2026-12-16'), at('2026-12-17')), /^First semester 2026-27\. .*OVER.*2026-12-16/);
  // 19:00 UTC on the 16th is already the 17th in India.
  assert.match(semesterOf(of('2026-12-16'), Date.parse('2026-12-16T19:00:00Z')), /OVER/);
  assert.equal(semesterOf(of('2027-05-04', '2027-05-18'), at('2027-01-10')), 'Second semester 2026-27');
  assert.equal(semesterOf(of('2027-07-10'), at('2027-06-10')), 'Summer term 2026-27');
  assert.equal(semesterOf(of(null), 0), null);
  assert.match(semesterOf(snap, at('2026-11-01')), /^First semester 2026-27$/);
});

// test/services/share_picks_test.dart reads these same links back.
test('a timetable gets a link the app can open, unless its classes clash', () => {
  const r = checkTimetable(snap, { sections: ['CS F212 L1', 'CS F212 P1', 'MATH F211 L1', 'MATH F211 T1'] });
  assert.equal(r.open_in_tabulr, 'https://tabulr.net/s/hyderabad-2026-1.CSF212_L1_P1.MATHF211_L1_T1.xe78ez.~Sem_1_2026-27');
  assert.equal(openLink({ campus: 'goa', courses: {} }, [{ code: 'BITS F240 (RMIT)', id: 'L2R\nM' }], 'v1.2 plan'), 'https://tabulr.net/s/goa-x.BITSF240%28RMIT%29_L2RM.owpgic.~v12_plan');
  const doc = { total_credits: 1, sections: ['L1', 'p1'].map((sectionId) => ({ sectionId, type: sectionId[0].toUpperCase(), schedule: [{ days: ['M'], hours: [1] }] })) };
  const clash = checkTimetable({ campus: 'goa', titles: {}, courses: { 'CS F111': doc } }, { sections: ['CS F111 L1', 'CS F111 p1'] });
  assert.equal(clash.class_clashes.length, 1);
  assert.equal(clash.open_in_tabulr, undefined);
});

test('electives can be narrowed to those that fit the timetable', () => {
  const at = (id, type, days, hours) => ({ sectionId: id, type: `SectionType.${type}`, instructor: 'A', room: '1', schedule: [{ days: days.map((d) => `DayOfWeek.${d}`), hours }] });
  const exam = (day) => ({ date: `2026-10-${day}`, timeSlot: 'TimeSlot.MS1' });
  const course = (sections, mid) => ({ total_credits: 3, sections, mid_sem_exam: mid && exam(mid) });
  const small = {
    campus: 'hyderabad',
    titles: { 'CS F212': 'DATABASE', 'HSS F221': 'ONE', 'HSS F222': 'TWO', 'HSS F223': 'THREE', 'HSS F224': 'FOUR', 'ME F101': 'OPEN', 'EEE F212': 'DATABASE' },
    courses: {
      'CS F212': course([at('L1', 'L', ['M', 'W'], [3])], '05'),
      // Its first lecture clashes, and L2 only works with T2.
      'HSS F221': course([at('L1', 'L', ['M'], [3]), at('L2', 'L', ['T'], [4]), at('T1', 'T', ['T'], [4]), at('T2', 'T', ['F'], [4])], '06'),
      'HSS F222': course([at('L1', 'L', ['W'], [3])], '06'), // always clashes
      'HSS F223': course([at('L1', 'L', ['F'], [9])], '05'), // same midsem
      'HSS F224': course([{ ...at('L1', 'L', [], []), schedule: [] }]), // no times yet
      'ME F101': course([at('L1', 'L', ['F'], [2])]),
      'EEE F212': course([at('L1', 'L', ['F'], [2])]), // the compulsory one under another code
    },
  };
  const r = { prereqs: {}, branches: { A7: { cdcs: { '2-1': ['CS F212'] }, dels: [], huels: ['HSS F221', 'HSS F222', 'HSS F223', 'HSS F224'] } } };
  const ask = (args) => listElectives(small, r, { branch: 'A7', sections: ['CS F212 L1'], ...args });
  const h = ask({ kind: 'HUEL' });
  assert.deepEqual(h.fits.map((f) => [f.code, f.sections]), [['HSS F221', ['L2 T 11AM', 'T2 F 11AM']]]);
  assert.match(h.fits_but_exam_clash.join(), /HSS F223.*same midsem as .*CS F212/);
  assert.equal(h.do_not_fit_count, 2);
  assert.deepEqual(ask({ kind: 'OPEN' }).fits.map((f) => f.code), ['ME F101']);
  assert.deepEqual(ask({ kind: 'OPEN', about: 'ME' }).fits.map((f) => f.code), ['ME F101']);
  err(() => ask({ kind: 'OPEN', about: 'astrology' }), /No open elective matches/);
  // Ids as Goa and Pilani print them.
  small.courses['ME F101'].sections = [at('L2R\nM', 'L', ['F'], [2]), at('R1', 'L', ['F'], [5])];
  for (const id of ['L2RM', 'l2r\nm', 'R1']) assert.equal(checkTimetable(small, { sections: [`ME F101 ${id}`] }).clash_free, true, id);
  err(() => checkTimetable(small, { sections: ['ME F101'] }), /isn't a section pick/);
  err(() => ask({ kind: 'OPEN', sections: undefined }), /Pass the student's timetable/);
  err(() => ask({ kind: 'HUEL', next_semester: true }), /no class times yet/);
});

test('a search that fits no course finds who teaches', () => {
  const r = searchCourses(snap, { query: 'Prof. Manik Gupta' });
  assert.deepEqual(r.results.map((c) => c.code), ['CS F212']);
  assert.deepEqual(r.results[0].sections, ['L1', 'P1']);
  assert.equal(r.results[0].instructors.length, 1);
  // Both names must be one person's: these two share a section.
  err(() => searchCourses(snap, { query: 'Manik Killedar' }), /Nothing matches/);
});

test('electives are filtered to what is offered', () => {
  const r = listElectives(snap, ref, { branch: 'a7', kind: 'huel' });
  assert.equal(r.branch, 'A7');
  assert.ok(r.offered_this_semester.every((c) => snap.courses[c.code]));
  err(() => listElectives(snap, ref, { branch: 'Z9', kind: 'DEL' }), /No branch "Z9"/);
  err(() => listElectives(snap, ref, { branch: 'A7', kind: 'OPEL' }), /DEL.*HUEL/);
  assert.throws(() => listElectives(snap, ref, { kind: 'DEL' }), (e) => e instanceof Ask && !!e.fields.branch);
  assert.equal(listElectives(snap, ref, { kind: 'DEL' }, { branch: 'A7' }).branch, 'A7');
});

test('a course printed with no sections is not offered, unless it is a project', () => {
  const s = { ...snap, titles: { ...snap.titles, 'HSS F901': 'Ghost Course', 'HSS F902': 'Study Project' }, courses: { ...snap.courses, 'HSS F901': { sections: [] }, 'HSS F902': { sections: [] } } };
  const r = { ...ref, branches: { A7: { cdcs: {}, huels: ['HSS F901', 'HSS F902'] } } };
  assert.deepEqual(listElectives(s, r, { branch: 'A7', kind: 'HUEL' }).offered_this_semester.map((c) => c.code), ['HSS F902']);
});

test('compulsory courses keep their choices, and shift for a dual degree', () => {
  const r = coreCourses(snap, ref, { branch: 'A7', year_semester: '2-1' });
  assert.deepEqual(r.compulsory.map((c) => c.code), ['CS F213', 'CS F214', 'CS F215', 'CS F222', 'MATH F211']);
  assert.deepEqual(r.choose_one_of.map((s) => s.map((c) => c.code)), [['ECON F211', 'MGTS F211']]);
  assert.equal(r.compulsory[0].offered_this_semester, true);
  assert.match(r.note, /pass both branches/);
  const dual = { branches: { ...ref.branches, B4: { cdcs: { '2-1': ['MATH F212'], '3-1': ['MATH F311'] } } } };
  const whole = coreCourses(snap, dual, {}, { branch: 'A7+B4' }).semesters;
  assert.deepEqual(whole['2-1'].compulsory, ['Optimization (MATH F212)']);
  assert.deepEqual(whole['3-1'].compulsory.length, 6); // B4's own, plus A7's 2-1
  assert.equal(whole['4-1'].compulsory.length, 4); // A7's 3-1
  // The pair's own chart, when it has one, also changes with the batch.
  dual.branches.B4_A7 = { cdcs: { '3-1': ['MATH F311'] }, by_batch: { 2025: { '3-1': ['MATH F312'] } } };
  assert.deepEqual(coreChart(dual, 'A7+B4', 2025)['3-1'], [['MATH F312']]);
  assert.deepEqual(coreChart(dual, 'A7+B4', 2024)['3-1'], [['MATH F311']]);
  // A campus that runs a semester its own way, as by_campus in the app.
  const here = { ...ref, branches: { ...ref.branches, A7: { ...ref.branches.A7, cdcs: { '2-1': ['CS F213'] }, by_batch: { 2026: { '2-1': [] } }, by_campus: { goa: { '2-1': ['CS F222'] } } } } };
  const at = (campus, batch) => coreChart(here, 'A7', batch, { campus, courses: {} })['2-1'];
  assert.deepEqual([at('goa', 2025), at('pilani', 2025), at('goa', 2026)], [[['CS F222']], [['CS F213']], undefined]);
  err(() => coreCourses(snap, ref, { branch: 'A7', year_semester: '5-1' }), /Semesters it has: 1-1, .*3-2/);
  assert.throws(() => coreCourses(snap, ref, {}), (e) => e instanceof Ask && !!e.fields.branch);
});

test('a compulsory course left out of a list made from memory is pointed out', () => {
  const recalled = ['CS F213', 'CS F214', 'CS F215', 'CS F222', 'MATH F211'];
  const r = forgottenCore(snap, ref, recalled).compulsory_missing;
  assert.match(r, /^These look like A7 2-1, whose compulsory courses also include Principles of Economics \(ECON F211\) or Principles of Management \(MGTS F211\)\./);
  assert.match(forgottenCore(snap, ref, recalled, 'A7').compulsory_missing, /^A7 2-1's compulsory courses also include/);
  assert.deepEqual(forgottenCore(snap, ref, [...recalled, 'MGTS F211']), {}); // either half will do
  assert.deepEqual(forgottenCore(snap, ref, ['CS F213', 'MATH F211', 'HSS F235']), {}); // just a few courses
  // Two branches one course short of different things: no guessing.
  const two = { branches: { A1: { cdcs: { '2-1': ['A', 'B', 'C', 'X'] } }, A2: { cdcs: { '2-1': ['A', 'B', 'C', 'Y'] } } } };
  assert.deepEqual(forgottenCore(snap, two, ['A', 'B', 'C']), {});
  assert.match(forgottenCore(snap, two, ['A', 'B', 'C'], 'A2').compulsory_missing, /include Y\./);
  // Listed with no sections, as Sports & Creative Arts is: nothing to add.
  assert.deepEqual(forgottenCore({ ...snap, courses: { ...snap.courses, Y: { sections: [] } } }, two, ['A', 'B', 'C'], 'A2'), {});
});

test('a whole semester is built from its compulsory courses', () => {
  const build = (args, answers = {}) => generateRequest(snap, { core: '2-1', branch: 'A7', askPreferences: false, ...args }, answers, true, ref);
  let ask;
  try { build({}); } catch (e) { ask = e; }
  assert.ok(ask instanceof Ask, ask);
  assert.deepEqual(ask.fields.choice_ECONF211MGTSF211.oneOf.map((o) => o.const), ['ECON F211', 'MGTS F211']);
  const req = build({}, { choice_ECONF211MGTSF211: 'MGTS F211' });
  assert.deepEqual(req.mandatory, ['CS F213', 'CS F214', 'CS F215', 'MATH F211', 'MGTS F211']);
  assert.deepEqual(req.notOffered, ['Discrete Structures for Computer Science (CS F222)']); // not in this small fixture
  // Naming the choice answers it.
  assert.ok(build({ mandatory: ['principles of economics'] }).mandatory.includes('ECON F211'));
  err(() => build({ core: '3-2' }), /None of the compulsory courses for 3-2 run at Hyderabad/);
});

test('a course that can\'t be placed at all is explained, not put up for dropping', async () => {
  const s = { campus: 'goa', titles: {}, courses: {
    A: { sections: [{ sectionId: 'L1', type: 'L', schedule: [] }] },
    B: { sections: [{ sectionId: 'L1', type: 'L', schedule: [{ days: ['S'], hours: [2] }] }, { sectionId: 'P1', type: 'P', schedule: [{ days: ['S'], hours: [2] }] }] },
    C: { sections: [{ sectionId: 'L1', type: 'L', schedule: [{ days: ['M'], hours: [2] }] }] },
    D: { sections: [] },
  } };
  const generate = async (r) => ({ options: r.mandatory[0] === 'C' ? [{}] : [] });
  assert.deepEqual(await unplaceable(s, { mandatory: ['A', 'B', 'C', 'D'] }, generate), [
    { code: 'A', why: 'the timetable does not give its times yet' },
    { code: 'B', why: 'its own sections are printed at the same time as each other' },
    { code: 'D', why: 'the timetable lists no sections for it' },
  ]);
});

test('a choice says which side clashes, and a compulsory clash isn\'t the student\'s fault', () => {
  const chart = { branches: { A7: { cdcs: { '2-1': ['ECON F211|MGTS F211', 'MGTS F211'], '2-2': ['ECON F211', 'MGTS F211'], '3-1': ['ECON F211|CS F212', 'MGTS F211'] } } } };
  const ask = (core) => { try { return generateRequest(snap, { core, branch: 'A7', askPreferences: false }, {}, true, chart); } catch (e) { return e; } };
  assert.deepEqual(ask('2-1').mandatory, ['MGTS F211']); // the fixed one already answers the choice
  assert.match(ask('2-2').message, /your department has to sort out/);
  assert.deepEqual(ask('3-1').fields.choice_ECONF211CSF212.oneOf.map((o) => o.title), [
    'Principles of Economics (ECON F211), but same midsem as Principles of Management (MGTS F211)', 'Database Systems (CS F212)']);
});

test('several courses in one call, each with its own answer', () => {
  const r = getSections(snap, { courses: ['DBMS', 'basket weaving', 'OOP'] }).courses;
  assert.deepEqual(r.map((c) => c.code ?? c.asked_for), ['CS F212', 'basket weaving', 'CS F213']);
  assert.match(r[1].error, /No course BASKET WEAVING/);
  assert.equal(getPrerequisites(ref, snap, { courses: ['DSA', 'DBMS'] }).courses.length, 2);
});

test('prerequisites read as all_of any_of, and unlock mode finds ready courses', () => {
  const r = getPrerequisites(ref, snap, { courses: ['CS F211'] }).courses[0];
  assert.deepEqual(r.all_of, [{ any_of: ['Discrete Structures for Computer Science (CS F222)', 'Discrete Mathematics (MATH F213)'] }]);
  const customRef = {
    prereqs: {
      'CS F301': { has_prerequisites: true, groups: [{ options: [{ course_code: 'CS F211' }] }] },
      'CS F407': { has_prerequisites: true, groups: [{ options: [{ course_code: 'CS F211' }] }, { options: [{ course_code: 'MATH F211' }] }] },
    },
  };
  const unlocked = getPrerequisites(customRef, snap, { courses: ['DSA'], mode: 'unlocks' });
  assert.equal(unlocked.ready_to_take[0].code, 'CS F301');
  assert.equal(unlocked.one_more_prereq_needed[0].code, 'CS F407');
});

test('prerequisites show the ERP version where it contradicts the published list', () => {
  const erp_groups = [{ options: [{ course_code: 'MATH F211', type: 'co/pre' }] }];
  const read = (doc) => getPrerequisites({ prereqs: { 'CS F211': doc } }, snap, { courses: ['CS F211'] }).courses[0];
  const none = read({ has_prerequisites: false, groups: [], erp_groups });
  assert.equal(none.prerequisites, 'none');
  assert.match(none.erp_all_of[0].any_of[0], /MATH F211.*or alongside/);
  assert.match(none.sources_differ, /AUGSD/);
  assert.equal(read({ has_prerequisites: true, groups: erp_groups }).sources_differ, undefined);
});

test('past papers & course resources: filtered by type/year, sorted by term, solutions paired', () => {
  const shard = { files: [
    { id: 'q1', resource_type: 'pyq', name: 'Quiz-1.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-1.pdf' },
    { id: 'q2', resource_type: 'pyq', name: 'Quiz-2.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-2.pdf' },
    { id: 's2', resource_type: 'solutions', name: 'Quiz-2-soln.pdf', exam: 'quiz', acad_year: 2019, semester: 1, storagePath: 'd/Quiz-2-soln.pdf' },
    { id: 'm1', resource_type: 'pyq', name: 'Midsem-S1.pdf', exam: 'midsem', acad_year: 2023, semester: 1, storagePath: 'd/Midsem-S1.pdf' },
    { id: 'm', resource_type: 'pyq', name: 'Midsem.pdf', exam: 'midsem', acad_year: 2023, semester: 2, storagePath: 'd/Midsem.pdf' },
    { id: 'l1', resource_type: 'lectures', name: 'Week1.pdf', year: 2024, storagePath: 'd/Week1.pdf' },
  ] };
  const pairs = (files) => JSON.parse(globalThis.tabulrSolutions(JSON.stringify(files)));
  const link = (p) => `L:${p}`;
  const r = findPastPapers(shard, pairs, { course: 'CS F211' }, link);
  assert.deepEqual(r.papers.map((p) => p.name), ['Midsem.pdf', 'Midsem-S1.pdf', 'Quiz-1.pdf', 'Quiz-2.pdf']);
  assert.equal(r.papers[3].solution.link, 'L:d/Quiz-2-soln.pdf');
  assert.equal(r.papers[2].solution, undefined);
  assert.equal(findPastPapers(shard, pairs, { course: 'CS F211', exam: 'midsem' }, link).papers.length, 2);
  const slides = findPastPapers(shard, pairs, { course: 'CS F211', type: 'lectures', year: 2024 }, link);
  assert.deepEqual(slides.files.map((f) => [f.name, f.term]), [['Week1.pdf', '2024']]);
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
  const options = describeOptions(snap, out).options;
  const shown = options[0];
  assert.match(shown.best_for, /^Best match overall/);
  assert.equal(new Set(options.map((o) => o.best_for)).size, options.length);
  assert.ok(shown.sections.every((s) => s.title.toUpperCase().startsWith(snap.titles[s.course].split(' ')[0].slice(0, 4))));
  assert.deepEqual(shown.registration.map((r) => r.code), ['CS F212', 'CS F213', 'ECON F211', 'MATH F211']);
  assert.deepEqual(shown.registration.flatMap((r) => r.sections.map((id) => `${r.code} ${id}`)).sort(), got[0]);
  assert.match(shown.open_in_tabulr, /^https:\/\/tabulr\.net\/s\/hyderabad-2026-1\..*\.~Sem_1_best_match$/);
  assert.equal(shown.short, undefined);
  assert.match(describeOptions(snap, out, { plan: '2-1' }).options[0].open_in_tabulr, /\.~2-1_best_match$/);
  // DBMS lectures are MWF at 10AM, so neither wish can be kept.
  const dbms = { options: [{ ...out.options[0], sections: [{ course: 'CS F212', section: 'L1' }] }] };
  assert.deepEqual(describeOptions(snap, dbms, { earliest: 4, freeDays: ['F'], latest: 9, protectLunch: true }).options[0].not_met, [
    'no classes on F: Database Systems (CS F212) L1 on F 10AM',
    'nothing before 11AM: Database Systems (CS F212) L1 on M 10AM, W 10AM, F 10AM',
  ]);
  assert.equal(describeOptions(snap, dbms, { earliest: 3 }).options[0].not_met, undefined);
  const clash = JSON.parse(await globalThis.tabulrGenerate(JSON.stringify(snap.courses), JSON.stringify({ mandatory: ['ECON F211', 'MGTS F211'] })));
  assert.match(clash.error, /Midsem clash/);
});

test('titles are spelled out only where the Bulletin agrees with the timetable', async () => {
  const { readable } = await import('../src/titles.js');
  assert.equal(readable('CS F222', 'DISCR STRUC FOR COMP SCI'), 'Discrete Structures for Computer Science');
  assert.equal(readable('CS F213', 'OBJECT ORIENTED PROG'), 'Object Oriented Programming');
  // The Bulletin's list has these two the wrong way round.
  assert.equal(readable('CS F415', 'DATA MINING'), 'Data Mining');
  assert.equal(readable('CS F429', 'NATURAL LANGUAGE PROCESSING'), 'Natural Language Processing');
  assert.equal(readable('XX F111', 'STUDY PROJECT (EEE)'), 'Study Project (EEE)');
  assert.equal(readable('XX F112', 'APP OF AI IN CIVIL ENGG'), 'App of AI in Civil Engg');
  assert.equal(readable('XX F113', 'MATHEMATICS III'), 'Mathematics III');
  assert.equal(readable('XX F114', 'Atomic Structures, Bonding'), 'Atomic Structures, Bonding');
  assert.equal(readable('XX F115', undefined), null);
  assert.equal(readable('CS F437', 'GENERATIVE A I'), 'Generative AI');
});

test('a pasted link reads back as its sections, and a bad one says so', () => {
  const picks = [{ code: 'CS F212', id: 'L1' }, { code: 'CS F212', id: 'P1' }, { code: 'MATH F211', id: 'L1' }];
  const url = openLink(snap, picks, '2-1 fewest gaps');
  const link = linkIn([`here: ${url}`]);
  assert.deepEqual([link.campus, link.term, link.picks.length], ['hyderabad', '2026-1', 3]);
  assert.deepEqual(checkTimetable(snap, { sections: link.picks }).courses, ['Database Systems (CS F212)', 'Mathematics III (MATH F211)']);
  assert.ok(swapSection(snap, { sections: link.picks, course: 'DBMS', type: 'practical' }).changes[0].now.startsWith('P1'));
  assert.deepEqual(linkIn(['https://tabulr.net/s/5F2C9B1A-0000-4000-8000-abcdefabcdef']), { share: '5f2c9b1a-0000-4000-8000-abcdefabcdef' });
  assert.equal(linkIn(['DBMS L1']), null);
  err(() => linkIn([url.replace('_P1', '_P2')]), /incomplete or was changed/);
  err(() => linkIn([url, 'DBMS L1']), /on its own/);
  err(() => linkIn(['https://tabulr.net/s/']), /incomplete/);
  err(() => checkTimetable(snap, { sections: [['CSF212', 'L99']] }), /Database Systems \(CS F212\) L99 from that link is not in Hyderabad/);
  checkTerm(snap, '2026-1');
  checkTerm(snap, 'x');
  err(() => checkTerm(snap, '2025-2'), /another semester/);
});

test('two timetables are compared for the hours both are free', () => {
  const at = (sectionId, day, ...hours) => ({ sectionId, type: 'L', schedule: [{ days: [day], hours }] });
  const s = { campus: 'goa', titles: {}, courses: { 'AA F111': { sections: [at('L1', 'M', 1, 2, 3)] }, 'BB F111': { sections: [at('L1', 'M', 4, 5, 6, 7, 8, 9)] } } };
  const r = checkTimetable(s, { sections: ['AA F111 L1'] }, {}, { snap: s, sections: ['AA F111 L1', 'BB F111 L1'] }).with_friend;
  assert.equal(r.both_free.M, '5PM');
  assert.match(r.both_free.T, /^8AM, 9AM, .* 5PM$/);
  assert.deepEqual(r.classes_together, ['AA F111 L1']);
  const away = checkTimetable(s, { sections: ['AA F111 L1'] }, {}, { snap: { ...s, campus: 'pilani' }, sections: ['BB F111 L1'] }).with_friend;
  assert.equal(away.friend_campus, 'Pilani');
  assert.equal(away.classes_together, undefined);
  const group = checkTimetable(s, { sections: ['AA F111 L1'] }, {}, [{ snap: s, sections: ['BB F111 L1'] }, { snap: s, sections: ['AA F111 L1'] }]).with_friends;
  assert.equal(group.all_free.M, '5PM');
  assert.deepEqual(group.friends[1].classes_together, ['AA F111 L1']);
});

test('a link from the app\'s Share button counts as this semester\'s', () => {
  const now = termOf(snap).id;
  const [y, n] = now.split('-').map(Number);
  assert.doesNotThrow(() => checkTerm(snap, `${y}-${y + 1}_sem${n}`));
  assert.throws(() => checkTerm(snap, `${y - 1}-${y}_sem${n}`), /another semester/);
});

test('a topic finds the courses that cover it, and one course says what it is about', () => {
  const t = { titles: { 'CS F320': 'FOUNDATIONS OF DATA SCIENCE', 'BITS F464': 'MACHINE LEARNING', 'CS F211': 'DATA STRUCTURES & ALGO' }, courses: { 'CS F211': { sections: [{ sectionId: 'L1' }] } } };
  const heaps = searchCourses(t, { query: 'heaps' });
  assert.ok(heaps.also_cover_it.some((c) => c.code === 'CS F211' && c.offered_this_semester));
  assert.deepEqual(heaps.results, []);
  const ml = searchCourses(t, { query: 'machine learning' });
  assert.equal(ml.results[0].code, 'BITS F464');
  assert.match(ml.results[0].about, /learning/i);
  err(() => searchCourses(t, { query: 'zzqx' }), /Nothing matches/);
});

test('a file is read in parts, and a scan says so', () => {
  const long = 'Q1. Define a heap. '.repeat(1500);
  const first = readFile(long);
  assert.equal(first.parts, 2);
  assert.equal(first.text + readFile(long, 2).text, long);
  assert.equal(readFile('Q1').parts, undefined);
  err(() => readFile(long, 3), /has 2 parts/);
  err(() => readFile(null), /scan/);
});

const registrationWeek = ['DBMS L1', 'DBMS P1', 'OOP L1', 'OOP P3', 'LICS L1', 'LICS T2'];

test('the Flutter repair engine gives three checked, exact copies and respects locks', () => {
  for (const campus of ['hyderabad', 'goa', 'pilani']) {
    // The same controlled schedule under each campus's exam clock.
    const site = { ...snap, campus };
    const swap = (params) => swapSection(site, { sections: registrationWeek, course: 'DBMS', type: 'practical', ...params }, {});
    assert.deepEqual(swap({}).changes[0].fits, []);
    const unavailable = ['P1'];
    const { options, search_limited } = swap({ unavailable });
    assert.equal(search_limited, false);
    assert.deepEqual(options.map((o) => o.moves[1].to).sort(), ['P1', 'P2', 'P5']);
    for (const option of options) {
      assert.equal(option.units, 11);
      assert.equal(option.draft, false);
      assert.equal(option.sections.length, 6);
      assert.match(option.exam_crunch[0], /2 midsems on Wed 7 Oct/);
      assert.deepEqual(option.moves.map((m) => [m.course, m.from, m.requested, m.instructor_changed]),
        [['CS F212', 'P1', true, true], ['CS F213', 'P3', false, true]]);
      assert.equal(option.moves[0].to, 'P2');
      assert.deepEqual(linkIn([option.open_in_tabulr]).picks.map(([c, id]) => [normCode(c), id]), option.registration.flatMap((r) => r.sections.map((id) => [r.code, id])));
      assert.equal(option.registration_table, undefined);
    }
    const fixed = swap({ unavailable, locked: ['OOP'] });
    assert.equal(fixed.options.length, 0);
    assert.deepEqual(fixed.unlock_to_review, ['CS F213']);
    assert.equal(swap({ unavailable, maxAdditionalChanges: 0 }).options.length, 0);
    err(() => swap({ unavailable: ['P9'] }), /unavailable/);
  }
});

test('comparison separates section differences from hours, including a tie', () => {
  const alt = ['DBMS L1', 'DBMS P2', 'OOP L1', 'OOP P1', 'LICS L1', 'LICS T2'];
  const { options, differences } = compareWeeks(snap, registrationWeek, alt, {});
  assert.equal(differences.length, 2);
  assert.ok(differences.every((c) => c.instructor_changed));
  assert.equal(options[0].gap_hours, options[1].gap_hours);
  assert.deepEqual(options[0].hours_per_day, options[1].hours_per_day);
});

test('study windows use all plans, skip weekends and exclude the exam date', () => {
  const q = { sections: registrationWeek, from: '2026-10-03', before: '2026-10-07', duration: 2 };
  const { study } = checkTimetable(snap, q, {}, { snap, sections: ['DBMS L1', 'DBMS P3'] });
  assert.deepEqual(Object.keys(study.dates), ['2026-10-05', '2026-10-06']);
  assert.deepEqual(study.dates['2026-10-06'], ['11AM–1PM', '3PM–5PM', '4PM–6PM']);
  err(() => checkTimetable(snap, { ...q, from: '2026-09-31' }), /real/);
  err(() => checkTimetable(snap, { ...q, before: '2026-11-30' }), /31 days/);
});

test('required lab exclusions, lunch and units survive the compiled generator', async () => {
  const build = async (args) => {
    const req = generateRequest(snap, { mandatory: ['DBMS'], ...args });
    const out = JSON.parse(await globalThis.tabulrGenerate(JSON.stringify(snap.courses), JSON.stringify(req)));
    return out.error || describeOptions(snap, out, req).options;
  };
  assert.match(await build({ maxCredits: 3 }), /Mandatory load/);
  assert.match(await build({ blockedLabs: ['T 7', 'Th 7', 'T 2'] }), /time exclusions/);
  err(() => generateRequest(snap, { mandatory: ['DBMS'], blockedTimes: ['X 2'] }), /slot/);
  for (const o of await build({ requireLunch: true, maxCredits: 4 })) {
    assert.deepEqual(o.registration[0].sections, ['L1', 'P3']);
    assert.equal(o.registration[0].if_full?.P3, undefined);
  }
});

test('each same-time instructor link decodes to exactly the selected section', () => {
  const copy = structuredClone(snap);
  const list = copy.courses['CS F212'].sections;
  list.push({ ...list.find((s) => s.sectionId === 'P2'), sectionId: 'P9', instructor: 'Guest faculty' });
  const change = swapSection(copy, { sections: ['DBMS L1', 'DBMS P1'], course: 'DBMS', type: 'practical' }, {});
  const links = change.changes[0].fits.find((r) => r.section_links).section_links;
  for (const id of ['P2', 'P9']) {
    assert.deepEqual(linkIn([links[id]]).picks, [['CSF212', 'L1'], ['CSF212', id]]);
  }
});

test('an unknown time cannot be presented as a complete overlap-free plan', () => {
  const copy = structuredClone(snap);
  copy.courses['CS F212'].sections.find((s) => s.sectionId === 'P1').schedule = [];
  const { draft, times_unknown, study } = checkTimetable(copy, { sections: ['DBMS L1', 'DBMS P1'], duration: 1 });
  assert.ok(draft && study.unknown_times);
  assert.deepEqual(times_unknown, ['CS F212 P1']);
});

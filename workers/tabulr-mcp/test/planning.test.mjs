import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Ask, ToolError } from '../src/names.js';
import { academicCalendar, canJudge, courseHistory, examSeating, findProfessor, historyOf, minorRequirements, savedTimetables } from '../src/planning.js';

const snap = JSON.parse(readFileSync(new URL('./fixtures/hyderabad-mini.json', import.meta.url)));
const err = (fn, re) => assert.throws(fn, (e) => e instanceof ToolError && re.test(e.message));
const ran = (term, ...codes) => ({ term, courses: Object.fromEntries(codes.map((c) => [c.replace(/ /g, '_'), { instructors: ['A', 'B'], ic: ['A'], sections: 2 }])) });
const at = (d) => Date.parse(`${d}T06:00:00Z`);
const extra = {
  history: [ran('2026-27-1', 'CS F212', 'MATH F211'), ran('2024-25-2', 'CS F211'), ran('2025-26-1', 'CS F212'), ran('2025-26-2', 'CS F211', 'MATH F211')],
  calendar: [
    { date: '2026-12-25', label: 'Christmas Day (H)', category: 'holiday' },
    { date: '2026-11-28', endDate: '2026-12-16', label: 'Comprehensive examinations', category: 'exam' },
    { date: '2026-10-30', label: 'Last date for withdrawal from courses', category: 'deadline' },
  ],
  seating: { 'CS F212': { examDate: '2026-12-03', rooms: [{ roomNo: 'F102', idFrom: '2023A1PS0001H', idTo: '2023A7PS0150H' }, { roomNo: 'F103', idFrom: '2023A7PS0151H', idTo: '2024A7PS9999H' }] } },
};

test('history judges a course against the kind of semester coming next', () => {
  const r = courseHistory(snap, extra, { courses: ['DSA', 'DBMS', 'M3'] });
  assert.equal(r.next_semester, 'Second semester 2026-27');
  assert.deepEqual(r.courses.map((c) => [c.code, c.ran_in, c.last_ran]), [
    ['CS F211', '2 of the last 2 second semesters on record', 'Second semester 2025-26'],
    ['CS F212', '0 of the last 2 second semesters on record', 'First semester 2026-27'],
    ['MATH F211', '1 of the last 2 second semesters on record', 'First semester 2026-27'],
  ]);
  assert.deepEqual(r.courses[0].in_charge, ['A']);
  const rolled = { history: [ran('2026-27-2', 'CS F211')] };
  assert.equal(historyOf(rolled)('CS F211').next_semester, 'First semester 2027-28');
  err(() => historyOf({ history: [] }), /no course history/);
});

test('minors: listed for the campus, then one in detail', () => {
  const minors = [
    { name: 'Data Science', minCourses: 5, verified: false, campuses: [], groups: [{ name: 'Core', required: 1, courses: [{ code: 'CS F320', alternatives: ['CS F212'] }, { code: 'CS F211' }] }] },
    { name: 'Finance', campuses: ['goa'], verified: true, groups: [] },
  ];
  assert.deepEqual(minorRequirements(minors, snap, extra, {}).minors.map((m) => m.name), ['Data Science']);
  const r = minorRequirements(minors, snap, extra, { minor: 'minor in data science' });
  assert.deepEqual(r.groups[0].courses.map((c) => c.offered_this_semester), [true, false]);
  assert.match(r.groups[0].courses[1].ran_in, /^2 of the last 2 second/);
  assert.match(r.note, /not been checked/);
  err(() => minorRequirements(minors, snap, extra, { minor: 'finance' }), /No minor matches.*Data Science/);
});

test('the calendar starts today, unless asked about something in particular', () => {
  assert.deepEqual(academicCalendar(extra, {}, at('2026-12-16')).events.map((e) => e.what), ['Comprehensive examinations', 'Christmas Day (H)']);
  assert.deepEqual(academicCalendar(extra, {}, at('2026-12-17')).events.length, 1);
  assert.equal(academicCalendar(extra, { about: 'withdrawal' }, at('2026-12-17')).events[0].date, '2026-10-30');
  assert.equal(academicCalendar(extra, { about: 'holidays' }, at('2026-12-17')).events.length, 1);
  const withClass = { ...extra, calendar: [...extra.calendar, { date: '2026-08-01', label: 'Classwork begins', category: 'academic' }, { date: '2026-10-10', label: 'Mid-semester exams', category: 'exam' }] };
  assert.equal(academicCalendar(withClass, { about: 'classes' }, at('2026-08-01')).events[0].what, 'Classwork begins');
  assert.equal(academicCalendar(withClass, { about: 'midsem' }, at('2026-08-01')).events[0].what, 'Mid-semester exams');
  const none = academicCalendar(extra, { from: '2027-03-01' });
  assert.match(none.note, /may not cover/);
  assert.equal(none.calendar_covers, '2026-10-30 to 2026-12-25');
  err(() => academicCalendar(extra, { from: 'tomorrow' }), /must be a date/);
});

test('exam rooms go by BITS ID, asked for only when unknown', () => {
  const off = { on: false };
  assert.throws(() => examSeating(snap, extra, { courses: ['DBMS'] }, {}, off), (e) => e instanceof Ask && !!e.fields.bits_id);
  const seat = (id) => examSeating(snap, extra, { courses: ['DBMS', 'M3'] }, { bits_id: id }, off, at('2026-12-01')).exams;
  assert.equal(seat('2023a7ps0123h')[0].room, 'F102');
  assert.equal(seat('2023A7PS0200H')[0].room, 'F103');
  assert.equal(seat('2023A7PS0200H')[1].note, 'No seating published.');
  err(() => seat('f20230001'), /isn't a BITS ID/);
  err(() => examSeating(snap, extra, {}, {}, off), /Say which courses/);
  const on = { on: true, studentId: '2023A7PS0123H', timetables: [{ name: 'old', campus: 'hyderabad', updated: '2025', picks: [['MATH F211', 'L1']] }, { name: 'new', campus: 'hyderabad', updated: '2026', picks: [['CS F212', 'L1']] }] };
  assert.deepEqual(examSeating(snap, extra, {}, {}, on, at('2026-12-10')).exams, [{ course: 'Database Systems (CS F212)', date: '2026-12-03', room: 'F102', already_over: true }]);
  const unlisted = examSeating(snap, extra, { courses: ['DBMS'], bits_id: '2026A7PS0001H' }, {}, off, at('2026-12-01')).exams[0];
  assert.equal(unlisted.room, null);
  assert.match(unlisted.note, /not in any listed room range/);
});

test('saved timetables: listed newest first, and one that no longer fits says so', () => {
  const on = { on: true, timetables: [
    { name: 'Plan A', campus: 'hyderabad', updated: '2026-08-01', picks: [['CS F212', 'L1']] },
    { name: 'Plan B', campus: 'hyderabad', updated: '2026-08-02', picks: [['CS F212', 'L99']] },
    { name: 'Goa plan', campus: 'goa', updated: '2026-08-03', picks: [['CS F212', 'L1']] },
  ] };
  const all = savedTimetables(snap, {}, on).timetables;
  assert.deepEqual(all.map((t) => t.name), ['Goa plan', 'Plan B', 'Plan A']);
  assert.deepEqual(all[1].not_in_current_timetable, ['Database Systems (CS F212) L99']);
  assert.deepEqual(savedTimetables(snap, { name: 'plan a' }, on).incomplete, ['Database Systems (CS F212) needs a practical section']);
  assert.equal(savedTimetables(snap, { name: 'plan b' }, on).clash_free, undefined);
  err(() => savedTimetables(snap, { name: 'zzz' }, on), /They have: Goa plan, Plan B, Plan A/);
  err(() => savedTimetables(snap, {}, { on: false }), /Connect AI/);
});

test('a campus with one semester on record never reads as "it won\'t run"', () => {
  const pilani = { ...snap, campus: 'pilani' };
  const one = { history: [ran('2026-27-1', 'CS F212')], seating: {} };
  assert.equal(canJudge(one), false);
  assert.equal(canJudge(extra), true);
  assert.equal(canJudge({ history: [] }), false);
  const r = courseHistory(pilani, { ...one, history: extra.history, standIn: 'hyderabad' }, { courses: ['DSA'] });
  assert.equal(r.courses[0].ran_in, '2 of the last 2 second semesters on record at Hyderabad');
  assert.match(r.judged_from, /no past semesters to judge by for Pilani, so this is how Hyderabad ran them/);
  assert.equal(courseHistory(snap, extra, { courses: ['DSA'] }).judged_from, undefined);
  err(() => examSeating(pilani, one, { courses: ['DBMS'] }, {}, { on: false }), /no exam seating for Pilani/);
});

test('saved timetables flag older terms and minors fall back to snapshot units', () => {
  const on = { on: true, timetables: [{ name: 'Old', campus: 'hyderabad', term: '2025-2026_sem1', updated: '2025-08-01', picks: [['CS F212', 'L1']] }] };
  const old = savedTimetables(snap, { name: 'Old' }, on);
  assert.equal(old.timetables[0].from_another_semester, true);
  assert.equal(old.clash_free, undefined);
  const minors = [{ name: 'Systems', verified: true, groups: [{ name: 'Core', required: 1, courses: [{ code: 'CS F212' }] }] }];
  const r = minorRequirements(minors, snap, null, { minor: 'Systems' });
  assert.equal(r.groups[0].courses[0].units, snap.courses['CS F212'].total_credits);
});

test('findProfessor matches names and checks IST live class status without leaking contact', () => {
  const list = [
    { name: 'Prof. Manik Gupta', chamber: 'H-210', email: 'manik@hyderabad.bits-pilani.ac.in', schedule: [{ courseCode: 'CS F212', sectionId: 'L1', room: 'F102', days: ['DayOfWeek.M'], hours: [3] }] },
    { name: 'Other Prof', chamber: 'H-100', schedule: [] },
  ];
  // Monday 10:15 IST -> 04:45 UTC on 2026-08-03 (Monday)
  const mon1015 = Date.parse('2026-08-03T04:45:00Z');
  const r = findProfessor(list, snap, { query: 'Manik' }, mon1015);
  assert.equal(r.results.length, 1);
  assert.equal(r.results[0].chamber, 'H-210');
  assert.equal(r.results[0].in_class_now, 'CS F212 L1 in F102');
  assert.equal(r.results[0].contact, undefined);
  assert.equal(findProfessor(list, snap, { query: 'Manik' }, Date.parse('2026-08-03T06:45:00Z')).results[0].in_class_now, false);
});

test('the calendar finds midsems and quizzes however they are written', () => {
  const own = { ...extra, calendar: [{ date: '2026-10-10', label: 'Mid sem Exam', category: 'exam' }, { date: '2026-09-10', label: 'Quiz week', category: 'exam' }] };
  for (const about of ['midsem', 'midsems', 'mid sem', 'Mid-sem']) assert.equal(academicCalendar(own, { about }, at('2026-08-01')).events[0]?.what, 'Mid sem Exam', about);
  assert.equal(academicCalendar(own, { about: 'quizzes' }, at('2026-08-01')).events[0]?.what, 'Quiz week');
});

test('a student\'s own ID outranks one asked about before, and nobody teaches after the compres', () => {
  const own = { on: true, studentId: '2023A7PS0123H', timetables: [] };
  const room = (answers, student) => examSeating(snap, extra, { courses: ['DBMS'] }, answers, student, at('2026-12-01')).exams[0].room;
  assert.equal(room({ saved_id: '2023A7PS0200H' }, own), 'F102');
  assert.equal(room({ saved_id: '2023A7PS0200H' }, {}), 'F103');
  const profs = [{ name: 'Manik Gupta', schedule: [{ courseCode: 'CS F212', days: ['T'], hours: [3] }] }];
  const tue = (d) => findProfessor(profs, snap, { query: 'Manik' }, Date.parse(`${d}T04:45:00Z`)).results[0].in_class_now;
  assert.match(tue('2026-11-10'), /CS F212/);
  assert.match(tue('2027-01-05'), /semester is over/);
});

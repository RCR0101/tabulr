import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { Ask, ToolError } from '../src/names.js';
import { academicCalendar, canJudge, courseHistory, examSeating, historyOf, minorRequirements, savedTimetables } from '../src/planning.js';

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

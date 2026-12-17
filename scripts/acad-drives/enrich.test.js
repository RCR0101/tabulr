const test = require('node:test');
const assert = require('node:assert');
const { fromHeader, fromModel } = require('./enrich');

test('the BITS header gives exam, academic year and semester', () => {
  assert.deepStrictEqual(
    fromHeader('Birla Institute of Technology & Science - Pilani, Hyderabad\n Second Semester 2022-23\n CS F211\n Comprehensive Examination'),
    { acad_year: 2022, semester: 2, exam: 'compre' });
  assert.deepStrictEqual(fromHeader('1st Semester 2010-2011\nData Structures (CS C363) - Test I'),
    { acad_year: 2010, semester: 1, exam: 'test' });
  assert.deepStrictEqual(fromHeader('CS F211 Data Structures & Algorithms, II Sem 2020-2021\nComprehensive Exam Solutions'),
    { acad_year: 2020, semester: 2, exam: 'compre' });
});

test('the first exam named is the title; "Test1" is a test', () => {
  assert.strictEqual(fromHeader('Test1 Quiz\nEach question carries 1 mark').exam, 'test');
  assert.strictEqual(fromHeader('Mid-Semester Test\nThe compre will cover the rest').exam, 'midsem');
});

test('no term printed means no year guessed', () => {
  assert.deepStrictEqual(fromHeader('DSA Compre Exam\nPART A:'), { exam: 'compre' });
  const m = (academic_year, semester) => fromModel({ kind: 'question_paper', exam: 'compre', academic_year, semester, has_solutions: false });
  assert.deepStrictEqual([m('2021-22', 'unknown').acad_year, m('2021-22', 'unknown').semester], [2021, undefined]);
  assert.deepStrictEqual([m('2021-22', '2').acad_year, m('2021-22', '2').semester], [2021, 2]);
  assert.strictEqual(m('', '1').acad_year, undefined);
});

test('a kind that is not a paper is not a paper', () => {
  const { KIND_TYPES } = require('./enrich');
  const k = (kind) => fromModel({ kind, exam: 'unknown', academic_year: '', semester: 'unknown', has_solutions: false });
  assert.strictEqual(k('question_paper').is_paper, true);
  assert.strictEqual(k('solution_key').is_paper, true);
  assert.strictEqual(k('tutorial_or_practice').is_paper, false);
  assert.strictEqual(KIND_TYPES[k('marks_or_admin').kind], 'other');
});

test('a printed date gives the term when no term line is printed', () => {
  const { termFromDate, dateIn } = require('./enrich');
  assert.deepStrictEqual(termFromDate(5, 2023), { acad_year: 2022, semester: 2 });
  assert.deepStrictEqual(termFromDate(12, 2022), { acad_year: 2022, semester: 1 });
  assert.deepStrictEqual(termFromDate(6, 2020), { acad_year: 2019, semester: 'summer' });
  assert.deepStrictEqual(dateIn('Date: 10.05.2023 Max Marks 120'), { month: 5, year: 2023 });
  assert.deepStrictEqual(dateIn('Date: 22nd Oct 2021. Time: 1.5 hrs'), { month: 10, year: 2021 });
  assert.deepStrictEqual(dateIn('COMPREHENSIVE LAB EXAMINATION, JUNE 2020'), { month: 6, year: 2020 });
  assert.deepStrictEqual(fromHeader('DSA Compre Exam\nDate: 17.12.2022\nPART A'), { acad_year: 2022, semester: 1, from_date: true, exam: 'compre' });
  assert.strictEqual(dateIn('Quiz 1 marks 10/20'), null);
  assert.strictEqual(dateIn('2/2/2021                Test1 Quiz'), null); // a browser's print date
  assert.deepStrictEqual(dateIn('Dt: 03/03/2025 Type: Closed Book'), { month: 3, year: 2025 });
});

test('another course is decided from codes, not from the model saying so', () => {
  const { otherCourse } = require('./enrich');
  const own = ['CS F211', 'IS F211', 'MAC F242', 'CS C363'];
  assert.strictEqual(otherCourse('CPS 130', own), 'CPS 130');
  assert.strictEqual(otherCourse('BITS F232 (Foundations of Data Structures and Algorithms)', own), 'BITS F232');
  assert.strictEqual(otherCourse('MAC F242 DATA STRUCTURES &', own), null);
  assert.strictEqual(otherCourse('DSA', own), null);
  assert.strictEqual(otherCourse('true', own), null);
  assert.strictEqual(otherCourse('', own), null);
});

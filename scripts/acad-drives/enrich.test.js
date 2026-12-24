const test = require('node:test');
const assert = require('node:assert');
const { fromHeader, settles, termFromDate, dateIn, isCollection, termsOf } = require('./enrich/page-rules');
const { fromModel, mergeLooks, KIND_TYPES } = require('./enrich/model');
const { otherCourse, pageCourse, courseVerdict, folderPins, folderVotes, gradeByDept } = require('./enrich/course');
const { needsRead, propose, changes } = require('./enrich/decide');
const { Topics, loadTopics, teaches, hideCourse } = require('./enrich/topics');
const { openStore } = require('./enrich/store');
const { reader, suggest } = require('./enrich/run');
const { learnPages, pickPapers } = require('./enrich');
const { CourseMatcher } = require('./match');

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
  const k = (kind) => fromModel({ kind, exam: 'unknown', academic_year: '', semester: 'unknown', has_solutions: false });
  assert.strictEqual(k('question_paper').is_paper, true);
  assert.strictEqual(k('solution_key').is_paper, true);
  assert.strictEqual(k('tutorial_or_practice').is_paper, false);
  assert.strictEqual(KIND_TYPES[k('marks_or_admin').kind], 'other');
});

test('a printed date gives the term when no term line is printed', () => {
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
  const own = ['CS F211', 'IS F211', 'MAC F242', 'CS C363'];
  assert.strictEqual(otherCourse('CPS 130', own), 'CPS 130');
  assert.strictEqual(otherCourse('BITS F232 (Foundations of Data Structures and Algorithms)', own), 'BITS F232');
  assert.strictEqual(otherCourse('MAC F242 DATA STRUCTURES &', own), null);
  assert.strictEqual(otherCourse('DSA', own), null);
  assert.strictEqual(otherCourse('true', own), null);
  assert.strictEqual(otherCourse('', own), null);
});

test('a header settles a question paper, not a handout, seating plan or key', () => {
  const top = 'First Semester 2022-23\nCS F211\nMid-Semester Test\n';
  const s = (text, name) => settles(fromHeader(text), text, name);
  assert.strictEqual(s(top + 'Answer all questions', 'Midsem.pdf'), true);
  assert.strictEqual(s(top + 'Answer all questions', 'Midsem_Solutions.pdf'), false);
  for (const w of ['Course Handout Part II', 'Seating arrangement', 'Marking Scheme', 'Text Books: T1']) assert.strictEqual(s(top + w), false, w);
});

test('papers from several terms are a collection; one paper is not', () => {
  const p = (t) => `${t}\nComprehensive Examination`;
  assert.strictEqual(isCollection(termsOf([p('First Semester 2020-21'), 'Q2', p('First Semester 2021-22')]), 'a.pdf'), true);
  assert.strictEqual(isCollection(termsOf([p('First Semester 2020-21'), p('First Semester 2020-21')]), 'a.pdf'), false);
  assert.strictEqual(isCollection([], 'PYQs 2015-2022.pdf'), true);
  assert.strictEqual(isCollection([], 'Compre 2022-2023.pdf'), false);
});

test('the course on the page is compared with where the file is filed', () => {
  const m = new CourseMatcher({
    courses: [['CS F211', 'DATA STRUCTURES & ALGO'], ['IS F211', 'DATA STRUCTURES & ALGO'], ['MATH F211', 'MATHEMATICS III'], ['EEE F243', 'SIGNALS & SYSTEMS']]
      .map(([code, name]) => ({ code, name })),
  });
  const v = (own, text, onPage) => courseVerdict(own, pageCourse(text, onPage, m), onPage, m);
  assert.strictEqual(v(['CS F211'], 'Course No: IS F211').verdict, 'agrees'); // cross-listed
  assert.deepStrictEqual(v(['CS F211'], '', 'MATH F211'), { verdict: 'differs', says: 'MATH F211', via: 'code read by model' });
  assert.deepStrictEqual(v(['unclassified'], '', 'Signals and Systems'), { verdict: 'unsorted', says: 'EEE F243', via: 'title read by model' });
  assert.strictEqual(v(['CS F211'], 'MATH F211 and EEE F243'), null); // names two: no evidence
  assert.strictEqual(v(['CS F211'], '', 'DSA'), null);
  const row = (n, verdict) => ({ drive: 'D', path: `M3/${n}.pdf`, course: { verdict, says: 'MATH F211' } });
  assert.deepStrictEqual(folderPins([row(1, 'differs'), row(2, 'differs'), row(3, 'differs')]), [{ drive: 'D', folder: 'M3', code: 'MATH F211', files: 3, of: 3 }]);
  assert.deepStrictEqual(folderPins([row(1, 'differs'), row(2, 'agrees'), row(3, 'agrees')]), []);
});

test('a later look fills blanks and never overrules the first', () => {
  const a = (o) => ({ kind: 'question_paper', exam: 'unknown', exam_from: 'none', academic_year: '', semester: 'unknown', term_from: 'none', has_solutions: false, ...o });
  const read = a({ exam: 'compre', exam_from: 'page', academic_year: '2021-22', semester: '1', term_from: 'page' });
  const m = mergeLooks([a({ kind: 'other' }), read]);
  assert.deepStrictEqual([m.kind, m.exam, m.acad_year, m.semester], ['question_paper', 'compre', 2021, 1]);
  assert.strictEqual(mergeLooks([a({ exam: 'midsem', exam_from: 'page' }), read]).exam, 'midsem');
});

test('files the model never saw are read again, the rest are left', () => {
  assert.strictEqual(needsRead(undefined), true);
  assert.strictEqual(needsRead({ v: 2, source: 'header', kind: null }), true);
  assert.strictEqual(needsRead({ v: 2, source: 'model', kind: 'notes' }), false);
  assert.strictEqual(needsRead({ v: 3, source: 'header', kind: null }), false);
});

test('a term worked out from a date is marked, so it only fills gaps', () => {
  const m = fromModel({ kind: 'question_paper', exam: 'compre', academic_year: '', semester: 'unknown', term_from: 'page', exam_date: '12 June 2020', has_solutions: false });
  assert.deepStrictEqual([m.acad_year, m.semester, m.from_date], [2019, 'summer', true]);
});

// A run with no files, network or model: pages are canned, and so are answers.
const COURSES = [['CS F211', 'DATA STRUCTURES & ALGO'], ['MATH F211', 'MATHEMATICS III'], ['EEE F243', 'SIGNALS & SYSTEMS']];
const memory = () => { const m = new Map(); return { get: (k) => m.get(k), put: (v) => m.set(v.key, v), values: () => [...m.values()] }; };
function rig(pages, answer) {
  const asked = [];
  const d = {
    matcher: new CourseMatcher({ courses: COURSES.map(([code, name]) => ({ code, name })) }),
    titleOf: (c) => Object.fromEntries(COURSES)[c], store: memory(), model: 'fake', topics: new Topics(),
    files: { open: async (f) => f.id, prepare: async (f) => f.id, close() {}, texts: (id) => pages[id], image: (id, n) => `img:${id}:${n}`, isPdf: () => true },
    ask: answer && (async (q) => { asked.push(q); return answer(q); }),
  };
  return { d, asked };
}
const ANSWER = { kind: 'question_paper', exam: 'unknown', exam_from: 'none', academic_year: '', semester: 'unknown', term_from: 'none', exam_date: '', course_on_page: '', has_solutions: false };
const PAPER = 'Second Semester 2022-23\nCS F211 Data Structures\nMid-Semester Test\n' + 'Answer all questions in order. '.repeat(8);
const file = (id, o) => ({ id, name: `${id}.pdf`, path: `F/${id}.pdf`, driveName: 'D', course_codes: ['CS F211'], resource_type: 'pyq', ...o });

test('a run: a printed header never reaches the model, a scan gets every look', async () => {
  const { d, asked } = rig({ a: [PAPER], b: ['', ''] }, () => ANSWER);
  const { read, needsFile } = reader(d);
  const a = await read(file('a'), 'a');
  assert.deepStrictEqual([a.proposed.source, a.proposed.exam, a.proposed.acad_year, a.course.verdict, asked.length], ['header', 'midsem', 2022, 'agrees', 0]);
  await read(file('b'), 'b');
  assert.deepStrictEqual(asked.map((q) => q.image), ['img:b:1', 'img:b:1', 'img:b:2']);
  assert.strictEqual(needsFile(file('b')), false);
  await read(file('b'), null);
  assert.strictEqual(asked.length, 3); // replayed from what was saved
});

test('a run: a model that fails is reported and asked again next time', async () => {
  const { d } = rig({ b: [''] }, () => { throw new Error('down'); });
  const { read, needsFile } = reader(d);
  assert.deepStrictEqual((await read(file('b'), 'b')).model, { error: 'down' });
  assert.strictEqual(needsFile(file('b')), true);
});

test('what is written: only changes, and a collection loses its term', () => {
  const f = file('a', { exam: 'midsem', acad_year: 2021, semester: 1 });
  const p = propose(f, { header: {}, m: { kind: 'solution_key', is_paper: true, exam: 'compre' }, settled: false, collection: true });
  assert.deepStrictEqual(changes(f, p, true), { resource_type: 'solutions', exam: 'compre', acad_year: null, semester: null });
  const other = propose(file('o', { resource_type: 'other' }), { header: {}, m: { kind: 'question_paper', is_paper: true }, settled: false });
  assert.strictEqual(other.type, 'other');
});

test('a folder votes for its silent unsorted files only', () => {
  const row = (id, says, o) => ({ id, drive: 'D', path: `F/${id}`, course: says && { says }, unsorted: true, ...o });
  const three = [row(1, 'MATH F211'), row(2, 'MATH F211'), row(3, 'MATH F211')];
  assert.deepStrictEqual([...folderVotes([...three, row(4, null), row(5, null, { unsorted: false })])], [[4, { code: 'MATH F211', files: 3, of: 3 }]]);
  assert.strictEqual(folderVotes([...three, row(6, 'CS F211'), row(4, null)]).size, 0);
  assert.strictEqual(folderVotes([...three, row(4, null)].map((r) => ({ ...r, path: String(r.id) }))).size, 0);
});

test('a renumbered course or a shared project form is not a wrong course', () => {
  const m = new CourseMatcher({
    courses: [['CS F212', 'DATABASE SYSTEMS'], ['CS C352', 'DATA BASE SYSTEMS'], ['ME F315', 'ADV MANUFACTURING PROCESSES'], ['PHY F342', 'ATOMIC & MOLECULAR PHYSICS'], ['BIO F266', 'STUDY PROJECT'], ['ME F376', 'DESIGN PROJECT']]
      .map(([code, name]) => ({ code, name })),
  });
  const v = (own, text) => courseVerdict([own], pageCourse(text, '', m), '', m)?.verdict;
  assert.deepStrictEqual([v('CS F212', 'CS C352'), v('ME F376', 'BIO F266'), v('PHY F342', 'ME F315'), v('PHY F342', 'BIO F266')], ['renumbered', undefined, 'differs', 'differs']);
});

test('only codes printed on the page grade the filing', () => {
  const c = (verdict, via = 'code on page') => ({ course: { verdict, via, says: 'CS F211' } });
  assert.deepStrictEqual(gradeByDept([c('agrees'), c('differs'), c('unsorted'), c('differs', 'code read by model'), c('renumbered'), {}]), [{ dept: 'CS', right: 1, wrong: 1, unsorted: 1 }]);
});

const HANDOUTS = [['CS F211', 'stacks queues trees heaps hashing sorting graphs'], ['MATH F211', 'laplace transform fourier series boundary eigenfunctions'], ['EEE F243', 'fourier convolution sampling impulse filters']];

test('unsorted files get the closest courses, or the course the model picks', async () => {
  const text = 'Find the laplace transform and the fourier series of the boundary value problem. '.repeat(3);
  const u = file('u', { course_codes: ['unclassified'] });
  let choice = 'MATH F211';
  const { d, asked } = rig({ u: [text] }, (q) => (q.schema.properties.course ? { course: choice } : ANSWER));
  for (const [c, t] of HANDOUTS) d.topics.add(c, t);
  const row = await reader({ ...d, ask: null }).read(u, 'u');
  await suggest([row], [u], { ...d, ask: null });
  assert.deepStrictEqual(row.suggest, { codes: ['MATH F211', 'EEE F243'], via: 'closest topics' });
  await suggest([row], [u], d);
  assert.deepStrictEqual(row.suggest.codes, ['MATH F211']);
  assert.deepStrictEqual(asked[0].schema.properties.course.enum, ['MATH F211', 'EEE F243', 'none']);
  await suggest([row], [u], d);
  assert.strictEqual(asked.length, 1); // saved
  choice = 'none';
  await suggest([row], [u], { ...d, model: 'other' });
  assert.strictEqual(row.suggest, null);
});

test('a scan is read for its topics before the model picks', async () => {
  const u = file('u', { course_codes: ['unclassified'] });
  const { d, asked } = rig({ u: [''] }, (q) => (q.schema.properties.terms ? { terms: ['Convolution', 'Sampling'] } : { course: 'EEE F243' }));
  for (const [c, t] of HANDOUTS) d.topics.add(c, t);
  const row = await reader({ ...d, ask: null }).read(u, 'u');
  await suggest([row], [u], d);
  assert.deepStrictEqual([row.suggest.codes, asked.length, asked[1].image], [['EEE F243'], 2, 'img:u:1']);
});

test('handouts teach the course they print, else the one they are filed under', async () => {
  const long = (t) => `${t} ${'evaluation scheme and chamber consultation hour '.repeat(5)}`;
  const { d } = rig({ a: [long('MATH F211 laplace')], b: [long('sorting')], c: [long('nothing')], e: [''] });
  await learnPages([file('a'), file('b'), file('c', { course_codes: ['unclassified'] }), file('e')], d);
  assert.deepStrictEqual(d.store.values().map((h) => h.code), ['MATH F211', 'CS F211', null, null]);
  assert.strictEqual(loadTopics(d.store.values(), [], d.matcher).size, 2);
});

test('papers teach only from folders that print one code, and only if the page agrees', async () => {
  const { teaches } = require('./enrich/topics');
  const long = (t) => `${t} ${'answer all questions and show the working clearly '.repeat(5)}`;
  const ids = Array.from({ length: 40 }, (_, i) => `p${i}`).filter(teaches);
  const doc = (id, path) => file(id, { path, name: path.split('/').pop(), driveName: 'D', size: 9000, course_codes: undefined });
  const { d } = rig({ [ids[0]]: [long('heaps')], [ids[1]]: [long('MATH F211 laplace')] });
  const docs = pickPapers([doc(ids[0], 'CS F211/a.pdf'), doc(ids[1], 'CS F211/b.pdf'), doc(ids[2], 'misc/c.pdf')], d.matcher);
  assert.deepStrictEqual(docs.map((f) => f.id).sort(), [ids[0], ids[1]].sort());
  await learnPages(docs, { ...d, agree: true });
  assert.deepStrictEqual([ids[0], ids[1]].map((id) => d.store.get(id).code), ['CS F211', null]);
  const cms = pickPapers([doc(ids[3], 'CS F211/d.pdf'), doc(ids[4], 'SWD CMS Rips - 2022-23/CS F211/e.pdf')], d.matcher, 1);
  assert.deepStrictEqual(cms.map((f) => f.id), [ids[4]]); // BITS filed it
});

test('hiding a course leaves nothing that names it', () => {
  const { d } = rig({});
  assert.strictEqual(hideCourse('CS F211 Data Structures midsem on heaps', 'DATA STRUCTURES & ALGO', d.matcher), 'midsem on heaps');
});

test('a store survives a half-written last line', () => {
  const fs = require('fs');
  const f = require('path').join(fs.mkdtempSync(require('path').join(require('os').tmpdir(), 'enrich-')), 'a.jsonl');
  openStore(f).put({ key: 'x', n: 1 });
  fs.appendFileSync(f, '{"key":"y"');
  openStore(f).put({ key: 'z' });
  assert.deepStrictEqual(openStore(f).values(), [{ key: 'x', n: 1 }, { key: 'z' }]);
  assert.strictEqual(openStore(f, { fresh: true }).get('x'), undefined);
});

test('pages that print their code teach too, but never the half used to test', () => {
  const { d } = rig({});
  const keys = Array.from({ length: 20 }, (_, i) => `k${i}`);
  const page = (key) => ({ key, text: PAPER });
  const size = (ks) => loadTopics([], ks.map(page), d.matcher).size;
  assert.strictEqual(size(keys.filter(teaches)), 1);
  assert.strictEqual(size(keys.filter((k) => !teaches(k))), 0);
});

test('an old .ppt gives its slide text, not its template', () => {
  const { pptText } = require('./enrich/files');
  const rec = (type, body) => { const h = Buffer.alloc(8); h.writeUInt16LE(type, 2); h.writeUInt32LE(body.length, 4); return Buffer.concat([h, body]); };
  const f = Buffer.concat([Buffer.from([0xd0, 0xcf, 1, 9]), rec(0x0fa8, Buffer.from('Click to edit Master title style')),
    rec(0x0fa8, Buffer.from('Signals\rand Systems')), rec(0x0fa0, Buffer.from('Fourier', 'utf16le'))]);
  assert.strictEqual(pptText(f), 'Signals\nand Systems\nFourier');
});

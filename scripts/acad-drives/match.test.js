// node --test match.test.js   (no network)
const test = require('node:test');
const assert = require('node:assert');
const { CourseMatcher } = require('./match.js');

const courses = [
  ['CS F211', 'DATA STRUCTURES & ALGO'], ['CS C311', 'DATA STRUCTURES'],
  ['CS F214', 'LOGIC IN COMPUTER SC'], ['CS F222', 'DISCR STRUC FOR COMP SCI'],
  ['BIO F213', 'CELL BIOLOGY'], ['MATH F242', 'OPERATIONS RESEARCH'], ['BITS F314', 'GAME THEORY'],
  ['EEE F111', 'ELECTRICAL SCIENCES'], ['EEE U111', 'ELECTRICAL SCIENCES'],
  ['CS F303', 'COMPUTER NETWORKS'], ['IS F303', 'COMPUTER NETWORKS'],
  ['ME F212', 'FLUID MECHANICS'], ['ECON F312', 'MONEY BANK & FIN MARKETS'],
].map(([code, name]) => ({ code, name }));

const make = (extra = {}) => new CourseMatcher({
  courses,
  aliases: { 'game theory': ['BITS F314'] },
  nicknames: {
    fm: [{ course: 'ME F212', context: ['mech', 'fluid'] }, { course: 'ECON F312', context: ['finance', 'econ'] }],
  },
  ...extra,
});
const codeOf = (m, drive, p, opts) => m.match(drive, p, opts).codes[0];

test('finds a code however it is spaced or encoded', () => {
  const m = make();
  assert.strictEqual(codeOf(m, 'D', 'Cell Bio/Slides/Lecture_10_BIOF 213.pdf'), 'BIO F213');
  assert.strictEqual(codeOf(m, 'OPAC', 'Papers 2010/CS+F211+-+TEST-1.pdf'), 'CS F211');
  assert.strictEqual(codeOf(m, 'D', 'csf214 tuts/t1.pdf'), 'CS F214');
});

test('a code beats a name, and the shallowest one-course folder wins', () => {
  const m = make();
  assert.strictEqual(codeOf(m, 'D', 'MATH F242/Game Theory/notes.pdf'), 'MATH F242');
  // The first folder names two courses, so the deeper one-course folder decides.
  assert.strictEqual(codeOf(m, 'D', 'CS F211 + CS F214/CS F214 Logic/a.pdf'), 'CS F214');
  // A topic folder inside a course folder stays with the course.
  assert.strictEqual(codeOf(m, 'D', 'Year 2/Data Structures and Algorithms/Game Theory/x.pdf'), 'CS F211');
});

test('reads truncated master titles and the longest name, not one inside it', () => {
  const m = make();
  assert.strictEqual(codeOf(m, 'D', 'Year 2/Discrete Structures in Computer Science/t.pdf'), 'CS F222');
  // "DATA STRUCTURES" (CS C311) sits inside the longer CS F211 title.
  assert.strictEqual(codeOf(m, 'D', 'Data Structures and Algorithms/l1.pdf'), 'CS F211');
});

test('a title shared with a retired or off-campus code goes to the current one', () => {
  assert.strictEqual(codeOf(make(), 'D', 'Electrical Sciences/tut.pdf'), 'EEE F111');
});

test('same number and title in two departments is one course', () => {
  const m = make();
  const r = m.match('D', 'Computer Networks/x.pdf');
  assert.ok(m.same('CS F303', 'IS F303'));
  assert.deepStrictEqual(m.expand(r.codes).sort(), ['CS F303', 'IS F303']);
});

test('learns a name from folders that carry a code', () => {
  const m = make();
  assert.strictEqual(codeOf(m, 'D', 'Year 2/Tiwari/a.pdf'), undefined);
  m.learn([
    { driveName: 'A', path: 'CS F214 Tiwari/x.pdf' },
    { driveName: 'B', path: '2-1/Tiwari (CS F214)/y.pdf' },
  ]);
  const r = m.match('C', 'Year 2/Tiwari/a.pdf');
  assert.deepStrictEqual([r.codes[0], r.tier], ['CS F214', 'phrase']);
  assert.match(r.via, /learned/);
});

test('drops a phrase that names another course where the code is known', () => {
  const m = make();
  assert.strictEqual(codeOf(m, 'Z', 'Game Theory/x.pdf'), 'BITS F314');
  m.learn(['A', 'B', 'C'].map(d => ({ driveName: d, path: `MATH F242/Game Theory/${d}.pdf` })));
  assert.strictEqual(codeOf(m, 'Z', 'Game Theory/x.pdf'), undefined);
  const dropped = m.dropped.find(x => x.key === 'GAME THEORY');
  assert.deepStrictEqual([dropped.bad, dropped.instead], [3, ['MATH F242']]);
});

test('a nickname two courses share is read from the folder before the drive name', () => {
  assert.strictEqual(codeOf(make(), 'Mech Drive', 'Finance Minor/FM/session 4.pdf'), 'ECON F312');
  assert.strictEqual(codeOf(make(), 'Mech Drive', 'FM/tut 1.pdf'), 'ME F212');
});

test('a pin beats everything; the drive speaks only when the path is silent', () => {
  const m = make();
  const pinned = m.match('D', 'Misc/CS F211/x.pdf', { pins: { Misc: 'CS F214' } });
  assert.deepStrictEqual([pinned.codes[0], pinned.tier], ['CS F214', 'pin']);
  assert.strictEqual(codeOf(m, 'D', 'CS F211/x.pdf', { driveCode: 'BIO F213' }), 'CS F211');
  assert.strictEqual(codeOf(m, 'D', 'misc/x.pdf', { driveCode: 'BIO F213' }), 'BIO F213');
  assert.deepStrictEqual(m.match('Cell Biology resources', 'misc/x.pdf').tier, 'drive');
  assert.deepStrictEqual(m.match('2nd Year Bio Acad Drive', 'misc/x.pdf').codes, []);
});

test('a contradicted alias or nickname stays in use and is reported', () => {
  const m = make({ nicknames: { gt: 'BITS F314' } });
  m.learn(['A', 'B', 'C'].map(d => ({ driveName: d, path: `MATH F242/GT/${d}.pdf` })));
  assert.strictEqual(codeOf(m, 'Z', 'GT/x.pdf'), 'BITS F314');
  assert.deepStrictEqual(m.dropped.find(x => x.key === 'GT')?.kept, true);
});

test('students drop "Introduction to"; department codes can still be names', () => {
  const m = new CourseMatcher({
    courses: [{ code: 'MATH F311', name: 'INTRODUCTION TO TOPOLOGY' }, { code: 'CS F351', name: 'THEORY OF COMPUTATION' },
      { code: 'TOC C111', name: 'OLD COURSE' }, { code: 'EG F101', name: 'SOME COURSE' }, { code: 'BITS F110', name: 'ENGINEERING GRAPHICS' }],
    nicknames: { toc: 'CS F351', eg: 'BITS F110' },
  });
  assert.strictEqual(m.match('D', 'Topology/a.pdf').codes[0], 'MATH F311');
  assert.strictEqual(m.match('D', 'ToC/slides.pdf').codes[0], 'CS F351');
  // EG is a current department, but a person said it means Engineering Graphics.
  assert.strictEqual(m.match('D', 'EG/sheet 1.pdf').codes[0], 'BITS F110');
});

test('a numbered course is known by its initials and numeral', () => {
  const m = new CourseMatcher({
    courses: [{ code: 'CHEM F312', name: 'PHYSICAL CHEMISTRY IV' }, { code: 'CHEM F212', name: 'ORGANIC CHEMISTRY I' }],
  });
  assert.strictEqual(m.match('D', '3-1/PC-IV/paper.pdf').codes[0], 'CHEM F312');
  assert.strictEqual(m.match('D', '2-1/OC1/slides.pdf').codes[0], 'CHEM F212');
});

test('a department and year ("CS 2-2") is not a numbered course', () => {
  const m = new CourseMatcher({ courses: [{ code: 'CS F211', name: 'DATA STRUCTURES & ALGO' }, { code: 'CS F212', name: 'COMP SYSTEMS II' }] });
  assert.deepStrictEqual(m.match('D', 'CS_2-2/notes/a.pdf').codes, []);
});

test('an abbreviation never lands on a retired course', () => {
  const m = new CourseMatcher({ courses: [{ code: 'CHEM C131', name: 'PHYSICAL CHEMISTRY' }, { code: 'ECE F343', name: 'COMMUNICATION NETWORKS' }] });
  assert.deepStrictEqual(m.match('D', 'Phy & Chem LAB/a.pdf').codes, []);
  assert.strictEqual(m.match('D', 'Comm Net/a.pdf').codes[0], 'ECE F343');
  assert.strictEqual(m.match('D', 'Physical Chemistry/a.pdf').codes[0], 'CHEM C131');
});

test('a Bulletin title adds a name, never a second course to a known one', () => {
  const m = new CourseMatcher({
    courses: [{ code: 'BIO F311', name: 'RECOMBINANT DNA TECH' }, { code: 'CS F211', name: 'DATA STRUCTURES & ALGO' }, { code: 'CS F212', name: 'DATABASE SYSTEMS' }],
    bulletin: [['Recombinant DNA Technology and Genetic Engineering', 'BIO F311'], ['Data Structures and Algo', 'CS F212']],
  });
  assert.strictEqual(m.match('D', 'Recombinant DNA Technology and Genetic Engineering/a.pdf').codes[0], 'BIO F311');
  assert.strictEqual(m.match('D', 'Data Structures & Algo/a.pdf').codes[0], 'CS F211');
});

test('a Bulletin row that disagrees with the master title is ignored', () => {
  const m = new CourseMatcher({
    courses: [{ code: 'ECON F313', name: 'ISSUES IN ECONOMIC DEV' }, { code: 'ECON F344', name: 'MODELS IN OPERATIONS MGT' }],
    bulletin: [['Issues in Economic Development', 'ECON F344'], ['Models in Operations Management', 'ECON F313']],
  });
  assert.strictEqual(m.match('D', 'Issues in Economic Development/a.pdf').codes[0], 'ECON F313');
});

test('a short form is placed by the semester folder above it, only when one CDC fits', () => {
  const courses = [
    ['EEE F341', 'POWER ELECTRONICS'], ['EEE F342', 'ANALOG ELECTRONICS'], ['ME F319', 'VIBRATIONS AND CONTROL'],
    ['CHE F311', 'PROCESS ENGINEERING'], ['BIO F212', 'MICROBIOLOGY'], ['MATH F212', 'OPTIMIZATION'], ['PHY F211', 'CLASSICAL MECHANICS'],
  ].map(([code, name]) => ({ code, name }));
  const branches = [
    { cdcs: { '3-2': ['EEE F341', 'EEE F342', 'ME F319'], '2-1': ['BIO F212', 'MATH F212', 'PHY F211'] }, dels: [], huels: [] },
    { cdcs: { '3-1': ['EEE F341', 'CHE F311'] }, dels: ['ME F319'], huels: [] },
  ];
  const m = new CourseMatcher({ courses, branches });
  assert.strictEqual(codeOf(m, 'ENI', 'CDCs/3-2/PE/Lecture/a.pdf'), 'EEE F341');
  assert.strictEqual(codeOf(m, 'Mech', '3 - 2/Vibrn n Ctrl/t1.pdf'), 'ME F319');
  assert.strictEqual(codeOf(m, 'Bio', 'Year wise data/2-1/Micro bio/Slides/x.pdf'), 'BIO F212');
  assert.strictEqual(codeOf(m, 'Mech', 'DELs/VnC/x.pdf'), 'ME F319');
  // PE is POWER ELECTRONICS and PROCESS ENGINEERING in 3-1: ambiguous, so nothing.
  assert.deepStrictEqual(m.match('Chem', '3-1/PE/a.pdf').codes, []);
  // No semester folder, no context; a session ("24-25") is not a semester.
  assert.deepStrictEqual(m.match('ENI', 'PE/a.pdf').codes, []);
  assert.deepStrictEqual(m.match('ENI', 'Notes 24-25/PE/a.pdf').codes, []);
  // A file name is never read this way, nor a source label, nor two letters scattered in one word.
  assert.deepStrictEqual(m.match('ENI', '3-2/PE.pdf').codes, []);
  assert.deepStrictEqual(m.match('Bio', '2-1/CMS/a.pdf').codes, []);
  assert.deepStrictEqual(m.match('CS', '2-1/OA/a.pdf').codes, []);
});

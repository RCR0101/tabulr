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

test('a short form in a file name is a guess, not a filing', () => {
  const m = make();
  const r = m.match('D', 'misc/FM fluid tut.pdf');
  assert.deepStrictEqual([r.codes, r.guess.codes], [[], ['ME F212']]);
  assert.strictEqual(m.match('D', 'FM fluid/tut.pdf').guess, undefined);
});

test('everyday words and book editions are not courses', () => {
  const m = new CourseMatcher({
    courses: [['EEE F214', 'ELECTRONIC DEVICES'], ['CE G553', 'THEORY OF PLATES'], ['CS F342', 'COMP ARCH TECH']].map(([code, name]) => ({ code, name })),
    nicknames: { ed: 'EEE F214' },
  });
  for (const p of ['Top 12/a.pdf', 'Hull 9th Ed/a.pdf', 'Commodities, 2nd Ed - A B.mobi']) {
    const r = m.match('D', p);
    assert.deepStrictEqual([r.codes, r.guess ?? null], [[], null], p);
  }
  assert.strictEqual(codeOf(m, 'D', 'ED/a.pdf'), 'EEE F214');
  assert.strictEqual(codeOf(m, 'D', 'CAT/a.pdf'), 'CS F342');
});

test('names mean the 2026 batch\'s codes only where the path or drive says so', () => {
  const list = [['MATH F112', 'MATHEMATICS-II'], ['MATH U102', 'LINEAR ALGEBRA'], ['MATH F211', 'MATHEMATICS-III']].map(([code, name]) => ({ code, name }));
  const m = new CourseMatcher({ courses: list, nicknames: { m2: 'MATH F112' } });
  assert.strictEqual(codeOf(m, '1-2 (2026-27)', 'M2/a.pdf'), 'MATH U102');
  assert.strictEqual(codeOf(m, 'First year 26 batch', 'M2/2023-24/a.pdf'), 'MATH U102'); // old papers, their course
  assert.strictEqual(codeOf(m, 'First year', 'M2/a.pdf'), 'MATH F112');
  assert.strictEqual(codeOf(m, 'Acad Drive (2026)', 'M2/a.pdf'), 'MATH F112'); // could be 2025-26
  assert.strictEqual(codeOf(m, 'Mech (24 batch)', 'M2/a.pdf'), 'MATH F112');
  assert.strictEqual(codeOf(m, 'D', '2026-27/MATH F112/a.pdf'), 'MATH F112'); // printed codes stand
  m.learn(['a', 'b', 'c'].map(x => ({ driveName: 'Hub', path: `${x}/MATH U102/x.pdf` })));
  assert.strictEqual(codeOf(m, 'Hub', 'M2/a.pdf'), 'MATH U102');
});

test('a contradicted nickname stays in use and is reported; an alias is dropped', () => {
  const m = make({ nicknames: { gt: 'BITS F314' } });
  m.learn(['A', 'B', 'C'].map(d => ({ driveName: d, path: `MATH F242/GT/${d}.pdf` })));
  assert.strictEqual(codeOf(m, 'Z', 'GT/x.pdf'), 'BITS F314');
  assert.deepStrictEqual(m.dropped.find(x => x.key === 'GT')?.kept, true);
  const a = make({ aliases: { gt: ['BITS F314'] } });
  a.learn(['A', 'B', 'C'].map(d => ({ driveName: d, path: `MATH F242/GT/${d}.pdf` })));
  assert.strictEqual(codeOf(a, 'Z', 'GT/x.pdf'), undefined);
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

test('codes run together by CMS exports are split', () => {
  const m = new CourseMatcher({ courses: ['ECE F243', 'EEE F243', 'INSTR F243', 'CS F376', 'CS F377', 'ME F376'].map((code) => ({ code, name: 'X' })) });
  assert.deepStrictEqual(m.codesIn('ECEEEEINSTR F243 SIGNALS'), ['ECE F243', 'EEE F243', 'INSTR F243']);
  assert.deepStrictEqual(m.codesIn('CS F376377 DESIGN'), ['CS F376', 'CS F377']);
  assert.deepStrictEqual(m.codesIn('CS F37677'), ['CS F376', 'CS F377']);
  assert.deepStrictEqual(m.codesIn('ME LAB F376'), ['ME F376']);
  assert.deepStrictEqual(m.codesIn('CS & ME LAB F376'), []); // two labs
  assert.deepStrictEqual(m.codesIn('XYZEEE F243'), []); // not all departments
  assert.deepStrictEqual(m.codesIn('CS F376123'), []); // not a pair
  assert.strictEqual(m.stripCodes('ECEEEEINSTR F243 SIGNALS').trim(), 'SIGNALS');
});

const BRANCHED = () => new CourseMatcher({
  courses: [['CS F303', 'COMPUTER NETWORKS'], ['ECE F343', 'COMMUNICATION NETWORKS'], ['ME F315', 'ADVANCED MANUFACTURING PROCESSES'], ['ME F212', 'FLUID MECHANICS'], ['BIO F241', 'ECOLOGY & ENVIRON SCI'],
    ['MATH F244', 'MEASURE & INTEGRATION'], ['ECON F211', 'PRINCIPLES OF ECONOMICS'], ['MATH F211', 'MATHEMATICS III'], ['BITS F232', 'FOUNDATIONS OF DATA STRUCTURES']].map(([code, name]) => ({ code, name })),
  nicknames: { cn: 'CS F303', poe: 'ECON F211', networks: 'CS F303' },
  branches: [{ branch_code: 'AA', cdcs: { '3-2': ['ECE F343'] } }, { branch_code: 'A7', cdcs: { '3-1': ['CS F303'] } }, { branch_code: 'A4', cdcs: { '2-1': ['ME F212'], '3-1': ['ME F315'] } },
    { branch_code: 'B1', cdcs: { '2-2': ['BIO F241'] } }, { branch_code: 'B4', cdcs: { '2-2': ['MATH F244'] } }],
});
const filed = (drive, path, opts) => BRANCHED().match(drive, path, opts).codes[0] || null;

test("a short form means what the drive's branch means by it", () => {
  assert.strictEqual(filed('ECE 3-2', 'CN 25-26/notes.pdf'), 'ECE F343');
  assert.strictEqual(filed('CS 3rd Year', 'CN/notes.pdf'), 'CS F303');
  assert.strictEqual(filed('Mech Drive', '3-1/AMP/notes.pdf'), 'ME F315');
  assert.strictEqual(filed('2nd Year Bio Drive', '2-2/ecology/a.pdf'), 'BIO F241');
  assert.strictEqual(filed('ECE 3-2', 'Computer Networks/a.pdf'), 'CS F303'); // a full name wins
  assert.notStrictEqual(BRANCHED().match('Mech Drive', 'Finance Minor/FM/a.pdf').via, 'branch'); // not its branch there
});

test("a bare number takes the drive's department, only at the start of a folder", () => {
  assert.strictEqual(filed('MSc Math Drive', '2nd year/F244 MnI/a.pdf'), 'MATH F244');
  assert.strictEqual(filed('Maths Drive', '2-1/POE F211/a.pdf'), 'ECON F211');
  assert.strictEqual(filed('Maths Drive', 'misc/F211_marks.pdf'), null);
});

test('a one-course drive beats a guess from a file name', () => {
  assert.strictEqual(filed('Phoenix - FDSA', 'slides/networks-L1.pdf', { driveCode: 'BITS F232' }), 'BITS F232');
  assert.strictEqual(filed('Phoenix - FDSA', 'CS F303/L1.pdf', { driveCode: 'BITS F232' }), 'CS F303');
  // A full name in a file name still files it.
  assert.strictEqual(filed('Random', 'slides/computer networks L1.pdf'), 'CS F303');
});

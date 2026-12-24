// node --test review.test.js   (no network)
const test = require('node:test');
const assert = require('node:assert');
const { review } = require('./review');
const { CourseMatcher } = require('./match');

const m = new CourseMatcher({
  courses: [['CS F211', 'DATA STRUCTURES & ALGO'], ['CS F303', 'COMPUTER NETWORKS']].map(([code, name]) => ({ code, name })),
  nicknames: { cn: 'CS F303' },
});
const file = (id, path, size, codes, extra) => ({ id, name: path.split('/').pop(), path, size, driveName: 'D', course_codes: codes, ...extra });
const run = (files) => review(files, m, (f) => { const r = m.match(f.driveName, f.path); return { ...r, codes: r.codes.length ? r.codes : ['unclassified'] }; }).map((r) => [r.id, r.why, r.says]);

test('a copy in a coded folder, or a short form in the file name, asks for a look', () => {
  assert.deepStrictEqual(run([
    file('1', 'CS F303/tut1.pdf', 5000, ['CS F303']),
    file('2', 'Data Structures/tut1.pdf', 5000, ['CS F211']),
    file('3', 'misc/tut1.pdf', 5000, ['unclassified']),
    file('4', 'misc/tut1.pdf', 9000, ['unclassified']), // same name, other file
    file('5', 'misc/tut1.pdf', 5000, ['unclassified'], { duplicateOf: '3' }),
    file('6', 'misc/CN L4.pdf', 7000, ['unclassified']),
    file('7', 'misc/CN L5.pdf', 7100, ['CS F303']), // filed there on a guess alone
  ]), [['2', 'copy', 'CS F303'], ['3', 'copy', 'CS F303'], ['6', 'guess', 'CS F303'], ['7', 'guess', 'CS F303']]);
});

test('copies that disagree say nothing', () => {
  assert.deepStrictEqual(run([
    file('1', 'CS F303/form.pdf', 5000, ['CS F303']), file('2', 'CS F211/form.pdf', 5000, ['CS F211']),
    file('3', 'misc/form.pdf', 5000, ['unclassified']),
  ]), []);
});

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { CourseModel, blend, vote, sure, settle, courseFolders } = require('./enrich/learn');
const { readingGuide, bestPassage } = require('./enrich/passage');

const docs = [];
for (let i = 0; i < 40; i++) {
  docs.push({ code: 'EEE F243', text: `fourier laplace signal transform exam marks question w${i}` });
  docs.push({ code: 'BIO F110', text: `enzyme protein membrane cell exam marks question w${i}` });
}
const model = CourseModel.train(docs, { epochs: 4 });
const best = (text) => model.courses[[...model.read(text)].reduce((b, p, k, all) => (p > all[b] ? k : b), 0)];

test('learns which words belong to a course, and says so as probabilities', () => {
  assert.equal(best('find the laplace transform of the signal'), 'EEE F243');
  assert.equal(best('the cell membrane'), 'BIO F110');
  assert.ok(Math.abs(model.read('laplace').reduce((a, b) => a + b, 0) - 1) < 1e-4);
});

test('words every course uses decide nothing', () => {
  assert.ok(Math.max(...model.read('exam marks question')) < 0.7);
});

test('a saved model reads the same', () => {
  const file = path.join(os.tmpdir(), `learn-${process.pid}.bin`);
  try {
    model.save(file);
    assert.deepEqual([...CourseModel.load(file).read('laplace cell')], [...model.read('laplace cell')]);
  } finally { fs.rmSync(file, { force: true }); }
});

test('a folder is sure only when enough of its files agree', () => {
  const read = (t) => model.read(t);
  const signals = vote(model, Array(6).fill('laplace fourier signal transform').map(read));
  assert.equal(signals.code, 'EEE F243');
  assert.ok(sure(signals));
  assert.ok(!sure(vote(model, Array(2).fill('laplace fourier signal transform').map(read))));
  assert.ok(!sure(vote(model, ['laplace', 'cell', 'fourier', 'enzyme', 'signal', 'protein'].map(read))));
});

test('printed codes settle a folder only when they speak for it', () => {
  const guess = (code) => ({ code, files: 8, p: 0.5, agree: 0.3 });
  const says = (n, of) => Array.from({ length: of }, (_, i) => (i < n ? 'BITS F110' : null));
  assert.ok(settle(says(4, 8), guess('CE F312')).sure);
  assert.ok(!settle(says(3, 280), guess('CE F312')).sure); // three pages of a big folder
  assert.ok(!settle(says(1, 1), guess('CE F312')).sure); // one page the words disagree with
  assert.ok(settle(says(1, 1), guess('BITS F110')).sure);
  assert.ok(!settle(says(8, 8), guess('CE F312'), true).sure); // old header on slides in a folder that names its course
  assert.ok(settle(says(8, 8), guess('BITS F110'), true).sure);
});

test('files are grouped by the highest folder with nothing else in it', () => {
  const f = (p, sorted = false) => ({ drive: 'D', path: p, sorted });
  const files = [f('DELs/Dig twins/a.pdf'), f('DELs/Dig twins/Lec/b.pdf'), f('DELs/ML/c.pdf', true), f('loose.pdf')];
  const groups = courseFolders(files, (x) => !x.sorted);
  assert.deepEqual([...groups].map(([k, v]) => [k, v.length]), [['D/DELs/Dig twins', 2], ['D/loose.pdf', 1]]);
});

test('meaning vectors are learned the same way, and break a tie the words leave', () => {
  const near = (a, b, i) => Float32Array.from([a, b, 0.01 * (i % 5)]);
  const meaning = CourseModel.trainVectors(Array.from({ length: 80 }, (_, i) => (i % 2
    ? { code: 'EEE F243', vector: near(1, 0, i) } : { code: 'BIO F110', vector: near(0, 1, i) })));
  const vector = meaning.read(near(1, 0, 1));
  assert.equal(meaning.courses[vector.indexOf(Math.max(...vector))], 'EEE F243');
  const unsure = model.read('exam marks question');
  const both = blend(model, unsure, meaning, vector);
  assert.ok(both[model.courses.indexOf('EEE F243')] > unsure[model.courses.indexOf('EEE F243')]);
  assert.equal(blend(model, unsure, meaning, null), unsure);
});

test('the passage picked is about the subject, not the cover or shared lines', () => {
  const rules = 'Answer all questions. Write your ID on every sheet.';
  const cover = Array(300).fill('general instructions for students').join(' ');
  const library = Array.from({ length: 60 }, (_, i) => ({ code: `CS F${100 + (i % 10)}`, text: `${rules}\ngeneral instructions for students\n${i < 5 ? 'kernel scheduler semaphore deadlock paging' : `topic${i}`}` }));
  const guide = readingGuide(library);
  const got = bestPassage(`${cover}\n${rules}\n${Array(60).fill('the kernel scheduler avoids deadlock with a semaphore and paging').join(' ')}`, guide);
  assert.match(got, /semaphore/);
  assert.doesNotMatch(got, /Write your ID/);
  assert.equal(bestPassage(rules, guide), '');
  assert.doesNotMatch(bestPassage(`${Array(40).fill('kernel paging').join(' ')}`, guide, { hide: new Set(['kernel']) }), /kernel/);
});

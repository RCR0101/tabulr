// node --test privacy.test.js   (made-up students)
const test = require('node:test');
const assert = require('node:assert');
const { privacy } = require('./privacy');
const ids = (n) => Array.from({ length: n }, (_, i) => `2099A7PS${String(1000 + i)}H`);
const why = (name, text) => privacy(name, text)?.why ?? null;

test('marks lists, class lists and contacts are found', () => {
  assert.strictEqual(why('a.pdf', `Midsem marks\n${ids(6).map((x, i) => `${i + 1} ${x} A Student ${20 + i}.5`).join('\n')}`), 'marks');
  assert.strictEqual(why('a.pdf', `Project groups\n${ids(6).map((x) => `${x} A Student`).join('\n')}`), 'students');
  assert.strictEqual(why('a.xlsx', Array.from({ length: 9 }, (_, i) => `Student ${i} 98765${43210 + i}`).join('\n')), 'contacts');
  assert.strictEqual(why('M1 marks.jpg', ''), 'name');
  assert.strictEqual(why('a.xlsx', `F102 CS F211 Black Board Here\n${ids(30).join('\n')}`), 'seating');
});

test('ordinary papers and team reports are not', () => {
  assert.strictEqual(why('Midsem.pdf', 'BITS Pilani Max. Marks: 40 Q1. Find the total charge, 9876543210 C'), null);
  assert.strictEqual(why('report.docx', `Submitted by\n${ids(4).join('\n')}\nTotal cost and score`), null);
  assert.notStrictEqual(why('Group assignment.pdf', `${ids(6).map((x) => `${x} 12`).join('\n')}\nTotal score\n${'analysis '.repeat(700)}`), 'marks');
  assert.strictEqual(why('Report.pdf', `Submitted by\n${ids(6).join('\n')}\n${'findings '.repeat(800)}`), 'report');
  assert.strictEqual(why('test.score.affine.alg', ''), null);
  assert.strictEqual(why('Marks of the working class.pdf', 'An essay about history and labour in the nineteenth century'), null);
});

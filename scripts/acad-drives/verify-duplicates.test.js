const test = require('node:test');
const assert = require('node:assert');
const { sameTitle, splitDepartments } = require('./verify-duplicates');

test('titles: abbreviations match, numbers and subjects do not', () => {
  assert.ok(sameTitle('DATA STRUCTURES & ALGO', 'Data Structures & Algorithms'));
  assert.ok(sameTitle('BIOCHEMICAL ENGG', 'BIOCHEMICAL ENGINEERING'));
  assert.ok(!sameTitle('MATHEMATICS-II', 'MATHEMATICS III'));
  assert.ok(!sameTitle('QUANTUM MECHANICS II', 'QUANTUM MECHANICS I'));
  assert.ok(!sameTitle('DISPENSING PHARMACY', 'MICROBIOLOGY'));
  assert.ok(sameTitle('Functions and Working of Stock', 'Functions and Working of Stock Exchanges'));
  assert.ok(!sameTitle('Practice School I', 'Systems Engineering Principles'));
});

test('glued CMS departments split only into real courses', () => {
  const codes = new Set(['ECE F242', 'EEE F242', 'INSTR F242', 'ECON F315', 'FIN F315', 'PHY F212', 'ECE F212', 'EEE F212', 'INSTR F212', 'ME F244', 'MF F244']);
  assert.deepStrictEqual(splitDepartments('ECEEEEINSTR', 'F242', codes), ['ECE', 'EEE', 'INSTR']);
  assert.deepStrictEqual(splitDepartments('ECONFIN', 'F315', codes), ['ECON', 'FIN']);
  assert.deepStrictEqual(splitDepartments('PHYECEEEEINSTR', 'F212', codes), ['PHY', 'ECE', 'EEE', 'INSTR']);
  assert.deepStrictEqual(splitDepartments('MEMF', 'F244', codes), ['ME', 'MF']);
  assert.strictEqual(splitDepartments('XYZ', 'F242', codes), null);
});

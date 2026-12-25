import assert from 'node:assert';
import test from 'node:test';
import { crashRates, readStack, worse } from './crashes.mjs';

test('wasm and js frames are looked up, others are kept', () => {
  const find = (file, line, column) => `${file}|${line}|${column}`;
  assert.deepEqual(readStack([
    '    at _crash (https://x/main.dart.wasm:wasm-function[12]:0x1f)',
    'aB@https://x/main.dart.js:3:40',
    '    at c (https://x/main.dart.js_12.part.js:1:2)',
    '    at <anonymous>',
  ].join('\n'), find), ['main.dart.wasm|0|31', 'main.dart.js|2|39', 'main.dart.js_12.part.js|0|1', 'at <anonymous>']);
});

test('rates count visits once, and only a real rise is worse', () => {
  const visit = (version, session, category) => ({ metadata: { version, session }, entries: category ? [{ category }] : [] });
  const many = (version, n, bad) => Array.from({ length: n }, (_, i) => visit(version, `${version}-${i}`, i < bad ? 'CRASH' : 'DATA'));
  const twice = [...many('2.5.9', 100, 1), ...many('2.5.10', 100, 5), visit('2.5.10', '2.5.10-0', 'CRASH')];
  assert.deepEqual(crashRates(twice).at(-1), { version: '2.5.10', visits: 100, crashed: 5 });
  assert.match(worse(crashRates(twice)), /2\.5\.10 crashes in 5 of 100/);
  assert.equal(worse(crashRates([...many('2.5.9', 200, 4), ...many('2.5.10', 200, 6)])), null);
  assert.equal(worse(crashRates([...many('2.5.9', 100, 0), ...many('2.5.10', 100, 2)])), null);
  assert.equal(worse(crashRates([...many('2.5.9', 100, 0), ...many('2.5.10', 10, 9)])), null);
});

test('a version that crashes often is reported even with nothing better before it', () => {
  const rate = (version, visits, crashed) => ({ version, visits, crashed });
  assert.equal(worse([rate('2.5.159', 158, 9)]), '2.5.159 crashes in 9 of 158 visits.');
  assert.match(worse([rate('2.5.159', 158, 9), rate('2.5.162', 100, 5)]), /2\.5\.162 crashes in 5 of 100/);
  assert.equal(worse([rate('2.5.159', 158, 3)]), null);
  assert.equal(worse([rate('2.5.159', 20, 2)]), null);
  assert.equal(worse([]), null);
});

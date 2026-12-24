// node --test library.test.js
const test = require('node:test');
const assert = require('node:assert');
const { wordsOf, wordList } = require('./library');

test('a word list says which files hold a word', () => {
  assert.deepStrictEqual(wordsOf('Heaps, heaps & C++ in 2024: constructor'), ['heaps', 'c++', 'constructor']);
  const list = wordList(['heaps trees', 'graphs', 'heaps', 'constructor heaps'].map((t, i) => ({ id: `f${i}`, words: wordsOf(t) })));
  assert.deepStrictEqual(list.files, ['f0', 'f1', 'f2', 'f3']);
  assert.deepStrictEqual(list.words.heaps, [0, 2, 1]); // files 0, 2 and 3
  assert.deepStrictEqual(list.words.constructor, [3]);
});

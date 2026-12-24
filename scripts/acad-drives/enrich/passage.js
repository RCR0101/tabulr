// Picks the part of a file that says most about its subject, for the meaning
// model to read. A file's first page is often a cover, an exam header or rules. Pure.
const { wordsIn } = require('./learn');

const line = (l) => l.replace(/\s+/g, ' ').trim();
const shape = (l) => l.toLowerCase().replace(/\d/g, '#'); // "Page 3 of 9" is the same line as "Page 4 of 9"

/** What separates subject words and lines from boilerplate, learned from [docs]: { code?, text }. */
function readingGuide(docs) {
  const df = new Map(), where = new Map();
  for (const d of docs) {
    for (const w of new Set(wordsIn(d.text))) df.set(w, (df.get(w) || 0) + 1);
    if (!d.code) continue;
    for (const l of new Set(d.text.split('\n').map(line))) {
      if (!l || l.length > 120) continue;
      const k = shape(l), codes = where.get(k);
      if (!codes) where.set(k, d.code); // a string until a second course has it: most lines never do
      else if (codes instanceof Set) codes.add(d.code);
      else if (codes !== d.code) where.set(k, new Set([codes, d.code]));
    }
  }
  const shared = new Set([...where].filter(([, c]) => c instanceof Set && c.size > 5).map(([l]) => l));
  const worth = (w) => ((df.get(w) || 0) > 3 ? Math.min(Math.log(docs.length / df.get(w)), 7) : 0);
  return { shared, worth };
}

/** The [size]-word stretch with the most subject words, without lines many courses share. '' if there is too little. */
function bestPassage(text, { shared, worth }, { size = 220, hide = new Set() } = {}) {
  let words = text.split('\n').map(line).filter((l) => l && !shared.has(shape(l))).join(' ').split(' ');
  if (hide.size) words = words.filter((w) => !wordsIn(w).some((x) => hide.has(x)));
  if (words.length < 15) return '';
  let best = -1, at = 0;
  const step = size / 2;
  const cut = (a) => words.slice(a, a + size).join(' ').slice(0, 1600);
  for (let a = 0; a === 0 || a < words.length - step; a += step) {
    const count = new Map();
    for (const w of wordsIn(cut(a))) count.set(w, (count.get(w) || 0) + 1);
    let score = 0;
    for (const [w, n] of count) score += worth(w) * (1 + Math.log(n)); // more of the window on the subject beats just touching it
    if (a === 0) score *= 1.1; // on a near tie, the start says what the file is about
    if (score > best) { best = score; at = a; }
  }
  return cut(at);
}

module.exports = { readingGuide, bestPassage };

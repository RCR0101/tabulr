// The courses whose handouts and past papers read most like a page. For pages that print no
// code: it gives a shortlist to choose from, never a decision. Pure.
const crypto = require('crypto');
const { words } = require('../match');
const { readable } = require('./page-rules');
const { pageCourse } = require('./course');

const terms = (text) => words(text).filter((w) => w.length > 2 && !/\d/.test(w));

class Topics {
  constructor() { this.tf = new Map(); this.df = new Map(); }

  /** One handout or paper of a course. Several add up; a word counts once in each. */
  add(code, text) {
    if (!this.tf.has(code)) this.tf.set(code, new Map());
    const tf = this.tf.get(code);
    for (const w of new Set(terms(text))) {
      if (!tf.has(w)) this.df.set(w, (this.df.get(w) || 0) + 1);
      tf.set(w, (tf.get(w) || 0) + 1);
    }
    this.norms = null;
  }

  get size() { return this.tf.size; }

  _weight(n, w) { return (1 + Math.log(n)) * Math.log(this.tf.size / this.df.get(w)); }

  /** [{ code, score }], closest first (cosine of tf-idf), cross-listed codes once. */
  closest(text, { k = 5, same = (a, b) => a === b } = {}) {
    this.norms ??= new Map([...this.tf].map(([c, tf]) => [c, Math.hypot(...[...tf].map(([w, n]) => this._weight(n, w)))]));
    const page = new Map();
    for (const w of terms(text)) if (this.df.has(w)) page.set(w, (page.get(w) || 0) + 1);
    const q = [...page].map(([w, n]) => [w, this._weight(n, w)]);
    const norm = Math.hypot(...q.map(([, x]) => x));
    if (!norm) return [];
    const scored = [];
    for (const [code, tf] of this.tf) {
      let dot = 0;
      for (const [w, x] of q) if (tf.has(w)) dot += x * this._weight(tf.get(w), w);
      if (dot) scored.push({ code, score: dot / (norm * this.norms.get(code)) });
    }
    const out = [];
    for (const s of scored.sort((a, b) => b.score - a.score)) {
      if (out.length === k) break;
      if (!out.some((o) => same(o.code, s.code))) out.push(s);
    }
    return out;
  }
}

/** Half the saved pages teach and the other half test, so a page is never
 * graded on what it taught. */
const teaches = (key) => crypto.createHash('md5').update(key).digest()[0] % 2 === 1;

/** Topics from saved handouts, and from saved pages that print one course's code. */
function loadTopics(handouts, pages, matcher) {
  const topics = new Topics();
  for (const h of handouts) if (h.code) topics.add(h.code, h.text);
  for (const p of pages) {
    const course = teaches(p.key) && readable(p.text) && pageCourse(p.text, '', matcher);
    if (course) topics.add(course.codes[0], matcher.stripCodes(p.text));
  }
  return topics;
}

/** A page with its course's code and title blanked, to test the shortlist
 * on pages whose course is known as if they had named none. */
function hideCourse(text, title, matcher) {
  const own = new Set(terms(title));
  return matcher.stripCodes(text).split(/\s+/).filter((w) => !terms(w).some((t) => own.has(t))).join(' ').trim();
}

module.exports = { Topics, loadTopics, teaches, hideCourse };

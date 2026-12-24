// Learns which words point to which course from files already in the right
// folder, then says which course a page or a whole folder reads like.
// Pure: text in, courses and probabilities out.
const fs = require('fs');

const wordsIn = (text, max = 40000) => text.slice(0, max).toLowerCase().match(/[a-z]{3,}/g) || [];

/** One weight per word per course (softmax regression on tf-idf). */
class CourseModel {
  constructor(courses, words, idf, weights, bias) {
    Object.assign(this, { courses, words, idf, weights, bias });
    this.at = new Map(words.map((w, i) => [w, i]));
  }

  /** [words, values] of a text, unit length. */
  _vector(text) {
    const count = new Map();
    for (const w of wordsIn(text)) { const i = this.at.get(w); if (i !== undefined) count.set(i, (count.get(i) || 0) + 1); }
    const ix = Int32Array.from(count.keys());
    const v = Float32Array.from(count, ([i, n]) => (1 + Math.log(n)) * this.idf[i]);
    let norm = 0;
    for (const x of v) norm += x * x;
    norm = Math.sqrt(norm) || 1;
    for (let i = 0; i < v.length; i++) v[i] /= norm;
    return [ix, v];
  }

  _scores([ix, v], out) {
    const K = this.courses.length, W = this.weights;
    out.set(this.bias);
    for (let n = 0; n < ix.length; n++) {
      const x = v[n], row = ix[n] * K;
      for (let k = 0; k < K; k++) out[k] += x * W[row + k];
    }
    let top = -Infinity, sum = 0;
    for (let k = 0; k < K; k++) if (out[k] > top) top = out[k];
    for (let k = 0; k < K; k++) sum += out[k] = Math.exp(out[k] - top);
    for (let k = 0; k < K; k++) out[k] /= sum;
    return out;
  }

  /** The probability of each course, in the order of [courses]. */
  read(text) { return this._scores(this._vector(text), new Float32Array(this.courses.length)); }

  /** rows: [{ k: course, w: how much it counts, x: [words, values] }]. */
  _fit(rows, { epochs, rate, smooth }) {
    const K = this.courses.length;
    const seen = new Float32Array(this.weights.length).fill(1e-8), seenBias = new Float32Array(K).fill(1e-8);
    const p = new Float32Array(K), active = new Int32Array(K);
    let random = 1;
    const next = () => (random = (random * 48271) % 2147483647) / 2147483647;
    for (let e = 0; e < epochs; e++) {
      for (let i = rows.length - 1; i > 0; i--) { const j = Math.floor(next() * (i + 1)); [rows[i], rows[j]] = [rows[j], rows[i]]; }
      const lr = rate / (e + 1);
      for (const { k: y, w, x } of rows) {
        this._scores(x, p);
        // Only the courses in contention learn from a file: 5x faster than all of them.
        let near = 0;
        for (let k = 0; k < K; k++) {
          p[k] = (p[k] - smooth / K - (k === y ? 1 - smooth : 0)) * w;
          if (p[k] > 0.002 || p[k] < -0.002) active[near++] = k;
        }
        const [ix, v] = x;
        for (let n = 0; n < ix.length; n++) {
          const row = ix[n] * K, val = v[n];
          for (let a = 0; a < near; a++) {
            const at = row + active[a], g = p[active[a]] * val;
            this.weights[at] -= (lr * g) / Math.sqrt(seen[at] += g * g);
          }
        }
        for (let k = 0; k < K; k++) { const s = (seenBias[k] += p[k] * p[k]); this.bias[k] -= (0.1 * lr * p[k]) / Math.sqrt(s); }
      }
    }
  }

  /** docs: [{ code, text }]. The same docs always give the same model. */
  static train(docs, { epochs = 2, rate = 0.5, minFiles = 4, smooth = 0.05 } = {}) {
    const df = new Map();
    for (const d of docs) for (const w of new Set(wordsIn(d.text))) df.set(w, (df.get(w) || 0) + 1);
    const words = [...df].filter(([, n]) => n >= minFiles).map(([w]) => w);
    const idf = Float32Array.from(words, (w) => Math.log(docs.length / df.get(w)));
    const courses = [...new Set(docs.map((d) => d.code))].sort();
    const K = courses.length, id = new Map(courses.map((c, i) => [c, i]));
    const m = new CourseModel(courses, words, idf, new Float32Array(words.length * K), new Float32Array(K));
    const size = new Float32Array(K);
    for (const d of docs) size[id.get(d.code)]++;
    // Small courses count for more, but not as much as big ones in all.
    const mean = docs.reduce((s, d) => s + 1 / Math.sqrt(size[id.get(d.code)]), 0) / docs.length;
    // Page one is all a scan or a short file has, so learn from it on its own too.
    const rows = docs.flatMap((d) => {
      const own = { k: id.get(d.code), w: 1 / Math.sqrt(size[id.get(d.code)]) / mean };
      return [d.text, ...(d.text.length > 6000 ? [d.text.slice(0, 4000)] : [])].map((t) => ({ ...own, x: m._vector(t) }));
    });
    m._fit(rows, { epochs, rate, smooth });
    return m;
  }

  /** The same learner on meaning vectors: docs are { code, vector }, and read() takes a vector. */
  static trainVectors(docs, { epochs = 6, rate = 0.5, smooth = 0.05 } = {}) {
    const size = new Map();
    for (const d of docs) size.set(d.code, (size.get(d.code) || 0) + 1);
    const courses = [...size.keys()].sort(), id = new Map(courses.map((c, i) => [c, i])), D = docs[0].vector.length;
    const ix = Int32Array.from({ length: D }, (_, i) => i);
    const m = new CourseModel(courses, [], new Float32Array(0), new Float32Array(D * courses.length), new Float32Array(courses.length));
    m._vector = (v) => [ix, v];
    const mean = docs.reduce((s, d) => s + 1 / Math.sqrt(size.get(d.code)), 0) / docs.length;
    m._fit(docs.map((d) => ({ k: id.get(d.code), w: 1 / Math.sqrt(size.get(d.code)) / mean, x: [ix, d.vector] })), { epochs, rate, smooth });
    return m;
  }

  save(file) {
    const head = Buffer.from(JSON.stringify({ courses: this.courses, words: this.words }));
    const size = Buffer.alloc(8); size.writeUInt32LE(head.length); size.writeUInt32LE((4 - (head.length % 4)) % 4, 4);
    const raw = (a) => Buffer.from(a.buffer, a.byteOffset, a.byteLength);
    fs.writeFileSync(file, Buffer.concat([size, head, Buffer.alloc(size.readUInt32LE(4)), raw(this.idf), raw(this.bias), raw(this.weights)]));
  }

  static load(file) {
    const b = fs.readFileSync(file), n = b.readUInt32LE(0);
    const { courses, words } = JSON.parse(b.subarray(8, 8 + n));
    let at = b.byteOffset + 8 + n + b.readUInt32LE(4);
    const take = (len) => { const a = new Float32Array(b.buffer.slice(at, at + len * 4)); at += len * 4; return a; };
    const idf = take(words.length), bias = take(courses.length);
    return new CourseModel(courses, words, idf, take(words.length * courses.length), bias);
  }
}

/** Two models' reads of one file as one, in [words]' course order. The words lead; a missing [other] changes nothing. */
function blend(words, read, meaning, other, share = 0.4) {
  if (!other) return read;
  const at = new Map(meaning.courses.map((c, i) => [c, i]));
  const out = read.map((p, k) => Math.exp((1 - share) * Math.log(p + 1e-3) + share * Math.log((other[at.get(words.courses[k])] || 0) + 1e-3)));
  const sum = out.reduce((a, b) => a + b, 0);
  return out.map((x) => x / sum);
}

/** The course a folder's files point to together: { code, p, agree, files, top }.
 * [reads] is one read() per file. */
function vote(model, reads) {
  const K = model.courses.length, sum = new Float64Array(K);
  for (const r of reads) for (let k = 0; k < K; k++) sum[k] += Math.log(r[k] + 1e-3);
  // Files in a folder repeat each other, so ten don't count as ten opinions.
  const scale = Math.sqrt(Math.min(reads.length, 8)) / reads.length;
  const order = [...sum.keys()].sort((a, b) => sum[b] - sum[a]);
  const total = order.reduce((s, k) => s + Math.exp((sum[k] - sum[order[0]]) * scale), 0);
  const best = (r) => r.indexOf(Math.max(...r));
  return {
    code: model.courses[order[0]], p: 1 / total, files: reads.length,
    agree: reads.filter((r) => best(r) === order[0]).length / reads.length,
    top: order.slice(0, 5).map((k) => model.courses[k]),
  };
}

/** Whether to trust a vote enough to put it in front of a person as an answer. */
const sure = (v) => v.files >= 5 && v.p >= 0.9 && v.agree >= 0.5;

/** What a group's printed codes and its vote say together: { code, sure, printed }.
 * [says] is each file's printed code or null; [named] when the folder's own name gives the code it is filed under. */
function settle(says, v, named = false) {
  const count = new Map();
  for (const c of says) if (c) count.set(c, (count.get(c) || 0) + 1);
  const [code, k] = [...count].sort((a, b) => b[1] - a[1])[0] || [];
  // A few pages can't speak for a big folder, and slides often keep an older course's header.
  if (!code || k < says.length / 2) return { code: v.code, sure: !named && sure(v), printed: false };
  return { code, sure: v.code === code || (k >= 3 && !named), printed: true };
}

/** Groups files by the highest folder that holds only [inGroup] files. A file whose own folder is
 * mixed stands alone, under its full path, so a pin never moves its neighbours. files: [{ drive, path }]. */
function courseFolders(files, inGroup) {
  const parents = (f) => { const p = [f.drive, ...(f.path || '').split('/').slice(0, -1)]; return p.map((_, i) => p.slice(0, i + 1).join('/')); };
  const mixed = new Set();
  for (const f of files) if (!inGroup(f)) for (const p of parents(f)) mixed.add(p);
  const out = new Map();
  for (const f of files) {
    if (!inGroup(f)) continue;
    const ps = parents(f);
    const key = ps.find((p) => !mixed.has(p)) || `${f.drive}/${f.path}`;
    if (!out.has(key)) out.set(key, []);
    out.get(key).push(f);
  }
  return out;
}

module.exports = { CourseModel, blend, vote, sure, settle, courseFolders, wordsIn };

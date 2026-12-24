#!/usr/bin/env node
// Learns every course's words from the files library.js has read, and suggests where files
// with no course, or in the wrong folder, belong. Writes only local files; nothing online.
//
//   node -r dotenv/config courses.js --vectors              have the meaning model read what it hasn't (needs Ollama running)
//   node -r dotenv/config courses.js --check [--fold 0-4]   score it on drives it has not seen
//   node -r dotenv/config courses.js                        write enrich-review-places-<date>.csv, with a pin command for each
const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const { eachEntry } = require('./library');
const { privacy } = require('./privacy');
const { CourseModel, blend, vote, sure, settle, courseFolders } = require('./enrich/learn');
const { readingGuide, bestPassage } = require('./enrich/passage');
const { pageCourse, courseVerdict } = require('./enrich/course');
const { reviewer } = require('./enrich/store');
const { words } = require('./match');

const hash = (s) => crypto.createHash('md5').update(s).digest();
const CODE_FILE = /\.(java|c|cpp|cc|py|h|csv|json|v|m|sql|css|js)$/i;
const isUnsorted = (codes) => !codes?.length || codes.every((c) => /^un(classified|categorized)$/i.test(c));
const pct = (n, of) => (of ? `${((100 * n) / of).toFixed(0)}%` : '-');

/** Every readable file once: { id, drive, path, codes, text, says, label }. `label` is set
 * when the folders print one course code and the page doesn't print another. */
async function loadFiles(matcher) {
  const one = new Map(); // code -> the one name its cross-listed codes share
  const canon = (c) => {
    if (!one.has(c)) one.set(c, [...new Set(one.values())].find((o) => matcher.same(o, c)) || c);
    return one.get(c);
  };
  const files = new Map();
  await eachEntry((e) => {
    if (e.text.length < 200 || CODE_FILE.test(e.name)) return;
    if (privacy(e.name, e.text)) return; // a marks list is about students, not the subject
    const page = pageCourse(e.text.slice(0, 4000), '', matcher);
    const r = matcher.match(e.drive, e.path);
    const folder = r.tier === 'code' ? matcher._distinct(r.codes) : [];
    const agrees = !page || page.codes.some((c) => matcher.same(c, folder[0]));
    files.set(e.id, {
      id: e.id, name: e.name, drive: e.drive, path: e.path, codes: e.codes, type: e.type, scan: !!e.scan,
      text: matcher.stripCodes(e.text.slice(0, 40000)), says: page && canon(page.codes[0]),
      named: folder.some((c) => e.codes?.some((o) => matcher.same(o, c))),
      label: folder.length === 1 && agrees ? canon(folder[0]) : null,
    });
  });
  return { files: [...files.values()], canon };
}

/** The same text in ten drives teaches once. */
function distinct(files) {
  const seen = new Set();
  return files.filter((f) => {
    const k = hash(f.text.toLowerCase().replace(/[^a-z]+/g, '').slice(0, 1500)).toString('hex');
    return !seen.has(k) && seen.add(k);
  });
}

const VECTORS = path.join(__dirname, 'enrich-vectors.jsonl');
const EMBED_MODEL = 'qwen3-embedding:0.6b';
const PER_COURSE = 35; // more files of one course add little

const titleWords = (f, matcher) => new Set(words(matcher.titles.get(f.label) || ''));

async function savedVectors() {
  const saved = new Map();
  await eachEntry((v) => { if (v.model === EMBED_MODEL) saved.set(v.id, new Float32Array(new Uint8Array(Buffer.from(v.vector, 'base64')).buffer)); }, VECTORS);
  return saved;
}

/** One vector for each file worth one: all that need a course, and enough of each course to learn from.
 * Course titles are blanked first, so --check never sees the answer. */
async function makeVectors(files, matcher) {
  const saved = await savedVectors();
  const known = distinct(files.filter((f) => f.label));
  const guide = readingGuide(known.map((f) => ({ code: f.label, text: f.text })));
  const count = new Map();
  const taught = [...known].sort((a, b) => (hash(a.id).compare(hash(b.id)))).filter((f) => {
    count.set(f.label, (count.get(f.label) || 0) + 1);
    return count.get(f.label) <= PER_COURSE;
  });
  const todo = [...files.filter((f) => !f.label), ...taught].filter((f) => !saved.has(f.id))
    .map((f) => ({ id: f.id, passage: bestPassage(f.text, guide, { hide: titleWords(f, matcher) }) })).filter((f) => f.passage);
  console.log(`${saved.size} read before, ${todo.length} to read`);
  const host = (process.env.OLLAMA_HOST || '127.0.0.1:11434').replace(/^(?!https?:)/, 'http://');
  const t0 = Date.now();
  if (fs.existsSync(VECTORS)) fs.appendFileSync(VECTORS, '\n');
  for (let i = 0; i < todo.length; i += 32) {
    const batch = todo.slice(i, i + 32);
    const res = await fetch(`${host}/api/embed`, { method: 'POST', body: JSON.stringify({ model: EMBED_MODEL, input: batch.map((f) => f.passage), truncate: true, options: { num_ctx: 1024 } }) });
    const { embeddings, error } = await res.json();
    if (!embeddings) throw new Error(error || `Ollama answered ${res.status}`);
    fs.appendFileSync(VECTORS, batch.map((f, n) => JSON.stringify({ id: f.id, model: EMBED_MODEL, vector: Buffer.from(Float32Array.from(embeddings[n]).buffer).toString('base64') })).join('\n') + '\n');
    if (i % 1600 === 0 && i) console.log(`[${i}/${todo.length}] ${((Date.now() - t0) / 60000).toFixed(1)} min`);
  }
  console.log('Done.');
}

/** A reader for files: the words alone, or with the meaning vectors when there are any. */
function learn(teach, vectors) {
  const byWords = CourseModel.train(teach.map((f) => ({ code: f.label, text: f.text })));
  const withVector = teach.filter((f) => vectors.has(f.id));
  if (withVector.length < 1000) return { courses: byWords.courses, model: byWords, read: (f, text = f.text) => byWords.read(text) };
  const byMeaning = CourseModel.trainVectors(withVector.map((f) => ({ code: f.label, vector: vectors.get(f.id) })));
  return {
    courses: byWords.courses, model: byWords,
    read: (f, text = f.text) => blend(byWords, byWords.read(text), byMeaning, vectors.has(f.id) ? byMeaning.read(vectors.get(f.id)) : null),
  };
}

/** Trains on four fifths of the drives and tests on the rest, with each course's own title blanked. */
function check(files, matcher, fold, vectors) {
  const known = distinct(files.filter((f) => f.label));
  const held = (f) => hash(f.drive)[1] % 5 === fold;
  const t0 = Date.now();
  const teach = known.filter((f) => !held(f));
  const { model, read } = learn(teach, vectors);
  console.log(`Learned ${model.courses.length} courses from ${teach.length} files in ${((Date.now() - t0) / 1000).toFixed(0)} s`);
  const count = new Map();
  const test = known.filter((f) => held(f) && f.type !== 'handout').sort((a, b) => (a.id < b.id ? -1 : 1))
    .filter((f) => { const k = `${f.drive}|${f.label}`; count.set(k, (count.get(k) || 0) + 1); return count.get(k) <= 20; });
  const blank = (f) => { const own = titleWords(f, matcher); return f.text.split(/\s+/).filter((w) => !words(w).some((x) => own.has(x))).join(' '); };
  for (const f of test) f.read = read(f, blank(f));
  const tally = (rows) => `${rows.length}, right ${pct(rows.filter((r) => r.v.code === r.label).length, rows.length)}, in the top five ${pct(rows.filter((r) => r.v.top.includes(r.label)).length, rows.length)}`;
  const alone = test.map((f) => ({ label: f.label, scan: f.scan, v: vote(model, [f.read]) }));
  console.log(`Files alone: ${tally(alone)}`);
  if (alone.some((r) => r.scan)) console.log(`  scans: ${tally(alone.filter((r) => r.scan))}`);
  const folders = [];
  for (const label of new Set(test.map((f) => f.label))) {
    for (const group of courseFolders(test, (f) => f.label === label).values()) folders.push({ label, v: vote(model, group.map((f) => f.read)) });
  }
  console.log(`Folders of 5 or more: ${tally(folders.filter((r) => r.v.files >= 5))}`);
  console.log(`  the ones it is sure of: ${tally(folders.filter((r) => sure(r.v)))}`);
}

function suggest(files, matcher, canon, vectors) {
  const known = distinct(files.filter((f) => f.label));
  const { model, read } = learn(known, vectors);
  const file = path.join(__dirname, `enrich-review-places-${new Date().toISOString().slice(0, 10)}.csv`);
  fs.rmSync(file, { force: true });
  const review = reviewer(file, 'why,sure,filed_under,suggestion,title,files,agree,other_guesses,folder,command');
  const n = {};
  const row = (why, isSure, filed, code, group, agree, others, folder) => {
    n[`${why}, ${isSure ? 'sure' : 'not sure'}`] = (n[`${why}, ${isSure ? 'sure' : 'not sure'}`] || 0) + group.length;
    const [drive, ...rest] = folder.split('/');
    const pin = isSure && rest.length ? `node acad-drive-master.js pin ${JSON.stringify(drive)} ${JSON.stringify(rest.join('/'))} "${code}"` : '';
    review([why, isSure ? 'yes' : '', filed, code, matcher.titles.get(code) || '', group.length, agree, others, folder, pin]);
  };
  const place = (why, inGroup, filedAs) => {
    for (const [folder, group] of courseFolders(files, inGroup)) {
      const filed = filedAs(group[0]);
      const v = vote(model, group.map((f) => read(f)));
      const best = settle(group.map((f) => f.says), v, group.some((f) => f.named));
      if (filed && (!best.sure || matcher.same(filed, best.code))) continue;
      // The same course under its old or new number is filed right.
      if (filed && courseVerdict([filed], { codes: [best.code] }, '', matcher)?.verdict !== 'differs') continue;
      const agree = best.printed ? group.filter((f) => f.says === best.code).length / group.length : v.agree;
      row(best.printed ? `${why} (code on the page)` : why, best.sure, filed || '', best.code, group, pct(agree, 1), v.top.filter((c) => c !== best.code).slice(0, 4).join(' | '), folder);
    }
  };
  place('no course', (f) => isUnsorted(f.codes), () => null);
  // Filed by a folder's name rather than its code, so none of these taught the model.
  const byName = new Map();
  for (const f of files) if (!f.label && !isUnsorted(f.codes)) { const c = canon(f.codes[0]); if (!byName.has(c)) byName.set(c, []); byName.get(c).push(f); }
  for (const c of byName.keys()) place('maybe wrong course', (f) => !f.label && !isUnsorted(f.codes) && canon(f.codes[0]) === c, () => c);
  console.log(n);
  console.log(`To review: ${file}`);
}

async function main() {
  const args = process.argv.slice(2);
  const { AcadDriveMaster } = require('./acad-drive-master');
  const master = new AcadDriveMaster();
  await master.initialize();
  const { files, canon } = await loadFiles(master.matcher);
  console.log(`${files.length} files with text, ${files.filter((f) => f.label).length} in a folder with a course code, ${files.filter((f) => isUnsorted(f.codes)).length} with no course`);
  if (args.includes('--vectors')) return makeVectors(files, master.matcher);
  const vectors = args.includes('--words-only') ? new Map() : await savedVectors();
  if (args.includes('--check')) check(files, master.matcher, args.includes('--fold') ? +args[args.indexOf('--fold') + 1] : 0, vectors);
  else suggest(files, master.matcher, canon, vectors);
}

if (require.main === module) main().then(() => process.exit(0), (e) => { console.error(e); process.exit(1); });
module.exports = { distinct };

#!/usr/bin/env node
// Reads page one of past papers, solutions and unsorted files, and works out the
// exam, the term, what the file really is, and which course the page names.
//
//   node enrich.js CS_F211 [--out f.jsonl]          reads the course's R2 shard; writes nothing.
//   node -r dotenv/config enrich.js CS_F211|--all --firestore [--apply] [--redo]
//     reads acad_drives_files; --apply writes the values that change, stamps
//     content_meta and logs each file's old values.
//   node -r dotenv/config enrich.js --undo f.jsonl  puts back what a run changed.
//   node -r dotenv/config enrich.js --handouts      learns each course's topics from its handouts (no model).
//   node -r dotenv/config enrich.js --papers        the same from past papers and slides in folders that name their course.
//
//   --no-model        printed headers and codes only      --always-model  ask about every file
//   --unsorted        only files with no course           --sample 300    a fixed random few
//   --pick            let the model choose a course for unsorted files from the closest by topic
//   --per-course 20   files each course learns from, with --papers
//   --labels f.json   only hand-labelled files            --fresh         ignore saved answers
//   --model, --out, --answers, --review, --undo-log, --cache   other names and places
//
// Courses are never changed here; suggestions go to enrich-review-<date>.csv.
// The parts live in enrich/; see "Reading pages" in the README.
const fs = require('fs');
const os = require('os');
const path = require('path');
const crypto = require('crypto');
const { CourseMatcher } = require('./match');
const { r2Get, pageTexts, pageImage } = require('./enrich/files');
const { readable } = require('./enrich/page-rules');
const { ask } = require('./enrich/model');
const { pageCourse, folderPins, gradeByDept } = require('./enrich/course');
const { loadTopics, teaches } = require('./enrich/topics');
const { ENRICH_VERSION, READ_TYPES, needsRead, changes } = require('./enrich/decide');
const { openStore, reviewer } = require('./enrich/store');
const { reader, suggest, keyOf, isUnsorted } = require('./enrich/run');
const { stamped } = require('./records');

const DOC = /\.(pdf|docx?|pptx?|jpe?g|png)$/i;
const AHEAD = 12;
const PER_COURSE = 10;
const today = new Date().toISOString().slice(0, 10);
const TITLES = Object.fromEntries(require('./bulletin-titles.json').map(([t, c]) => [c, t]));

/** Restores each file's old values from an undo log, newest run first. */
async function undo(file) {
  const admin = require('firebase-admin');
  admin.initializeApp({ credential: admin.credential.cert(require(process.env.SERVICE_ACCOUNT_PATH || './serviceAccountKey.json')) });
  const db = admin.firestore();
  const del = admin.firestore.FieldValue.delete();
  const lines = fs.readFileSync(file, 'utf8').trim().split('\n').map(JSON.parse).reverse();
  for (const { id, before, content_meta } of lines) {
    const back = Object.fromEntries(Object.entries(before).map(([k, v]) => [k, v ?? del]));
    await db.collection('acad_drives_files').doc(id).update(stamped({ ...back, content_meta: content_meta ?? del }));
  }
  console.error(`Restored ${lines.length} files from ${file}. Run build-index to publish.`);
  process.exit(0);
}

/** Downloads into `cache`, removed after use unless `keep`. Pages are worked
 * out once per file, so `prepare` can do it before the model is free. */
function localFiles(cache, keep, { pictures = false } = {}) {
  const made = new Map(); // local -> Map(what -> promise)
  const once = (local, what, make) => {
    if (!made.has(local)) made.set(local, new Map());
    const m = made.get(local);
    if (!m.has(what)) m.set(what, make());
    return m.get(what);
  };
  const texts = (local) => once(local, 'texts', () => pageTexts(local));
  const image = (local, page = 1, dpi = undefined) => once(local, `${page}@${dpi}`, () => pageImage(local, cache, page, dpi));
  const open = async (f) => {
    const local = path.join(cache, `${f.id}${path.extname(f.name).toLowerCase()}`);
    if (fs.existsSync(local)) return local;
    for (let attempt = 1; ; attempt++) {
      try { fs.writeFileSync(local, await r2Get(f.storagePath)); return local; } catch (e) {
        if (attempt >= 3) throw e;
        await new Promise((res) => setTimeout(res, 5000 * attempt));
      }
    }
  };
  const prepare = async (f) => {
    const local = await open(f);
    if (!readable((await texts(local))[0]) && pictures) await image(local);
    return local;
  };
  const close = (local) => { made.delete(local); if (!keep) fs.rmSync(local, { force: true }); };
  return { open, prepare, close, texts, image, isPdf: (local) => /\.pdf$/i.test(local) };
}

/** Calls each(f, local) in order, with the next few files fetched and read meanwhile. */
async function forEachFile(docs, files, needsFile, each) {
  const pending = new Map();
  const started = Date.now();
  let failed = 0;
  for (let i = 0; i < docs.length; i++) {
    for (let j = i; j <= i + AHEAD && j < docs.length; j++) {
      if (!pending.has(j)) pending.set(j, needsFile(docs[j]) ? files.prepare(docs[j]).catch((e) => e) : null);
    }
    if (i && i % 100 === 0) {
      const per = (Date.now() - started) / i;
      console.error(`[${i}/${docs.length}] ${(per / 1000).toFixed(1)} s/file, ~${((docs.length - i) * per / 3600000).toFixed(1)} h left; failed ${failed}`);
    }
    let local = await pending.get(i);
    pending.delete(i);
    // A copy read a moment ago may have saved this download, or not.
    if (!local && needsFile(docs[i])) local = await files.open(docs[i]).catch((e) => e);
    if (local instanceof Error) { failed++; console.error(`  skip ${docs[i].id} ${docs[i].name}: ${local.message}`); continue; }
    await each(docs[i], local);
    if (local) files.close(local);
  }
  return failed;
}

// CMS exports are filed by BITS itself, so their folder names are the surest labels.
const CMS_RIP = /\b[CL]MS\b.*\bRIPS?\b/i;

/** A few files per course that teach what it is about: CMS exports first, then papers before
 * slides, only from folders that print one course's code. Files that test the shortlist are left out. */
function pickPapers(docs, matcher, perCourse = PER_COURSE) {
  const rank = { pyq: 0, solutions: 1, lectures: 2, notes: 3, assignments: 4 };
  const cms = (f) => +CMS_RIP.test(`${f.driveName}/${f.path}`);
  const by = new Map();
  for (const f of docs) {
    if (!(f.resource_type in rank) || f.size < 5000 || f.size > 6e6 || !teaches(keyOf(f))) continue;
    const r = matcher.match(f.driveName, f.path);
    const codes = r.tier === 'code' ? matcher._distinct(r.codes) : [];
    if (codes.length === 1) by.set(codes[0], [...(by.get(codes[0]) || []), { ...f, course_codes: codes }]);
  }
  return [...by.values()].flatMap((l) => l
    .sort((a, b) => cms(b) - cms(a) || rank[a.resource_type] - rank[b.resource_type] || (a.id < b.id ? -1 : 1)).slice(0, perCourse));
}

/** Saves the first pages of each handout or paper, with the course it is for.
 * `agree`: skip one whose page prints another course than its folder. */
async function learnPages(docs, { files, store, matcher, agree = false }) {
  let learned = 0;
  const failed = await forEachFile(docs, files, (f) => !store.get(keyOf(f)), async (f, local) => {
    if (!local) return;
    const text = (await files.texts(local)).slice(0, 4).join('\n').slice(0, 12000);
    const filed = isUnsorted(f) ? [] : matcher._distinct(f.course_codes);
    const printed = pageCourse(text, '', matcher)?.codes[0];
    const code = printed || (filed.length === 1 ? filed[0] : null);
    const ok = readable(text) && !!code && !(agree && printed && !matcher.same(printed, filed[0]));
    store.put({ key: keyOf(f), code: ok ? code : null, text: ok ? text : '' });
    if (ok) learned++;
  });
  const usable = store.values().filter((h) => h.code);
  console.error(`Learned ${learned} new pages (${failed} failed): ${usable.length} usable, ${new Set(usable.map((h) => h.code)).size} courses.`);
}

function printRow(r) {
  const p = r.proposed;
  const term = p.acad_year ? `${p.acad_year}-${String((p.acad_year + 1) % 100).padStart(2, '0')}${p.semester ? ` S${p.semester}` : ''}` : '-';
  const flag = r.course && r.course.verdict !== 'agrees' ? ` [${r.course.verdict}: page says ${r.course.says}]` : '';
  console.log(`${p.source.padEnd(6)} ${String(p.exam).padEnd(7)} ${term.padEnd(11)} paper=${p.is_paper} ${r.read} ${r.ms}ms  ${r.name}${r.collection ? ' [collection]' : ''}${flag}`);
}

function printSummary(rows) {
  const n = (fn) => rows.filter(fn).length;
  const v = (k) => n((r) => r.course?.verdict === k);
  const pct = (a, b) => `${a} of ${b} (${b ? Math.round((100 * a) / b) : 0}%)`;
  console.error(`Read ${rows.length}: ${n((r) => r.proposed.type !== r.now.type)} change type, ${n((r) => r.collection)} collections, ${n((r) => r.looks > 1)} needed another look, ${n((r) => r.model?.error)} model errors.`);
  console.error(`Course named on the page in ${n((r) => r.course)}: ${v('agrees')} filed right, ${v('differs')} filed under another course, ${v('renumbered')} print an older or newer code, ${v('unsorted')} unsorted ones it can place.`);
  const silent = n((r) => r.unsorted && !r.course);
  if (silent) console.error(`Unsorted and silent: ${silent}; ${n((r) => r.suggest?.via.startsWith('folder'))} placed by folder, ${n((r) => r.suggest?.via.startsWith('model'))} by the model, ${n((r) => r.suggest?.via.startsWith('closest'))} with a shortlist, ${n((r) => r.suggestError)} errors.`);
  const grades = gradeByDept(rows);
  const sum = (k) => grades.reduce((s, g) => s + g[k], 0);
  const total = sum('right') + sum('wrong') + sum('unsorted');
  if (total) console.error(`Filing checked against codes printed on the page: ${pct(sum('right'), total)} right, ${sum('wrong')} wrong, ${sum('unsorted')} unsorted.`);
  for (const g of grades.filter((x) => x.wrong + x.unsorted).slice(0, 12)) console.error(`  ${g.dept.padEnd(5)} ${g.right} right, ${g.wrong} wrong, ${g.unsorted} unsorted`);
  const ranked = rows.filter((r) => r.taught);
  if (ranked.length) console.error(`Shortlist by topic, with the code hidden: first ${pct(ranked.filter((r) => r.rank === 1).length, ranked.length)}, in the top 5 ${pct(ranked.filter((r) => r.rank).length, ranked.length)}; ${n((r) => r.taught === false)} more are of courses it hasn't learned.`);
  for (const p of folderPins(rows)) console.error(`  ${p.files} of ${p.of} agree: node acad-drive-master.js pin ${JSON.stringify(p.drive)} ${JSON.stringify(p.folder)} "${p.code}"`);
}

async function main() {
  const args = process.argv.slice(2);
  const has = (k) => args.includes(k);
  const opt = (k, d) => (has(k) ? args[args.indexOf(k) + 1] : d);
  if (args[0] === '--undo') return undo(args[1]);
  const shard = args[0] && !args[0].startsWith('--') ? args[0] : 'CS_F211';
  const model = opt('--model', 'inkling-2-mini');
  const learning = has('--handouts') || has('--papers');
  const useModel = !has('--no-model') && !learning;
  const apply = has('--apply');
  const fromFirestore = has('--firestore') || has('--all') || learning;
  if (apply && !useModel) throw new Error('--apply needs the model: without it, what it read before would be blanked');
  if (apply && !fromFirestore) throw new Error('--apply needs --firestore (doc ids and resume state live there)');

  let db = null, matcher, found;
  if (fromFirestore) {
    const { AcadDriveMaster } = require('./acad-drive-master');
    const master = new AcadDriveMaster();
    await master.initialize();
    ({ db, matcher } = master);
    const col = db.collection('acad_drives_files');
    const unsorted = (f) => !!f.course_codes?.includes('unclassified');
    const wanted = has('--handouts') ? (f) => f.resource_type === 'handout'
      : has('--papers') ? () => true
      : has('--unsorted') ? unsorted
      : has('--all') ? (f) => READ_TYPES.includes(f.resource_type) || unsorted(f)
      : null;
    // One course is a small query; anything wider comes from the saved records.
    const { docs: rows } = wanted ? await master.fileRecords()
      : await col.where('course_codes', 'array-contains', shard.replace(/_/g, ' ')).get();
    found = rows.map((d) => ({ id: d.id, ...d.data() })).filter(wanted ?? (() => true));
    if (!has('--redo') && !learning) found = found.filter((f) => needsRead(f.content_meta));
  } else {
    found = JSON.parse(await r2Get(`tabulr_meta/acad-drives/files/${shard}.json`)).files
      .map((f) => (f.course_codes?.length ? f : { ...f, course_codes: [shard.replace(/_/g, ' ')] }));
    matcher = new CourseMatcher({ courses: Object.entries(TITLES).map(([code, name]) => ({ code, name })) });
  }
  const only = has('--labels') && new Set(Object.keys(JSON.parse(fs.readFileSync(opt('--labels'), 'utf8'))));
  // A copy marked duplicateOf is hidden from students; its kept original gets read.
  let docs = found.filter((f) => DOC.test(f.name) && !f.duplicateOf && (!only || only.has(f.id))
    && (learning || READ_TYPES.includes(f.resource_type) || isUnsorted(f)));
  if (has('--papers')) docs = pickPapers(docs, matcher, +opt('--per-course', PER_COURSE));
  if (has('--sample')) {
    const order = (f) => crypto.createHash('md5').update(f.id).digest('hex');
    docs = docs.map((f) => [order(f), f]).sort((a, b) => (a[0] < b[0] ? -1 : 1)).slice(0, +opt('--sample')).map(([, f]) => f);
  }

  const cache = opt('--cache', path.join(os.tmpdir(), 'acad-enrich', learning ? 'learning' : shard));
  const keep = has('--cache') || !fromFirestore;
  fs.mkdirSync(cache, { recursive: true });
  const files = localFiles(cache, keep, { pictures: useModel });
  const handouts = openStore(opt('--handouts-file', path.join(__dirname, 'enrich-handouts.jsonl')));
  console.error(`${fromFirestore ? 'Firestore' : shard}: ${docs.length} files to read, model ${useModel ? model : 'off'}${apply ? ', WRITING' : ', dry run'}`);
  if (learning) {
    await learnPages(docs, { files, store: handouts, matcher, agree: has('--papers') });
    process.exit(0);
  }

  const askModel = useModel ? (q) => ask(model, q) : null;
  const store = openStore(opt('--answers', path.join(__dirname, 'enrich-answers.jsonl')), { fresh: has('--fresh') });
  const d = {
    files, matcher, model, store, ask: askModel, always: has('--always-model'),
    topics: loadTopics(handouts.values(), store.values(), matcher), titleOf: (c) => TITLES[c],
  };
  const undoLog = opt('--undo-log', path.join(__dirname, `enrich-undo-${today}.jsonl`));
  const reviewFile = opt('--review', path.join(__dirname, `enrich-review-${today}.csv`));
  const review = reviewer(reviewFile);
  const writer = apply ? db.bulkWriter() : null;
  writer?.onWriteError((e) => e.failedAttempts < 10);
  const del = apply && require('firebase-admin').firestore.FieldValue.delete();
  const written = { files: 0, type: 0, exam: 0, term: 0, failed: 0 };

  const write = (f, row) => {
    // A model that failed leaves the file unstamped, so the next run retries it.
    if (row.model?.error) { written.failed++; console.error(`  model failed on ${f.id}: ${row.model.error.slice(0, 120)}`); return; }
    const update = changes(f, row.proposed, row.collection);
    const before = Object.fromEntries(Object.keys(update).map((k) => [k, f[k] ?? null]));
    fs.appendFileSync(undoLog, JSON.stringify({ id: f.id, before, content_meta: f.content_meta ?? null }) + '\n');
    writer.update(db.collection('acad_drives_files').doc(f.id), stamped({
      ...Object.fromEntries(Object.entries(update).map(([k, v]) => [k, v ?? del])),
      content_meta: {
        v: ENRICH_VERSION, source: row.proposed.source, model: row.model ? model : null, kind: row.model?.kind ?? null,
        has_solutions: row.model?.has_solutions ?? null, page_course: row.course?.says ?? null,
        other_course: row.course?.verdict === 'differs' ? row.course.says : null, collection: row.collection, at: new Date().toISOString(),
      },
    })).catch((e) => { written.failed++; written.files--; console.error(`  write failed on ${f.id}: ${e.message}`); });
    written.files++;
    if (update.resource_type) written.type++;
    if (update.exam) written.exam++;
    if (update.acad_year || update.semester) written.term++;
  };

  const rows = [];
  let toReview = 0;
  const listed = (row, why, says, via) => { toReview++; review([why, row.own.join(' / '), says, via, row.drive, row.path, row.id]); };
  const { needsFile, read } = reader(d);
  written.failed += await forEachFile(docs, files, needsFile, async (f, local) => {
    const row = await read(f, local);
    rows.push(row);
    printRow(row);
    if (row.course && row.course.verdict !== 'agrees') listed(row, row.course.verdict, row.course.says, row.course.via);
    if (writer) write(f, row);
  });
  if (writer) await writer.close();
  await suggest(rows, docs, { ...d, ask: has('--pick') ? askModel : null });
  for (const row of rows) if (row.suggest) listed(row, 'unsorted', row.suggest.codes.join(' | '), row.suggest.via);

  if (opt('--out')) fs.writeFileSync(opt('--out'), rows.map((r) => JSON.stringify(r)).join('\n') + '\n');
  printSummary(rows);
  if (toReview) console.error(`To review: ${reviewFile}`);
  if (!keep) fs.rmSync(cache, { recursive: true, force: true });
  if (apply) console.error(`Failed ${written.failed} (rerun to retry). Wrote ${written.files} files (${written.type} new type, ${written.exam} exam, ${written.term} term). Undo log: ${undoLog}. Run build-index to publish.`);
  if (db) process.exit(0);
}

if (require.main === module) main().catch((e) => { console.error(e); process.exit(1); });
module.exports = { forEachFile, learnPages, pickPapers };

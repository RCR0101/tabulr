#!/usr/bin/env node
// Reads what every file in Acad Drives says, once, into enrich-library.jsonl (local, gitignored),
// and lists files that carry students' details. Only --apply changes anything online.
//
//   node -r dotenv/config library.js [--max-mb 10]   read files not read yet, smallest first; stop and rerun freely
//   node -r dotenv/config library.js --scans [--limit N]   read scans and photos the first pass found no text in
//   node -r dotenv/config library.js --words                 build each course's word list for search inside files, into enrich-words/
//   node -r dotenv/config library.js --publish [--apply]   put the word lists and file text in R2; only says what it would do without --apply
//   node library.js --hide [--apply]                 take marks and student lists out of Acad Drives; the stored files stay
//   node library.js --unhide [--apply]               put them back
//   node library.js --privacy                        write enrich-review-privacy-<date>.csv from what has been read
const fs = require('fs');
const os = require('os');
const path = require('path');
const readline = require('readline');
const { r2Get, fullText, scanText } = require('./enrich/files');
const { privacy } = require('./privacy');
const { reviewer } = require('./enrich/store');

const LIB = path.join(__dirname, 'enrich-library.jsonl');
const READABLE = /\.(pdf|docx?|rtf|odt|pptx?|ppsx?|xls[xm]?|csv|tsv|txt|md|html?)$/i;
const AT_ONCE = 24; // mostly waiting on the network

/** Calls each(entry) for every file read, a line at a time: the whole library is too big for memory. */
async function eachEntry(each, file = LIB) {
  if (!fs.existsSync(file)) return;
  for await (const line of readline.createInterface({ input: fs.createReadStream(file) })) {
    let e; try { e = JSON.parse(line); } catch { continue; } // a run stopped mid-line
    await each(e);
  }
}

async function read(maxMb) {
  const { AcadDriveMaster } = require('./acad-drive-master');
  const master = new AcadDriveMaster();
  await master.initialize();
  const snap = await master.db.collection('acad_drives_files')
    .select('name', 'path', 'driveName', 'size', 'storagePath', 'course_codes', 'resource_type', 'duplicateOf').get();
  const done = new Set();
  await eachEntry((e) => { done.add(e.id); });
  const all = snap.docs.map((d) => ({ id: d.id, ...d.data() })).filter((f) => !f.duplicateOf && !done.has(f.id));
  const docs = all.filter((f) => READABLE.test(f.name) && f.storagePath && f.size <= maxMb * 1e6).sort((a, b) => a.size - b.size);
  // Unreadable kinds are kept by name, so the privacy list can still go by that.
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'acad-library-'));
  if (fs.existsSync(LIB) && fs.statSync(LIB).size) fs.appendFileSync(LIB, '\n');
  const put = (f, text, error) => fs.appendFileSync(LIB, JSON.stringify({
    id: f.id, name: f.name, path: f.path, drive: f.driveName, codes: f.course_codes, type: f.resource_type, size: f.size, text, ...(error && { error }),
  }) + '\n');
  for (const f of all) if (!READABLE.test(f.name)) put(f, '');
  const total = docs.reduce((s, f) => s + f.size, 0);
  console.log(`${done.size} read before, ${docs.length} to read (${(total / 1e9).toFixed(1)} GB)`);
  let next = 0, n = 0, bytes = 0, failed = 0;
  const t0 = Date.now();
  await Promise.all(Array.from({ length: AT_ONCE }, async () => {
    while (next < docs.length) {
      const f = docs[next++];
      const local = path.join(tmp, f.id.replace(/\W/g, '_') + path.extname(f.name).toLowerCase());
      try {
        fs.writeFileSync(local, await r2Get(f.storagePath));
        put(f, await fullText(local));
      } catch (e) { failed++; if (failed < 20) console.log(`  skip ${f.name.slice(0, 60)}: ${e.message}`); } // unread, so the next run retries
      finally { fs.rmSync(local, { force: true }); }
      bytes += f.size;
      if (++n % 1000 === 0) console.log(`[${n}/${docs.length}] ${(bytes / 1e9).toFixed(1)} of ${(total / 1e9).toFixed(1)} GB, ${((Date.now() - t0) / 60000).toFixed(1)} min, ${failed} failed`);
    }
  }));
  fs.rmSync(tmp, { recursive: true, force: true });
  console.log(`Done: ${n - failed} read, ${failed} failed.`);
}

/** Reads scans and photos with macOS's text recogniser, adding a second line for each to the library. */
async function readScans(limit = Infinity) {
  const { AcadDriveMaster } = require('./acad-drive-master');
  const master = new AcadDriveMaster();
  await master.initialize();
  const empty = new Map(), done = new Set();
  await eachEntry((e) => {
    if (e.scan) done.add(e.id);
    else if (e.text.length < 200 && /\.(pdf|jpe?g|png)$/i.test(e.name) && e.size > 8000 && e.size <= 25e6) empty.set(e.id, { ...e, text: undefined });
  });
  const live = new Map((await master.db.collection('acad_drives_files').select('storagePath', 'duplicateOf').get()).docs
    .filter((d) => !d.data().duplicateOf).map((d) => [d.id, d.data().storagePath]));
  // Files with no course first: they gain the most.
  const unsorted = (e) => !e.codes?.length || e.codes.every((c) => /^un(classified|categorized)$/i.test(c));
  const docs = [...empty.values()].filter((e) => !done.has(e.id) && live.get(e.id))
    .sort((a, b) => unsorted(b) - unsorted(a) || (a.id < b.id ? -1 : 1)).slice(0, limit);
  console.log(`${done.size} scans read before, ${docs.length} to read (${(docs.reduce((s, e) => s + e.size, 0) / 1e9).toFixed(1)} GB)`);
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'acad-scans-'));
  fs.appendFileSync(LIB, '\n');
  let next = 0, n = 0, found = 0, failed = 0;
  const t0 = Date.now();
  await Promise.all(Array.from({ length: 6 }, async () => {
    while (next < docs.length) {
      const e = docs[next++];
      const local = path.join(tmp, e.id.replace(/\W/g, '_') + path.extname(e.name).toLowerCase());
      try {
        fs.writeFileSync(local, await r2Get(live.get(e.id)));
        const text = await scanText(local, tmp);
        if (text.length >= 200) found++;
        fs.appendFileSync(LIB, JSON.stringify({ ...e, text, scan: true }) + '\n');
      } catch (err) { failed++; if (failed < 20) console.log(`  skip ${e.id}: ${err.message.slice(0, 120)}`); }
      finally { fs.rmSync(local, { force: true }); }
      if (++n % 250 === 0) console.log(`[${n}/${docs.length}] ${found} with text, ${failed} failed, ${((Date.now() - t0) / 60000).toFixed(1)} min`);
    }
  }));
  fs.rmSync(tmp, { recursive: true, force: true });
  console.log(`Done: ${n} scans, ${found} with text, ${failed} failed, ${((Date.now() - t0) / 1000).toFixed(0)} s.`);
}

/** The words a search can find in one file. Must match AcadCourseWords in the app. */
const wordsOf = (text) => [...new Set(text.toLowerCase().match(/[a-z][a-z0-9+#]{2,23}/g) || [])];

/** { files: [id], words: { word: [gaps between file numbers] } } */
function wordList(entries) {
  const words = Object.create(null); // "constructor" is a word in Java notes
  const last = Object.create(null);
  entries.forEach(({ words: ws }, n) => {
    for (const w of ws) { (words[w] ??= []).push(n - (last[w] ?? 0)); last[w] = n; }
  });
  return { files: entries.map((e) => e.id), words };
}

/** Ids of the files students can see: not hidden, not a copy. */
const liveIds = async (master) => new Set((await master.db.collection('acad_drives_files').select('duplicateOf').get()).docs.filter((d) => !d.data().duplicateOf).map((d) => d.id));

async function buildWords() {
  const { AcadDriveMaster } = require('./acad-drive-master');
  const master = new AcadDriveMaster();
  await master.initialize();
  const out = path.join(__dirname, 'enrich-words');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'acad-words-'));
  fs.rmSync(out, { recursive: true, force: true });
  fs.mkdirSync(out);
  const live = await liveIds(master);
  const codes = new Map(); // code -> temp file
  let kept = 0, privateFiles = 0;
  await eachEntry((e) => {
    if (e.text.length < 40 || !live.has(e.id)) return;
    if (privacy(e.name, e.text)) { privateFiles++; return; } // never findable by a student's name or id
    const line = JSON.stringify({ id: e.id, words: wordsOf(e.text) }) + '\n';
    // Cross-listed codes too, as the file lists do.
    for (const code of e.codes?.length ? master.matcher.expand(e.codes) : []) {
      if (!codes.has(code)) codes.set(code, path.join(tmp, `${codes.size}`));
      fs.appendFileSync(codes.get(code), line);
    }
    kept++;
  });
  let bytes = 0, biggest = [0, ''];
  for (const [code, file] of codes) {
    const body = JSON.stringify(wordList(fs.readFileSync(file, 'utf8').trim().split('\n').map((l) => JSON.parse(l))));
    fs.writeFileSync(path.join(out, path.basename(AcadDriveMaster.shardKey(code))), body);
    bytes += body.length;
    if (body.length > biggest[0]) biggest = [body.length, code];
  }
  fs.rmSync(tmp, { recursive: true, force: true });
  console.log(`${codes.size} courses, ${kept} files, ${(bytes / 1e6).toFixed(1)} MB in ${out}; biggest ${biggest[1]} ${(biggest[0] / 1e6).toFixed(1)} MB. Left out ${privateFiles} files that look private.`);
}

// Books are whole textbooks; the rest is what students study from.
const TEXT_TYPES = new Set(['pyq', 'solutions', 'assignments', 'handout', 'notes', 'lectures']);

/** The app reads tabulr_meta/acad-drives/words/, the AI server tabulr_meta/acad-drives/text/. */
async function publish(apply) {
  const { AcadDriveMaster } = require('./acad-drive-master');
  const { PutObjectCommand } = require('@aws-sdk/client-s3');
  const master = new AcadDriveMaster();
  await master.initialize();
  if (apply) await master.initializeR2();
  // Files hidden or removed since they were read stay out.
  const live = await liveIds(master);
  const put = (Key, Body, ContentType) => apply && master.s3.send(new PutObjectCommand({
    Bucket: master.config.r2.bucketName, Key, Body, ContentType, CacheControl: 'public, max-age=86400',
  }));
  const dir = path.join(__dirname, 'enrich-words');
  const lists = fs.existsSync(dir) ? fs.readdirSync(dir) : [];
  if (!lists.length) throw new Error('Run --words first.');
  let texts = 0, bytes = 0, skipped = 0;
  const busy = new Set();
  await eachEntry(async (e) => {
    if (!TEXT_TYPES.has(e.type) || e.text.length < 200 || !live.has(e.id)) return;
    if (privacy(e.name, e.text)) { skipped++; return; }
    texts++; bytes += Buffer.byteLength(e.text);
    if (!apply) return;
    const p = put(`tabulr_meta/acad-drives/text/${e.id}.txt`, e.text, 'text/plain; charset=utf-8').finally(() => busy.delete(p));
    busy.add(p);
    if (busy.size >= AT_ONCE) await Promise.race(busy);
  });
  await Promise.all(busy);
  for (const f of lists) await put(`tabulr_meta/acad-drives/words/${f}`, fs.readFileSync(path.join(dir, f)), 'application/json');
  console.log(`${apply ? 'Uploaded' : 'Would upload'} ${lists.length} word lists and the text of ${texts} files (${(bytes / 1e6).toFixed(0)} MB). Left out ${skipped} that look private.`);
}

async function list() {
  const file = path.join(__dirname, `enrich-review-privacy-${new Date().toISOString().slice(0, 10)}.csv`);
  fs.rmSync(file, { force: true });
  const out = reviewer(file, 'why,detail,filed_under,type,drive,path,id');
  const rows = [];
  const count = {};
  await eachEntry((e) => {
    const r = privacy(e.name, e.text);
    if (!r) return;
    rows.push({ e, r });
    count[r.why] = (count[r.why] || 0) + 1;
  });
  const order = ['marks', 'private', 'students', 'contacts', 'name', 'seating'];
  rows.sort((a, b) => order.indexOf(a.r.why) - order.indexOf(b.r.why) || b.r.ids - a.r.ids);
  for (const { e, r } of rows) out([r.why, r.detail, (e.codes || [])[0], e.type, e.drive, e.path, e.id]);
  console.log(`${rows.length} files to look at:`, count, rows.length ? file : '');
}

/** Takes marks, student lists and private papers (IDs, bank, medical) out of Acad Drives. The index build and the sync both skip a file with
 *  duplicateOf set, and neither deletes what is stored for it. */
async function hide(apply, undo) {
  const { AcadDriveMaster } = require('./acad-drive-master');
  const master = new AcadDriveMaster();
  await master.initializeFirebase();
  const col = master.db.collection('acad_drives_files');
  const { FieldValue } = require('firebase-admin').firestore;
  const found = new Set();
  if (!undo) await eachEntry((e) => { if (['marks', 'name', 'students', 'private'].includes(privacy(e.name, e.text)?.why)) found.add(e.id); });
  const docs = (await col.select('duplicateOf').get()).docs
    .filter((d) => (undo ? d.data().duplicateOf === 'private' : found.has(d.id) && !d.data().duplicateOf));
  for (let i = 0; apply && i < docs.length; i += 450) {
    const batch = master.db.batch();
    for (const d of docs.slice(i, i + 450)) batch.update(d.ref, { duplicateOf: undo ? FieldValue.delete() : 'private' });
    await batch.commit();
  }
  console.log(`${apply ? '' : 'Would have '}${undo ? 'put back' : 'hidden'} ${docs.length} files. Then: node acad-drive-master.js build-index --apply`);
}

if (require.main === module) {
  const args = process.argv.slice(2);
  (args.includes('--hide') || args.includes('--unhide') ? hide(args.includes('--apply'), args.includes('--unhide')) : args.includes('--privacy') ? list() : args.includes('--publish') ? publish(args.includes('--apply')) : args.includes('--words') ? buildWords() : args.includes('--scans') ? readScans(args.includes('--limit') ? +args[args.indexOf('--limit') + 1] : undefined) : read(args.includes('--max-mb') ? +args[args.indexOf('--max-mb') + 1] : 10))
    .then(() => process.exit(0), (e) => { console.error(e); process.exit(1); });
}
module.exports = { eachEntry, LIB, wordsOf, wordList };

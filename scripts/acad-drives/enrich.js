#!/usr/bin/env node
// Reads page one of past papers and solutions and fills in the exam, the term
// and what the file really is, which file names don't give.
//
//   node enrich.js CS_F211 [--model inkling-2-mini] [--no-model] [--always-model] [--out f.jsonl]
//     reads the course's R2 shard; prints proposals, writes nothing.
//   node -r dotenv/config enrich.js CS_F211|--all --firestore [--apply] [--redo] [--undo-log f.jsonl]
//     reads acad_drives_files; with --apply writes the values that change,
//     stamps content_meta (so a rerun skips done files and reclassify keeps
//     them) and appends each file's old values to the undo log.
//   node -r dotenv/config enrich.js --undo f.jsonl   puts back what a run changed.
// --always-model asks the model about every file, to measure it on its own;
// --labels f.json keeps to the files a hand-label set covers.
//
// Patterns read the standard BITS header first; the local model (Ollama,
// vision) runs only when they can't, which also covers scans and photos.
// Needs: pdftotext/pdftoppm (poppler), markitdown, textutil (macOS), Ollama.
const fs = require('fs');
const path = require('path');
const { execFileSync } = require('child_process');

// The bucket's public URL is off (workers/acad-drives serves the app), so
// read it with the crawler's R2 keys from the same .env.
let s3;
async function r2Get(key) {
  const { S3Client, GetObjectCommand } = require('@aws-sdk/client-s3');
  s3 ??= new S3Client({
    endpoint: process.env.CLOUDFLARE_R2_ENDPOINT, region: 'auto',
    credentials: { accessKeyId: process.env.CLOUDFLARE_R2_ACCESS_KEY_ID, secretAccessKey: process.env.CLOUDFLARE_R2_SECRET_ACCESS_KEY },
  });
  const res = await s3.send(new GetObjectCommand({ Bucket: process.env.CLOUDFLARE_R2_BUCKET_NAME || 'tabulr-drives', Key: key }),
    { abortSignal: AbortSignal.timeout(120000) });
  return Buffer.from(await res.Body.transformToByteArray());
}
const OLLAMA = process.env.OLLAMA_HOST || 'http://127.0.0.1:11434';
// Speed knobs. 80 dpi scored the same as 110 on the CS F211 labels with images 40% faster; cropping to the header lost papers, and less text saved nothing.
const TEXT_CHARS = +(process.env.ENRICH_TEXT_CHARS || 3000);
const NUM_CTX = +(process.env.ENRICH_CTX || 8192);
const DPI = +(process.env.ENRICH_DPI || 80);
const CROP = +(process.env.ENRICH_CROP || 1);
const DOC = /\.(pdf|docx?|pptx?|jpe?g|png)$/i;

const EXAMS = [
  ['midsem', /mid[\s-]*(semester|sem|term)/i],
  ['compre', /compre(hensive)?|end[\s-]*sem(ester)?/i],
  ['quiz', /\bquiz/i],
  ['test', /\btest(?![a-z])/i], // "Test1", "Test-II"
];

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/** The term an exam on this date belongs to: Jan–May is Sem 2 of the year
 * before's academic year, Jun–Jul the summer term, Aug–Dec Sem 1. */
function termFromDate(month, year) {
  if (!month || !year) return {};
  if (month <= 5) return { acad_year: year - 1, semester: 2 };
  if (month <= 7) return { acad_year: year - 1, semester: 'summer' };
  return { acad_year: year, semester: 1 };
}

/** The first date printed in the text: "Date: 10.05.2023", "22nd Oct 2021",
 * "JUNE 2020". A bare "2/2/2021" is left alone: on printed web forms it is the
 * day someone printed the page, not the exam. */
function dateIn(text) {
  const num = text.match(/\b(?:date|dt)\b\s*[:.-]?\s*(\d{1,2})\s*[./-]\s*(\d{1,2})\s*[./-]\s*(20\d\d)(?!\d)/i);
  const named = text.match(/(?:(\d{1,2})(?:st|nd|rd|th)?\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+(20\d\d)\b/i);
  const pick = [num && { at: num.index, month: Number(num[2]), year: Number(num[3]) },
    named && { at: named.index, month: MONTHS.indexOf(named[2].toLowerCase()) + 1, year: Number(named[3]) }]
    .filter((d) => d && d.month >= 1 && d.month <= 12).sort((a, b) => a.at - b.at)[0];
  return pick ? { month: pick.month, year: pick.year } : null;
}

/** Fields the standard BITS header states; any of them may be missing. */
function fromHeader(text) {
  const head = text.slice(0, 1500);
  const out = {};
  const sem = head.match(/(first|second|1st|2nd|I{1,2})\s+sem(?:ester)?\.?[,\s]*(?:of\s+)?(20\d\d)\s*[-–/]\s*(\d{2,4})/i)
    || head.match(/(summer)\s+term[,\s]*(20\d\d)\s*[-–/]\s*(\d{2,4})/i);
  if (sem) {
    const first = /^(first|1st|I)$/i.test(sem[1]);
    const start = Number(sem[2]);
    // Dated as printed: academic year (its start) + semester.
    out.acad_year = start;
    out.semester = /summer/i.test(sem[1]) ? 'summer' : first ? 1 : 2;
  } else {
    // No term line: the exam's date says which term it was.
    const d = dateIn(head);
    if (d) Object.assign(out, termFromDate(d.month, d.year), { from_date: true });
  }
  // The exam named first on the page is the title; later ones are instructions.
  let at = Infinity;
  for (const [exam, re] of EXAMS) {
    const m = head.match(re);
    if (m && m.index < at) { at = m.index; out.exam = exam; }
  }
  return out;
}

/** Page one as text, or '' when it has no text layer (a scan or a photo). */
function pageOneText(file) {
  const ext = path.extname(file).toLowerCase();
  try {
    if (ext === '.pdf') return execFileSync('pdftotext', ['-f', '1', '-l', '1', '-layout', file, '-'], { encoding: 'utf8' });
    // textutil (macOS) reads both Word formats; markitdown needs extras for them.
    if (ext === '.doc' || ext === '.docx') return execFileSync('textutil', ['-convert', 'txt', '-stdout', file], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).slice(0, 4000);
    // A .pptx is a zip: slide one's text is in ppt/slides/slide1.xml.
    if (ext === '.pptx') return execFileSync('unzip', ['-p', file, 'ppt/slides/slide1.xml'], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).replace(/<a:p>/g, '\n').replace(/<[^>]+>/g, ' ').replace(/[ \t]+/g, ' ').slice(0, 4000);
    if (ext === '.ppt') return execFileSync('markitdown', [file], { encoding: 'utf8', timeout: 60000, stdio: ['ignore', 'pipe', 'ignore'] }).slice(0, 4000);
  } catch { /* unreadable: fall through to the image path */ }
  return '';
}

/** Page one as a PNG (base64) for the vision model. */
function pageOneImage(file, tmp) {
  const ext = path.extname(file).toLowerCase();
  if (/\.(jpe?g|png)$/.test(ext)) return fs.readFileSync(file).toString('base64');
  if (ext !== '.pdf') return null;
  const stem = path.join(tmp, path.basename(file, ext));
  try {
    // ENRICH_CROP keeps the top fraction of the page (the header), so the model reads fewer image tokens.
    const crop = CROP < 1 ? ['-H', String(Math.round(11.7 * DPI * CROP))] : [];
    execFileSync('pdftoppm', ['-f', '1', '-l', '1', '-r', String(DPI), ...crop, '-png', '-singlefile', file, stem]);
    return fs.readFileSync(`${stem}.png`).toString('base64');
  } catch { return null; }
}

// What the page is, and the app type it becomes.
const KIND_TYPES = {
  question_paper: 'pyq', solution_key: 'solutions', notes: 'notes', slides: 'lectures',
  tutorial_or_practice: 'assignments', marks_or_admin: 'other', other: 'other',
};
const ENRICH_VERSION = 2;
// Bulletin titles, for the "filed under" context when a doc carries none.
const TITLES = Object.fromEntries(JSON.parse(fs.readFileSync(path.join(__dirname, 'bulletin-titles.json'), 'utf8')).map(([t, c]) => [c, t]));

const SCHEMA = {
  type: 'object',
  properties: {
    kind: { type: 'string', enum: Object.keys(KIND_TYPES) },
    exam: { type: 'string', enum: ['midsem', 'compre', 'quiz', 'test', 'lab_exam', 'unknown'] },
    academic_year: { type: 'string', description: 'like 2022-23, or empty' },
    semester: { type: 'string', enum: ['1', '2', 'summer', 'unknown'] },
    has_solutions: { type: 'boolean' },
    exam_date: { type: 'string', description: 'the exam date as printed, or empty' },
    course_on_page: { type: 'string', description: 'course code or title printed on the page, or empty' },
    other_course: { type: 'boolean' },
    exam_from: { type: 'string', enum: ['page', 'name', 'none'] },
    term_from: { type: 'string', enum: ['page', 'name', 'none'] },
  },
  required: ['kind', 'exam', 'academic_year', 'semester', 'has_solutions', 'exam_date', 'course_on_page', 'other_course', 'exam_from', 'term_from'],
};

const PROMPT = `This is page one of a file shared by BITS Pilani students as a past exam paper.
Answer from what the page shows, not from the file name.
- kind: question_paper or solution_key only if the page itself shows an exam: an exam title (Mid-Semester, Comprehensive, Quiz, Test), marks, a duration, or instructions to candidates (solution_key when answers are written in). Otherwise: notes (handwritten or typed notes), slides (lecture slides or photos of them), tutorial_or_practice (tutorial, practice or lab sheets, homework, a blackboard photo of a problem), marks_or_admin (marks lists, grade statistics, seating plans, notices), or other.
- exam: midsem (Mid-Semester Test), compre (Comprehensive Examination), quiz, test, lab_exam, or unknown.
- academic_year: as printed, e.g. "2022-23"; empty if not shown.
- semester: 1 for First Semester, 2 for Second Semester, summer, or unknown.
- has_solutions: true if answers or worked solutions are written in.
- exam_date: the exam date as printed (e.g. "10.05.2023"), or empty. Not a date printed by a browser at the top of a web page.
- course_on_page: the course code or title printed on the page, or empty.
- other_course: true only if the page clearly names a different course than the one below (another code or subject, or another university's course).
- exam_from / term_from: "page" if you read it on the page, "name" if only the file name or folders gave it, "none" if neither.

Context (from where a student filed the file; it is often wrong, and the page wins when they disagree):`;

async function askModel(model, text, image, context = '') {
  const prompt = `${PROMPT}\n${context || '(none)'}`;
  const content = text ? `${prompt}\n\nPage one:\n${text.slice(0, TEXT_CHARS)}` : prompt;
  const res = await fetch(`${OLLAMA}/api/chat`, {
    method: 'POST',
    body: JSON.stringify({
      model, stream: false, think: false, format: SCHEMA,
      options: { temperature: 0, num_ctx: NUM_CTX },
      keep_alive: '10m',
      messages: [{ role: 'user', content, ...(image && !text ? { images: [image] } : {}) }],
    }),
  });
  if (!res.ok) throw new Error(`ollama ${res.status}: ${await res.text()}`);
  return JSON.parse((await res.json()).message.content);
}

/** Whether the course printed on a page is another course than the file's
 * own codes. Decided here, not by the model, which flags its own course's
 * short forms ("DSA") and cross-listed codes ("MAC F242") as other courses. */
function otherCourse(onPage, codes) {
  const text = String(onPage || '').toUpperCase().trim();
  if (!text || text === 'TRUE') return null;
  const own = new Set(codes.map((c) => c.toUpperCase()));
  const bits = [...text.matchAll(/\b([A-Z]{2,5})\s?([FCGU]\d{3})\b/g)].map((m) => `${m[1]} ${m[2]}`);
  if (bits.length) return bits.some((c) => own.has(c)) ? null : bits[0];
  if (/\b[A-Z]{2,5}\s?\d{3}\b/.test(text)) return text; // another university's code ("CPS 130")
  // A bare title or short form can't be placed reliably: not enough to call it another course.
  return null;
}

/** Model answer in the app's terms. */
function fromModel(a) {
  const out = { kind: a.kind, is_paper: a.kind === 'question_paper' || a.kind === 'solution_key', has_solutions: a.has_solutions };
  if (a.other_course) out.course_on_page = a.course_on_page || '';
  if (a.exam !== 'unknown' && a.exam_from !== 'none') out.exam = a.exam;
  // A term is taken only from the page: folders already give the path's guess.
  if (a.term_from === 'page' || a.term_from === undefined) {
    const y = String(a.academic_year).match(/(20\d\d)\s*[-–/]\s*(\d{2,4})/);
    if (y) {
      out.acad_year = Number(y[1]);
      if (a.semester !== 'unknown') out.semester = a.semester === 'summer' ? 'summer' : Number(a.semester);
    } else if (a.exam_date) {
      const d = dateIn(`Date: ${a.exam_date}`);
      if (d) Object.assign(out, termFromDate(d.month, d.year));
    }
  }
  return out;
}

/** Restores each file's old values from an undo log, newest run first. */
async function undo(file) {
  const admin = require('firebase-admin');
  admin.initializeApp({ credential: admin.credential.cert(require(process.env.SERVICE_ACCOUNT_PATH || './serviceAccountKey.json')) });
  const db = admin.firestore();
  const del = admin.firestore.FieldValue.delete();
  const lines = fs.readFileSync(file, 'utf8').trim().split('\n').map(JSON.parse).reverse();
  for (const { id, before, content_meta } of lines) {
    const back = Object.fromEntries(Object.entries(before).map(([k, v]) => [k, v ?? del]));
    await db.collection('acad_drives_files').doc(id).update({ ...back, content_meta: content_meta ?? del });
  }
  console.error(`Restored ${lines.length} files from ${file}. Run build-index to publish.`);
  process.exit(0);
}

async function main() {
  const args = process.argv.slice(2);
  if (args[0] === '--undo') return undo(args[1]);
  const shard = args.find((a) => !a.startsWith('--')) || 'CS_F211';
  const opt = (k, d) => { const i = args.indexOf(k); return i < 0 ? d : args[i + 1]; };
  const model = opt('--model', 'inkling-2-mini');
  const useModel = !args.includes('--no-model');
  const always = args.includes('--always-model');
  const out = opt('--out', null);
  const cache = opt('--cache', path.join(require('os').tmpdir(), 'acad-enrich', shard));
  fs.mkdirSync(cache, { recursive: true });

  const fromFirestore = args.includes('--firestore') || args.includes('--all');
  const apply = args.includes('--apply');
  if (apply && !fromFirestore) throw new Error('--apply needs --firestore (doc ids and resume state live there)');
  const redo = args.includes('--redo');
  const undoLog = opt('--undo-log', path.join(__dirname, `enrich-undo-${new Date().toISOString().slice(0, 10)}.jsonl`));
  const keepFiles = args.includes('--cache') || !fromFirestore;
  let db = null, writer = null;
  let files;
  if (fromFirestore) {
    const admin = require('firebase-admin');
    admin.initializeApp({ credential: admin.credential.cert(require(process.env.SERVICE_ACCOUNT_PATH || './serviceAccountKey.json')) });
    db = admin.firestore();
    writer = db.bulkWriter();
    writer.onWriteError((e) => e.failedAttempts < 10);
    const col = db.collection('acad_drives_files');
    const snap = args.includes('--all')
      ? await col.where('resource_type', 'in', ['pyq', 'solutions']).get()
      : await col.where('course_codes', 'array-contains', shard.replace(/_/g, ' ')).get();
    files = snap.docs.map((d) => ({ id: d.id, ...d.data() }))
      // A file that gave nothing last time (unreadable then) is tried again.
      .filter((f) => redo || (f.content_meta?.v ?? 0) < ENRICH_VERSION || f.content_meta?.source === 'none');
  } else {
    files = JSON.parse(await r2Get(`tabulr_meta/acad-drives/files/${shard}.json`)).files;
  }
  const labels = opt('--labels', null);
  const only = labels && new Set(Object.keys(JSON.parse(fs.readFileSync(labels, 'utf8'))));
  // A copy marked duplicateOf is hidden from students; its kept original gets read.
  const docs = files.filter((f) => ['pyq', 'solutions'].includes(f.resource_type) && DOC.test(f.name) && !f.duplicateOf && (!only || only.has(f.id)));
  console.error(`${fromFirestore ? 'Firestore' : shard}: ${docs.length} papers/solutions to read, model ${useModel ? model : 'off'}${apply ? ', WRITING' : ', dry run'}`);
  const written = { files: 0, type: 0, exam: 0, term: 0 };

  const rows = [];
  // Downloads run a few files ahead of the model, which is the slow part.
  const localOf = (f) => path.join(cache, `${f.id}${path.extname(f.name).toLowerCase()}`);
  const download = async (f) => {
    const local = localOf(f);
    if (fs.existsSync(local)) return local;
    for (let attempt = 1; ; attempt++) {
      try {
        fs.writeFileSync(local, await r2Get(f.storagePath));
        return local;
      } catch (e) { if (attempt >= 3) throw e; await new Promise((res) => setTimeout(res, 5000 * attempt)); }
    }
  };
  const AHEAD = 6;
  const pending = new Map();
  const want = (i) => { if (i < docs.length && !pending.has(i)) pending.set(i, download(docs[i]).catch((e) => e)); };
  // Copies with the same content are read once.
  const byMd5 = new Map();
  const started = Date.now();
  let failed = 0;
  for (let i = 0; i < docs.length; i++) {
    const f = docs[i];
    for (let j = i; j <= i + AHEAD; j++) if (!byMd5.has(docs[j]?.contentMd5)) want(j);
    if (i && i % 100 === 0) {
      const per = (Date.now() - started) / i;
      console.error(`[${i}/${docs.length}] ${(per / 1000).toFixed(1)} s/file, ~${((docs.length - i) * per / 3600000).toFixed(1)} h left; written ${written.files}, failed ${failed}`);
    }
    const seen = f.contentMd5 && byMd5.get(f.contentMd5);
    let local = null, text = '', hasText, header;
    if (seen) ({ hasText, header } = seen);
    else {
      want(i);
      local = await pending.get(i);
      pending.delete(i);
      if (local instanceof Error) { failed++; console.error(`  skip ${f.id} ${f.name}: ${local.message}`); continue; }
      text = pageOneText(local);
      hasText = text.replace(/\s+/g, '').length >= 150;
      header = hasText ? fromHeader(text) : {};
    }
    const t0 = Date.now();
    let model_ = seen ? (seen.model && { ...seen.model }) : null;
    // Patterns that found the exam and the term settle it; the model fills the rest.
    // A term from the exam's date only fills a gap: it can't see a COVID-delayed exam.
    const settled = header.exam && header.acad_year && header.semester && !header.from_date;
    if (!seen && useModel && (always || !settled)) {
      const image = hasText ? null : pageOneImage(local, cache);
      if (hasText || image) {
        const code = (f.course_codes?.[0] || shard.replace(/_/g, ' ')).toUpperCase();
        const title = f.courseName && f.courseName !== code ? f.courseName : TITLES[code] || '';
        const context = [`- filed under: ${code}${title ? ` (${title})` : ''}`, `- file name: ${f.name}`,
          `- folders: ${f.driveName || ''}/${(f.path || '').split('/').slice(0, -1).join('/')}`].join('\n');
        try {
          model_ = fromModel(await askModel(model, hasText ? text : '', image, context));
        } catch (e) { model_ = { error: e.message }; }
      }
    }
    if (!seen && f.contentMd5 && !model_?.error) byMd5.set(f.contentMd5, { hasText, header, model: model_ && { ...model_ } });
    // Another course is judged against this file's own codes, even for a copy.
    if (model_ && !model_.error) {
      delete model_.other_course;
      const code = (f.course_codes?.[0] || shard.replace(/_/g, ' ')).toUpperCase();
      const other = model_.course_on_page != null && otherCourse(model_.course_on_page, [code, ...(f.course_codes || [])]);
      if (other) model_.other_course = other;
    }
    const row = {
      id: f.id, name: f.name, path: f.path, drive: f.driveName,
      now: { type: f.resource_type, exam: f.exam ?? null, acad_year: f.acad_year ?? null, semester: f.semester ?? null, year: f.year ?? null },
      read: hasText ? 'text' : 'image',
      header, model: model_, ms: Date.now() - t0,
    };
    row.proposed = {
      is_paper: model_?.is_paper ?? (header.exam ? true : null),
      exam: header.exam ?? model_?.exam ?? f.exam ?? null,
      ...(() => {
        const printed = header.acad_year && !header.from_date ? header : null;
        const m = model_?.acad_year ? model_ : null;
        const t = printed || m || (header.acad_year ? header : null);
        return { acad_year: t?.acad_year ?? f.acad_year ?? null, semester: t ? t.semester ?? null : f.semester ?? null };
      })(),
      source: settled ? 'header' : model_ && !model_.error ? 'model' : header.exam || header.acad_year ? 'header' : 'none',
    };
    // A file the model says is something else moves to that type.
    const type = model_?.kind && !model_.error ? KIND_TYPES[model_.kind] : f.resource_type;
    row.proposed.type = type;
    rows.push(row);
    // Done with this file: its download and page image go.
    if (!keepFiles && local) {
      fs.rmSync(local, { force: true });
      fs.rmSync(`${path.join(cache, path.basename(local, path.extname(local)))}.png`, { force: true });
    }

    // A model that failed leaves the file unstamped, so the next run retries it.
    if (apply && model_?.error) { failed++; console.error(`  model failed on ${f.id}: ${model_.error.slice(0, 120)}`); }
    else if (apply) {
      const p = row.proposed;
      const update = {};
      const set = (k, v) => { if (v != null && v !== f[k]) update[k] = v; };
      set('resource_type', type);
      if (type === 'pyq' || type === 'solutions') {
        set('exam', p.exam); set('acad_year', p.acad_year); set('semester', p.semester);
      }
      const before = Object.fromEntries(Object.keys(update).map((k) => [k, f[k] ?? null]));
      fs.appendFileSync(undoLog, JSON.stringify({ id: f.id, before, content_meta: f.content_meta ?? null }) + '\n');
      writer.update(db.collection('acad_drives_files').doc(f.id), {
        ...update,
        content_meta: { v: ENRICH_VERSION, source: p.source, model: model_ && !model_.error ? model : null, kind: model_?.kind ?? null, has_solutions: model_?.has_solutions ?? null, other_course: model_?.other_course ?? null, at: new Date().toISOString() },
      }).catch((e) => { failed++; written.files--; console.error(`  write failed on ${f.id}: ${e.message}`); });
      written.files++;
      if (update.resource_type) written.type++;
      if (update.exam) written.exam++;
      if (update.acad_year || update.semester) written.term++;
    }
    const p = row.proposed;
    const term = p.acad_year ? `${p.acad_year}-${String((p.acad_year + 1) % 100).padStart(2, '0')}${p.semester ? ` S${p.semester}` : ''}` : '-';
    console.log(`${p.source.padEnd(6)} ${String(p.exam).padEnd(7)} ${term.padEnd(11)} paper=${p.is_paper} ${row.read} ${row.ms}ms  ${f.name}`);
  }
  if (out) fs.writeFileSync(out, rows.map((r) => JSON.stringify(r)).join('\n') + '\n');
  if (writer) await writer.close();
  if (!keepFiles) fs.rmSync(cache, { recursive: true, force: true });
  if (apply) console.error(`Failed ${failed} (rerun to retry). Wrote ${written.files} files (${written.type} new type, ${written.exam} exam, ${written.term} term). Undo log: ${undoLog}. Run build-index to publish.`);
  if (db) process.exit(0);
}

if (require.main === module) main().catch((e) => { console.error(e); process.exit(1); });
module.exports = { fromHeader, fromModel, KIND_TYPES, termFromDate, dateIn, otherCourse };

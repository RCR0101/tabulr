// Everything that talks to the local model (Ollama): prompts, answer shapes, and
// what an answer means. `ask` is passed in, so tests run it with canned answers.
const crypto = require('crypto');
const { dateIn, termFromDate, readable } = require('./page-rules');

const OLLAMA = process.env.OLLAMA_HOST || 'http://127.0.0.1:11434';
const TEXT_CHARS = +(process.env.ENRICH_TEXT_CHARS || 3000); // less text saved no time
const NUM_CTX = +(process.env.ENRICH_CTX || 8192);

// What the page is, and the app type it becomes.
const KIND_TYPES = {
  question_paper: 'pyq', solution_key: 'solutions', notes: 'notes', slides: 'lectures',
  tutorial_or_practice: 'assignments', marks_or_admin: 'other', other: 'other',
};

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

const PROMPT = `This is a page of a file shared by BITS Pilani students among their course material.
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

const PROMPT_ID = crypto.createHash('md5').update(PROMPT + JSON.stringify(SCHEMA)).digest('hex').slice(0, 8);

/** One question to the model; the answer always fits the schema. */
async function ask(model, { prompt, schema, image }) {
  const res = await fetch(`${OLLAMA}/api/chat`, {
    method: 'POST',
    body: JSON.stringify({
      model, stream: false, think: false, format: schema,
      options: { temperature: 0, num_ctx: NUM_CTX },
      keep_alive: '10m',
      messages: [{ role: 'user', content: prompt, ...(image ? { images: [image] } : {}) }],
    }),
  });
  if (!res.ok) throw new Error(`ollama ${res.status}: ${await res.text()}`);
  return JSON.parse((await res.json()).message.content);
}

const withPage = (prompt, text) => (text ? `${prompt}\n\nPage one:\n${text.slice(0, TEXT_CHARS)}` : prompt);

/** Asks what a file is; looks again when page one gives neither exam nor term.
 * pages: { text, isPdf, textOf(n), image(n, dpi?) }. Returns every raw answer, or
 * [] when there is nothing to look at. */
async function look({ ask, header, filedAs, context, pages }) {
  const one = (text, image) => ask({ prompt: withPage(`${PROMPT}\n${context || '(none)'}`, text), schema: SCHEMA, image: text ? null : image });
  const hasText = readable(pages.text);
  const first = hasText ? null : await pages.image(1);
  if (!hasText && !first) return [];
  const answers = [await one(hasText ? pages.text : '', first)];
  // A cover page, a faint scan or a bad text layer: try page one as a (sharper) picture, then page two.
  const again = pages.isPdf ? [
    async () => ['', await pages.image(1, hasText ? undefined : 150)],
    async () => { const t = await pages.textOf(2); return readable(t) ? [t, null] : ['', await pages.image(2)]; },
  ] : [];
  for (const next of again) {
    const m = mergeLooks(answers);
    const blank = !header.exam && !header.acad_year && !m.exam && !m.acad_year
      && (m.is_paper || (m.kind === 'other' && filedAs !== 'other'));
    if (!blank) break;
    const [t, img] = await next();
    if (t || img) answers.push(await one(t, img));
  }
  return answers;
}

const PICK_PROMPT = `This is a page of a file shared by BITS Pilani students. Which one of these courses does it belong to?
Judge by the subject matter on the page. Answer "none" if no course clearly fits; a wrong course is worse than "none".`;
const TOPICS_PROMPT = 'List the subject terms on this page: headings, topics, named methods, laws and quantities. Words from the page only.';
const TOPICS_SCHEMA = { type: 'object', properties: { terms: { type: 'array', items: { type: 'string' } } }, required: ['terms'] };
const PICK_ID = crypto.createHash('md5').update(PICK_PROMPT + TOPICS_PROMPT).digest('hex').slice(0, 8);

/** The words of a page with no text layer, for finding its closest courses. */
const readTopics = async (ask, image) => (await ask({ prompt: TOPICS_PROMPT, schema: TOPICS_SCHEMA, image })).terms.join('\n');

/** The course the model picks from options ([{ code, title }]), or null for none. */
async function pick({ ask, options, text, image }) {
  const codes = options.map((o) => o.code);
  const prompt = `${PICK_PROMPT}\n${options.map((o) => `- ${o.code}: ${o.title}`).join('\n')}`;
  const schema = { type: 'object', properties: { course: { type: 'string', enum: [...codes, 'none'] } }, required: ['course'] };
  const { course } = await ask({ prompt: withPage(prompt, text), schema, image: text ? null : image });
  return codes.includes(course) ? course : null;
}

/** Model answer in the app's terms. */
function fromModel(a) {
  const out = { kind: a.kind, is_paper: a.kind === 'question_paper' || a.kind === 'solution_key', has_solutions: a.has_solutions };
  // Always kept: the model misses other courses, so code decides (courseVerdict).
  if (a.course_on_page) out.course_on_page = a.course_on_page;
  if (a.exam !== 'unknown' && a.exam_from !== 'none') out.exam = a.exam;
  // A term is taken only from the page: folders already give the path's guess.
  if (a.term_from === 'page' || a.term_from === undefined) {
    const y = String(a.academic_year).match(/(20\d\d)\s*[-–/]\s*(\d{2,4})/);
    if (y) {
      out.acad_year = Number(y[1]);
      if (a.semester !== 'unknown') out.semester = a.semester === 'summer' ? 'summer' : Number(a.semester);
    } else if (a.exam_date) {
      const d = dateIn(`Date: ${a.exam_date}`);
      if (d) Object.assign(out, termFromDate(d.month, d.year), { from_date: true });
    }
  }
  return out;
}

/** The first look's answer, with its blanks filled from later looks. */
function mergeLooks(answers) {
  const [first, ...rest] = answers.map(fromModel);
  for (const m of rest) {
    if (first.kind === 'other' && m.is_paper && m.exam) Object.assign(first, { kind: m.kind, is_paper: true, has_solutions: m.has_solutions });
    first.exam ??= m.exam;
    first.course_on_page ??= m.course_on_page;
    if (!first.acad_year && m.acad_year) Object.assign(first, { acad_year: m.acad_year, semester: m.semester, from_date: m.from_date });
  }
  return first;
}

module.exports = { KIND_TYPES, PROMPT_ID, PICK_ID, ask, look, pick, readTopics, fromModel, mergeLooks };

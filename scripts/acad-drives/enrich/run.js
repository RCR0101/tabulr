// The steps of a run, in order: read each file, then suggest courses for the
// ones that name none. Files, model and storage are passed in, so the whole
// run is tested with none of them.
const { headerOf, readable, settles, termsOf, isCollection } = require('./page-rules');
const { PROMPT_ID, PICK_ID, look, pick, readTopics, mergeLooks } = require('./model');
const { pageCourse, courseVerdict, folderVotes } = require('./course');
const { propose } = require('./decide');
const { hideCourse, teaches } = require('./topics');

const keyOf = (f) => f.contentMd5 || f.id;
const ownCodes = (f) => (f.course_codes?.length ? f.course_codes : ['unclassified']);
const isUnsorted = (f) => ownCodes(f).every((c) => /^(unclassified|uncategorized)$/i.test(c));

/** d: { files: { open(f), texts(local), image(local, page, dpi), isPdf(local), close(local) },
 *       store, matcher, topics?, titleOf(code), ask?, model?, always? }
 * No `ask` means no model. */
function reader(d) {
  const answered = (page) => page.answers?.length && page.model === d.model && page.prompt === PROMPT_ID;
  const settled = (f, page) => settles(headerOf(page.text), page.text, f.name);
  const wantsModel = (f, page) => !!d.ask && !answered(page) && (d.always || !settled(f, page));

  const context = (f) => {
    const code = ownCodes(f)[0].toUpperCase();
    const title = f.courseName && f.courseName !== code ? f.courseName : d.titleOf(code) || '';
    return [`- filed under: ${code}${title ? ` (${title})` : ''}`, `- file name: ${f.name}`,
      `- folders: ${f.driveName || ''}/${(f.path || '').split('/').slice(0, -1).join('/')}`].join('\n');
  };

  /** Whether reading f means downloading it. */
  const needsFile = (f) => { const page = d.store.get(keyOf(f)); return !page || wantsModel(f, page); };

  /** Reads one file into a row. `local` is its download, if needsFile. */
  async function read(f, local) {
    let page = d.store.get(keyOf(f));
    let texts = null;
    if (!page) {
      texts = await d.files.texts(local);
      page = { key: keyOf(f), text: texts[0].slice(0, 4000), terms: termsOf(texts) };
      d.store.put(page);
    }
    const header = headerOf(page.text);
    const isSettled = settled(f, page);
    const t0 = Date.now();
    let m = null, error = null;
    if (wantsModel(f, page)) {
      try {
        const answers = await look({
          ask: d.ask, header, filedAs: f.resource_type, context: context(f),
          pages: { text: page.text, isPdf: d.files.isPdf(local), textOf: async (n) => (texts ??= await d.files.texts(local))[n - 1], image: (n, dpi) => d.files.image(local, n, dpi) },
        });
        if (answers.length) d.store.put(page = { ...page, model: d.model, prompt: PROMPT_ID, answers });
      } catch (e) { error = e.message; }
    }
    if (d.ask && !error && answered(page) && (d.always || !isSettled)) m = mergeLooks(page.answers);

    const text = readable(page.text) ? page.text : '';
    const course = courseVerdict(ownCodes(f), pageCourse(text, m?.course_on_page, d.matcher), m?.course_on_page, d.matcher);
    const collection = isCollection(page.terms || [], f.name);
    const row = {
      id: f.id, name: f.name, path: f.path, drive: f.driveName, own: ownCodes(f), unsorted: isUnsorted(f),
      now: { type: f.resource_type, exam: f.exam ?? null, acad_year: f.acad_year ?? null, semester: f.semester ?? null, year: f.year ?? null },
      read: text ? 'text' : 'image', header, model: error ? { error } : m, course, collection,
      looks: page.answers?.length || 0, ms: Date.now() - t0,
      proposed: propose(f, { header, m, settled: isSettled, collection }),
    };
    // Pages that print their code test the shortlist: hide the code, see where the course comes.
    if (d.topics?.size && text && course?.via === 'code on page' && !teaches(page.key)) {
      const list = d.topics.closest(hideCourse(text, d.titleOf(course.says) || '', d.matcher), { same: (a, b) => d.matcher.same(a, b) });
      row.rank = list.findIndex((o) => d.matcher.same(o.code, course.says)) + 1; // 0: not listed
      row.taught = [...d.topics.tf.keys()].some((c) => d.matcher.same(c, course.says));
    }
    return row;
  }

  return { needsFile, read };
}

/** Courses for unsorted files that name none: the folder's vote, else the
 * closest courses by topic, from which the model may pick. Sets row.suggest. */
async function suggest(rows, docs, d) {
  const byId = new Map(docs.map((f) => [f.id, f]));
  const votes = folderVotes(rows);
  for (const row of rows) {
    if (!row.unsorted || row.course) continue;
    const vote = votes.get(row.id);
    if (vote) { row.suggest = { codes: [vote.code], via: `folder: ${vote.files} of ${vote.of} files` }; continue; }
    if (!d.topics?.size) continue;
    const f = byId.get(row.id);
    let page = d.store.get(keyOf(f));
    let local = null, image = null;
    try {
      let text = readable(page.text) ? page.text : '';
      if (!text && d.ask) {
        const fresh = page.topics?.model === d.model && page.topics.prompt === PICK_ID;
        if (!fresh) {
          local = await d.files.open(f);
          image = await d.files.image(local, 1);
          if (!image) continue;
          d.store.put(page = { ...page, topics: { model: d.model, prompt: PICK_ID, text: await readTopics(d.ask, image) } });
        }
      }
      const list = d.topics.closest(text || page.topics?.text || '', { same: (a, b) => d.matcher.same(a, b) }).map((o) => o.code);
      if (!list.length) continue;
      row.suggest = { codes: list, via: 'closest topics' };
      if (!d.ask) continue;
      const key = list.join('|');
      if (page.pick?.model !== d.model || page.pick.prompt !== PICK_ID || page.pick.from !== key) {
        if (!text && !image) { local ??= await d.files.open(f); image = await d.files.image(local, 1); }
        const course = await pick({ ask: d.ask, options: list.map((code) => ({ code, title: d.titleOf(code) || '' })), text, image });
        d.store.put(page = { ...page, pick: { model: d.model, prompt: PICK_ID, from: key, course } });
      }
      row.suggest = page.pick.course ? { codes: [page.pick.course], via: `model picked from ${list.length} closest` } : null;
    } catch (e) { row.suggestError = e.message; } finally { if (local) d.files.close(local); }
  }
}

module.exports = { reader, suggest, keyOf, isUnsorted };

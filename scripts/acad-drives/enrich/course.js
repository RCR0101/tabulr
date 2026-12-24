// Which course a page names, how that compares with where the file is filed,
// and what a folder's files say together. Pure; it only ever suggests.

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

/** The course a page prints: { codes, via } or null. A code in the header
 * beats what the model read; a title counts only if it is a full course name. */
function pageCourse(text, onPage, matcher) {
  const one = (codes) => (matcher._distinct(codes).length === 1 ? codes : null);
  for (const [t, via] of [[text.slice(0, 1500), 'code on page'], [String(onPage || ''), 'code read by model']]) {
    const codes = one(matcher.codesIn(t));
    if (codes) return { codes, via };
  }
  const named = matcher.phrasesIn(String(onPage || ''), [], { initials: false })
    .filter((h) => ['title', 'bulletin', 'alias'].includes(h.source) && h.keys[0].includes(' '));
  const codes = one(named.flatMap((h) => h.codes));
  return codes && { codes, via: 'title read by model' };
}

// BITS renumbers courses: C codes became F and G, and U codes are arriving.
const era = (code) => (/ C\d/.test(code) ? 'old' : / U\d/.test(code) ? 'new' : 'current');

/** How a file's own course compares with its page: agrees, differs, renumbered
 * (codes from different numberings, so it may be the same course), unsorted (no
 * course, but the page names one), or null when the page says nothing. */
function courseVerdict(own, page, onPage, matcher) {
  const filed = own.filter((c) => !/^(unclassified|uncategorized)$/i.test(c));
  if (!page) {
    const foreign = filed.length ? otherCourse(onPage, filed) : null;
    return foreign ? { verdict: 'differs', says: foreign, via: 'code read by model' } : null;
  }
  const says = page.codes[0];
  if (!filed.length) return { verdict: 'unsorted', says, via: page.via };
  const ok = page.codes.some((c) => filed.some((o) => matcher.same(o.toUpperCase(), c)));
  if (ok) return { verdict: 'agrees', says, via: page.via };
  // Every department's project course hands out the same forms, with one department's code on them.
  const project = (c) => /\bPROJECT\b/i.test(matcher.titles.get(c.toUpperCase()) || '');
  if (project(says) && filed.some(project)) return null;
  const sameEra = filed.some((o) => era(o.toUpperCase()) === era(says));
  return { verdict: sameEra ? 'differs' : 'renumbered', says, via: page.via };
}

const folderKey = ({ drive, path }) => JSON.stringify([drive, (path || '').split('/').slice(0, -1).join('/')]);

/** Folders whose files agree on one other course: worth one pin, not many fixes. */
function folderPins(rows) {
  const by = new Map();
  for (const { drive, path: p, course } of rows) {
    if (!course || course.verdict === 'renumbered') continue;
    const key = folderKey({ drive, path: p });
    if (!by.has(key)) by.set(key, { n: 0, says: new Map() });
    const g = by.get(key);
    g.n++;
    if (course.verdict !== 'agrees') g.says.set(course.says, (g.says.get(course.says) || 0) + 1);
  }
  const out = [];
  for (const [key, { n, says }] of by) {
    const [drive, folder] = JSON.parse(key);
    const [code, k] = [...says].sort((a, b) => b[1] - a[1])[0] || [];
    if (folder && k >= 3 && k / n >= 0.8) out.push({ drive, folder, code, files: k, of: n });
  }
  return out.sort((a, b) => b.files - a.files);
}

/** Files that name no course, in a folder whose other files agree on one.
 * Returns Map(id -> { code, files, of }), for unsorted files only. */
function folderVotes(rows) {
  const by = new Map();
  for (const r of rows) {
    if (!r.path?.includes('/')) continue; // a drive's top level mixes courses
    const key = folderKey(r);
    if (!by.has(key)) by.set(key, { votes: new Map(), n: 0, silent: [] });
    const g = by.get(key);
    if (r.course) {
      if (r.course.verdict === 'renumbered') continue;
      g.n++;
      g.votes.set(r.course.says, (g.votes.get(r.course.says) || 0) + 1);
    } else if (r.unsorted) g.silent.push(r.id);
  }
  const out = new Map();
  for (const { votes, n, silent } of by.values()) {
    const [code, k] = [...votes].sort((a, b) => b[1] - a[1])[0] || [];
    if (k >= 3 && k / n >= 0.8) for (const id of silent) out.set(id, { code, files: k, of: n });
  }
  return out;
}

/** Printed codes as an answer key: how often each department's files are filed
 * under the course their page prints. Only codes read straight off the page
 * count, so the model never marks its own work. */
function gradeByDept(rows) {
  const by = new Map();
  for (const { course } of rows) {
    if (course?.via !== 'code on page' || course.verdict === 'renumbered') continue;
    const dept = course.says.split(' ')[0];
    if (!by.has(dept)) by.set(dept, { dept, right: 0, wrong: 0, unsorted: 0 });
    by.get(dept)[{ agrees: 'right', differs: 'wrong', unsorted: 'unsorted' }[course.verdict]]++;
  }
  return [...by.values()].sort((a, b) => (b.wrong + b.unsorted) - (a.wrong + a.unsorted) || a.dept.localeCompare(b.dept));
}

module.exports = { otherCourse, pageCourse, courseVerdict, folderPins, folderVotes, gradeByDept };

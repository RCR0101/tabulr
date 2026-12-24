// Finds courses the way students say them: "DBMS", "digital design", "OOP".
// A name that fits several courses becomes a question for the student.

// The Acad Drives matcher's list; add nicknames there.
import NICKNAMES from '../../../scripts/acad-drives/nicknames.json' with { type: 'json' };

import { readable } from './titles.js';

/** A tool's failure, worded for the model to act on. */
export class ToolError extends Error {}

/** Something only the student can answer; [fields] are form fields (JSON Schema). */
export class Ask extends Error {
  constructor(message, fields) { super(message); this.fields = fields; }
}

/** "cs f211", "CSF211", "cs-f211", "cs fg513" -> "CS F211" / "CS FG513"; anything else unchanged (upper-cased). */
export function normCode(raw) {
  const s = String(raw ?? '').toUpperCase().trim();
  const m = s.match(/^([A-Z]{2,5})(?:\s+[-_]?|[-_])([A-Z]{1,2})\s*[-_]?\s*(\d{3}[A-Z]?)(?:\s*(\([A-Z0-9]+\)))?$/)
    ?? s.match(/^([A-Z]{2,5})\s*[-_]?\s*([A-Z])\s*[-_]?\s*(\d{3}[A-Z]?)(?:\s*(\([A-Z0-9]+\)))?$/);
  return m ? `${m[1]} ${m[2]}${m[3]}${m[4] ? ` ${m[4]}` : ''}` : s.replace(/\s+/g, ' ');
}

export const title = (snap, code) => readable(code, snap?.titles[code]);
/** Whether [code] runs this semester. One printed with no sections doesn't, unless it is a project (Course.isProject). */
export const runsNow = (snap, code) => {
  const doc = snap.courses[code];
  return !!doc && (!!doc.sections?.length || /\b(PROJECTS?|THESIS|DISSERTATION)\b/i.test(title(snap, code) ?? ''));
};
/** A course as a student would recognise it: "Database Systems (CS F212)". */
export const label = (snap, code) => (title(snap, code) ? `${title(snap, code)} (${code})` : code);
/** [text] with every bare course code spelled out. */
export const named = (snap, text) => String(text).replace(/\b[A-Z]{2,5} [A-Z]{1,2}\d{3}[A-Z]?(?: \([A-Z0-9]+\))?(?=\s|$|[.,;:!?])/g, (c) => label(snap, c));
export const campusName = (c) => c[0].toUpperCase() + c.slice(1);

const squash = (s) => s.replace(/[^A-Z0-9]/gi, '').toUpperCase();
const words = (s) => s.toUpperCase().split(/[^A-Z0-9]+/).filter(Boolean);
const SMALL = new Set(['AND', 'OF', 'THE', 'FOR', 'IN', 'TO', 'A', 'AN', 'ON', 'WITH']);
// Without plurals, so "databases" finds Database Systems.
const bigWords = (s) => words(s).filter((w) => !SMALL.has(w)).map((w) => (w.length > 4 ? w.replace(/S$/, '') : w));
const initials = (ws) => ws.map((w) => w[0]).join('');
// Titles are cut short ("OBJECT ORIENTED PROG"), so either may begin the
// other; not below three letters, or Mathematics II would be Mathematics III.
const begins = (q, t) => q === t || (q.length >= 3 && t.startsWith(q));
const sameWord = (q, t) => begins(q, t) || (t.length >= 4 && q.startsWith(t));
const sameTitle = (a, b) => a.length > 0 && a.length === b.length && a.every((w, i) => sameWord(w, b[i]));
// "CS C341"-style codes were retired years ago.
const isCurrent = (code) => !/ C\d/.test(code);

const nicknames = new Map(Object.entries(NICKNAMES)
  .map(([k, v]) => [squash(k), Array.isArray(v) ? v.map((x) => x.course) : [v]]));

const EXACT = 0, NICKNAME = 1, TITLE = 2, CODE_PREFIX = 3, INITIALS = 4, WORDS = 5, INSIDE = 6;

/** Every course [q] could mean, as [how it matched, code]: best first, then offered, then current codes. */
export function matches(snap, q) {
  const code = normCode(q);
  const sq = squash(q);
  const qw = bigWords(q);
  const nick = nicknames.get(sq) ?? [];
  // Departments share a course under their own codes ("Digital Design").
  const nickTitles = nick.map((c) => bigWords(title(snap, c) ?? ''));
  const hits = [];
  for (const c of new Set([...Object.keys(snap.titles), ...Object.keys(snap.courses)])) {
    const t = title(snap, c) ?? '';
    const tw = bigWords(t);
    const how = c === code ? EXACT
      : nick.includes(c) || nickTitles.some((n) => sameTitle(n, tw)) ? NICKNAME
      : sameTitle(qw, tw) || (sq.length >= 4 && squash(t) === sq) ? TITLE
      : sq && squash(c).startsWith(sq) ? CODE_PREFIX
      : sq.length >= 2 && tw.length > 1 && (initials(tw) === sq || initials(words(t)) === sq) ? INITIALS
      // One word alone must really begin a title word: "microprocessors" isn't "MICRO FLUIDICS".
      : qw.length && qw.every((w) => tw.some((x) => (qw.length > 1 ? sameWord : begins)(w, x))) ? WORDS
      : qw.length && qw.every((w) => w.length >= 4 && t.toUpperCase().includes(w)) ? INSIDE : -1;
    if (how >= 0) hits.push([how, c]);
  }
  return hits.sort((a, b) => a[0] - b[0] || !snap.courses[a[1]] - !snap.courses[b[1]] || isCurrent(b[1]) - isCurrent(a[1]) || a[1].localeCompare(b[1]));
}

function editDistance(a, b) {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i]);
  for (let j = 1; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++)
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[a.length][b.length];
}

/** Closest codes to a code that wasn't found. */
export function suggest(code, codes) {
  const q = squash(code);
  return [...codes]
    .map((c) => [c, editDistance(q, squash(c)) - (squash(c).startsWith(q) ? 2 : 0)])
    .sort((a, b) => a[1] - b[1])
    .slice(0, 3)
    .filter(([, d]) => d <= 3)
    .map(([c]) => c);
}

// branchCodeToName in lib/utils/branch_constants.dart, with the department
// whose course codes each branch registers under.
const BRANCHES = {
  A1: ['Chemical', 'CHE'], A2: ['Civil', 'CE'], A3: ['Electrical and Electronics', 'EEE'], A4: ['Mechanical', 'ME'],
  A5: ['Pharma', 'PHA'], A7: ['Computer Science', 'CS'], A8: ['Electronics and Instrumentation', 'INSTR'],
  AA: ['Electronics and Communication', 'ECE'], AB: ['Manufacturing', 'MF'], AC: ['Electronics and Computer', 'ECOM'],
  AD: ['Math and Computing', 'MAC'], AJ: ['Environmental and Sustainability Engineering', null], AL: ['Pharmaceutical Engineering', null],
  B1: ['MSc Biology', 'BIO'], B2: ['MSc Chemistry', 'CHEM'], B3: ['MSc Economics', 'ECON'], B4: ['MSc Mathematics', 'MATH'],
  B5: ['MSc Physics', 'PHY'], B7: ['Semiconductors and Nanoscience', 'SNS'],
};
const BRANCH_CHOICES = Object.entries(BRANCHES).map(([code, [name]]) => ({ const: code, title: `${name} (${code})` }));
export const BRANCH_FIELDS = {
  branch: { type: 'string', title: 'Your branch', oneOf: BRANCH_CHOICES },
  branch2: {
    type: 'string', title: 'Second branch, if you are doing a dual degree', default: 'none',
    oneOf: [{ const: 'none', title: 'Not a dual degree' }, ...BRANCH_CHOICES],
  },
};

/** [own]: the campus from the student's BITS email, ready picked. */
export const campusField = (own) => ({
  type: 'string', title: 'Campus', oneOf: ['hyderabad', 'pilani', 'goa'].map((c) => ({ const: c, title: campusName(c) })), ...(own ? { default: own } : {}),
});

/** The branch in a form's [answers], both halves joined for a dual degree. */
export const answeredBranch = ({ branch, branch2 }) =>
  (branch && branch2 && branch2 !== 'none' && branch2 !== branch && !branch.includes('+') ? `${branch}+${branch2}` : branch);

/** "a7", "Computer Science" or "B4+A7" as branch codes joined by "+". */
export function parseBranch(raw) {
  return String(raw).split(/\s*(?:\+|&|,)\s*/).filter(Boolean).map((part) => {
    const q = part.trim().toUpperCase();
    const code = q.replace(/RMIT$/, '');
    if (BRANCHES[code]) return code;
    const named = Object.entries(BRANCHES).filter(([, [name]]) => name.toUpperCase() === q || name.toUpperCase() === `MSC ${q}`);
    if (named.length === 1) return named[0][0];
    throw new ToolError(`No branch "${part}". Branches: ${Object.entries(BRANCHES).map(([c, [name]]) => `${c} ${name}`).join(', ')}.`);
  }).join('+');
}

/** What was settled by the student's branch, to tell them; kept off the JSON. */
export const SETTLED = Symbol('settled');
const department = (code) => code.split(' ')[0];

const answerKey = (raw) => `course_${squash(raw)}`;

/**
 * The code [raw] means, by code or by name. When several fit, the student's
 * choice in [answers]; without one, adds the question to [fields] and returns
 * null. [offered] refuses courses not running this semester.
 */
export function resolveCourse(snap, raw, answers, fields, { offered = true } = {}) {
  // "Database Systems (CS F212)" is how the tools' own answers name a course.
  const code = normCode(String(raw ?? '').match(/\(([A-Z]{2,5} [A-Z]{1,2}\d{3}\w*(?: \([A-Z0-9]+\))?)\)\s*$/)?.[1] ?? raw);
  const at = `at ${campusName(snap.campus)}`;
  if (snap.courses[code] || (!offered && title(snap, code))) return code;
  const hits = matches(snap, String(raw ?? '')).filter(([how]) => how !== CODE_PREFIX && how !== INSIDE);
  if (!hits.length) {
    const near = suggest(code, Object.keys(snap.courses));
    throw new ToolError(`No course ${code} ${at}.${near.length ? ` Did you mean ${near.map((c) => label(snap, c)).join(' or ')}?` : ' Use search_courses with words from its title.'}`);
  }
  const best = hits.filter(([how]) => how === hits[0][0]).map(([, c]) => c);
  let fit = best.filter((c) => snap.courses[c]);
  if (!fit.length) {
    if (offered) {
      const meant = nicknames.get(squash(String(raw)))?.find((c) => best.includes(c)) ?? best[0];
      const near = [...new Set([...hits, ...matches(snap, title(snap, meant) ?? '')].filter(([how]) => how !== CODE_PREFIX).map(([, c]) => c))]
        .filter((c) => snap.courses[c]).slice(0, 5);
      throw new ToolError(`${label(snap, meant)} is not offered ${at} this semester.${near.length ? ` Similar ones that are: ${near.map((c) => label(snap, c)).join(', ')}.` : ''}`);
    }
    const current = best.filter(isCurrent);
    // None runs now, so a nickname means the course it was coined for: "DSA"
    // is CS F211, whatever other departments have called the same thing.
    const coined = (nicknames.get(squash(String(raw))) ?? []).filter((c) => best.includes(c));
    fit = coined.length ? coined : current.length ? current : best;
  }
  if (fit.length === 1) return fit[0];
  const key = answerKey(raw);
  if (fit.includes(answers[key])) return answers[key];
  if (answers.branch) {
    const mine = fit.filter((c) => answers.branch.split('+').some((b) => BRANCHES[b]?.[1] === department(c)));
    if (mine.length === 1) {
      (answers[SETTLED] ??= {})[raw] = label(snap, mine[0]);
      return mine[0];
    }
  } else if (new Set(fit.map(department)).size > 1 && fit.some((c) => Object.values(BRANCHES).some(([, d]) => d === department(c)))) {
    // Knowing the branch settles this one and every one after it.
    Object.assign(fields, BRANCH_FIELDS);
    return null;
  }
  if (fit.length > 30) throw new ToolError(`"${raw}" fits ${fit.length} courses ${at}. Ask the student for more of its name, or their department.`);
  fields[key] = {
    type: 'string', title: `Which "${raw}" do you mean?`,
    oneOf: fit.map((c) => ({ const: c, title: label(snap, c) })),
  };
  return null;
}

/** [resolveCourse] for each of [raws], asking about all the unclear ones at once. */
export function resolveCourses(snap, raws, answers = {}, options) {
  const fields = {};
  const codes = raws.map((r) => resolveCourse(snap, r, answers, fields, options));
  if (Object.keys(fields).length) throw new Ask(`${campusName(snap.campus)} runs more than one course by that name.`, fields);
  return codes;
}

/**
 * [row] for each of [raws], so one call can cover a whole semester's courses.
 * A name that finds nothing reports that in its own row.
 */
export function eachCourse(snap, raws, answers = {}, options, row) {
  const fields = {};
  const found = raws.map((raw) => {
    try {
      return { code: resolveCourse(snap, raw, answers, fields, options) };
    } catch (e) {
      if (!(e instanceof ToolError) || raws.length === 1) throw e;
      return { asked_for: raw, error: e.message };
    }
  });
  if (Object.keys(fields).length) throw new Ask(`${campusName(snap.campus)} runs more than one course by that name.`, fields);
  return { courses: found.map((f) => (f.error ? f : row(f.code))) };
}

/** [ask] as an ordinary result, for an assistant that can't show the student a form. */
export const askAsText = (ask) => ({
  question_for_student: ask.message,
  // Fields with a default are extras that only a form has room for.
  questions: Object.values(ask.fields).filter((f) => f.default === undefined).map((f) => ({ ask: f.title, ...(f.oneOf ? { options: f.oneOf.map((o) => o.title) } : {}) })),
  next: 'Put this to the student, with your own question or choice UI if you have one. Do not choose for them. Then call this tool again with the answer: for a course its code in brackets, for a branch the branch argument (both halves of a dual degree, like "B4+A7"), and without a course they chose to drop.',
});

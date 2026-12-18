// The MCP tools: pure functions over the campus snapshot, the reference
// snapshot and Acad Drives shards, so they test without Cloudflare.
// Every answer is compact JSON; every error says what to try next.

import { CAMPUSES } from './snapshot.js';

const HOURS = { 1: '8AM', 2: '9AM', 3: '10AM', 4: '11AM', 5: '12PM', 6: '1PM', 7: '2PM', 8: '3PM', 9: '4PM', 10: '5PM', 11: '6PM', 12: '7PM' };
const DAYS = ['M', 'T', 'W', 'Th', 'F', 'S'];
// ExamSlotConstants.campusTimeSlotNames in lib/constants/app_constants.dart.
const EXAM_SLOTS = {
  pilani: { FN: '8:00AM-11:00AM', AN: '3:00PM-6:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
  goa: { FN: '10:00AM-1:00PM', AN: '2:00PM-5:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
  hyderabad: { FN: '9:30AM-12:30PM', AN: '2:00PM-5:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
};

/** A tool's failure, worded for the model to act on. */
export class ToolError extends Error {}

/**
 * [args] checked against a tool's inputSchema, with unknown fields dropped.
 * Lengths are capped because the fuzzy match is quadratic in its input.
 */
export function validate(schema, args) {
  if (args === null || typeof args !== 'object' || Array.isArray(args)) throw new ToolError('arguments must be an object.');
  const out = {};
  for (const [name, p] of Object.entries(schema.properties)) {
    const v = Object.hasOwn(args, name) ? args[name] : undefined;
    if (v === undefined || v === null) {
      if (schema.required?.includes(name)) throw new ToolError(`${name} is required: ${p.description ?? p.type}`);
      continue;
    }
    out[name] = checkValue(name, p, v);
  }
  return out;
}

function checkValue(name, p, v) {
  switch (p.type) {
    case 'string':
      if (typeof v !== 'string') throw new ToolError(`${name} must be text.`);
      if (v.length > 100) throw new ToolError(`${name} is too long; keep it under 100 characters.`);
      if (p.enum && !p.enum.includes(v)) throw new ToolError(`${name} must be one of ${p.enum.join(', ')}.`);
      return v;
    case 'integer':
      if (!Number.isInteger(v) || v < p.minimum || v > p.maximum) throw new ToolError(`${name} must be a whole number from ${p.minimum} to ${p.maximum}.`);
      return v;
    case 'boolean':
      if (typeof v !== 'boolean') throw new ToolError(`${name} must be true or false.`);
      return v;
    case 'array':
      if (!Array.isArray(v)) throw new ToolError(`${name} must be a list.`);
      if (v.length > p.maxItems) throw new ToolError(`${name} takes at most ${p.maxItems} items.`);
      return v.map((x) => checkValue(`each item of ${name}`, p.items, x));
    default:
      throw new Error(`No check for ${p.type}`);
  }
}

/** "cs f211", "CSF211", "cs-f211" -> "CS F211"; anything else unchanged (upper-cased). */
export function normCode(raw) {
  const s = String(raw ?? '').toUpperCase().trim();
  const m = s.match(/^([A-Z]{2,5})\s*[-_]?\s*([A-Z])\s*[-_]?\s*(\d{3})$/);
  return m ? `${m[1]} ${m[2]}${m[3]}` : s.replace(/\s+/g, ' ');
}

const squash = (s) => s.replace(/[^A-Z0-9]/gi, '').toUpperCase();
function editDistance(a, b) {
  const d = Array.from({ length: a.length + 1 }, (_, i) => [i]);
  for (let j = 1; j <= b.length; j++) d[0][j] = j;
  for (let i = 1; i <= a.length; i++) for (let j = 1; j <= b.length; j++)
    d[i][j] = Math.min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
  return d[a.length][b.length];
}

/** Closest codes to a code that wasn't found. */
function suggest(code, codes) {
  const q = squash(code);
  return [...codes]
    .map((c) => [c, editDistance(q, squash(c)) - (squash(c).startsWith(q) ? 2 : 0)])
    .sort((a, b) => a[1] - b[1])
    .slice(0, 3)
    .filter(([, d]) => d <= 3)
    .map(([c]) => c);
}

function title(snap, code) { return snap.titles[code] ?? null; }

function offeredCourse(snap, raw) {
  const code = normCode(raw);
  const doc = snap.courses[code];
  if (doc) return { code, doc };
  const near = suggest(code, Object.keys(snap.courses));
  const known = title(snap, code);
  throw new ToolError(
    known
      ? `${code} (${known}) is not offered at ${snap.campus} this semester.${near.length ? ` Offered codes near it: ${near.join(', ')}.` : ''}`
      : `No course ${code} at ${snap.campus}.${near.length ? ` Did you mean ${near.map((c) => `${c} (${title(snap, c) ?? '?'})`).join(' or ')}?` : ' Use search_courses to find the code.'}`,
  );
}

const typeOf = (s) => String(s.type).replace('SectionType.', '');
const times = (s) => (s.schedule || []).map((e) =>
  `${(e.days || []).map((d) => String(d).replace('DayOfWeek.', '')).join('')} ${(e.hours || []).map((h) => HOURS[h] ?? h).join(',')}`);
function examText(e, campus) {
  if (!e?.date) return null;
  const slot = String(e.timeSlot).replace('TimeSlot.', '');
  return `${String(e.date).slice(0, 10)} ${EXAM_SLOTS[campus]?.[slot] ?? slot}`;
}

export function campusFor(args, props) {
  const c = String(args.campus ?? props.campus ?? '').toLowerCase();
  if (!CAMPUSES.includes(c)) throw new ToolError(`campus must be one of ${CAMPUSES.join(', ')}.`);
  return c;
}

// --- Tools ---

export function searchCourses(snap, { query }) {
  const q = String(query ?? '').trim();
  if (q.length < 2) throw new ToolError('query needs at least 2 characters: a code like "CS F211" or words from the title like "data structures".');
  const code = normCode(q);
  const sq = squash(q);
  const words = q.toUpperCase().split(/\s+/).filter(Boolean);
  const codes = new Set([...Object.keys(snap.titles), ...Object.keys(snap.courses)]);
  const hits = [];
  for (const c of codes) {
    const t = (snap.titles[c] ?? '').toUpperCase();
    const score = c === code ? 0 : squash(c).startsWith(sq) ? 1 : words.every((w) => t.includes(w)) ? 2 : -1;
    if (score >= 0) hits.push([score, !snap.courses[c], c]);
  }
  hits.sort((a, b) => a[0] - b[0] || a[1] - b[1] || a[2].localeCompare(b[2]));
  if (!hits.length) {
    const near = suggest(code, codes);
    throw new ToolError(`Nothing matches "${q}".${near.length ? ` Closest codes: ${near.join(', ')}.` : ' Try fewer title words.'}`);
  }
  return {
    campus: snap.campus,
    results: hits.slice(0, 15).map(([, , c]) => {
      const doc = snap.courses[c];
      return { code: c, title: title(snap, c), units: doc?.total_credits ?? null, offered_this_semester: !!doc };
    }),
    ...(hits.length > 15 ? { more: hits.length - 15, hint: 'Narrow the query to see the rest.' } : {}),
  };
}

export function getSections(snap, { course }) {
  const { code, doc } = offeredCourse(snap, course);
  const by = { L: [], T: [], P: [] };
  for (const s of doc.sections || []) (by[typeOf(s)] ??= []).push({ id: s.sectionId, instructor: s.instructor, room: s.room, times: times(s) });
  const need = Object.entries(by).filter(([, v]) => v.length).map(([k]) => k);
  return {
    course: code, title: title(snap, code), units: doc.total_credits,
    pick_one_each_of: need,
    lectures: by.L, tutorials: by.T, practicals: by.P,
    midsem: examText(doc.mid_sem_exam, snap.campus), compre: examText(doc.end_sem_exam, snap.campus),
  };
}

export function checkTimetable(snap, { sections }) {
  if (!Array.isArray(sections) || !sections.length) {
    throw new ToolError('sections must list picks like ["CS F211 L1", "CS F211 P2", "MATH F211 T3"]; get ids from get_sections.');
  }
  const picked = []; // {course, id, doc, section}
  for (const raw of sections) {
    const m = String(raw).trim().match(/^(.*?)[\s-]+([LTP]\d+)$/i);
    if (!m) throw new ToolError(`"${raw}" isn't a section pick; write it as course code then section id, like "CS F211 L1".`);
    const { code, doc } = offeredCourse(snap, m[1]);
    const id = m[2].toUpperCase();
    const section = (doc.sections || []).find((s) => s.sectionId === id);
    if (!section) throw new ToolError(`${code} has no section ${id}. Its sections: ${(doc.sections || []).map((s) => s.sectionId).join(', ')}.`);
    picked.push({ code, id, doc, section });
  }
  const slots = new Map();
  const clashes = [];
  for (const p of picked) for (const e of p.section.schedule || []) for (const d of e.days || []) for (const h of e.hours || []) {
    const day = String(d).replace('DayOfWeek.', '');
    const k = `${day} ${HOURS[h] ?? h}`;
    const other = slots.get(k);
    if (other && other !== `${p.code} ${p.id}`) clashes.push(`${k}: ${other} and ${p.code} ${p.id}`);
    else slots.set(k, `${p.code} ${p.id}`);
  }
  const exams = [];
  const codes = [...new Set(picked.map((p) => p.code))];
  for (const kind of ['mid_sem_exam', 'end_sem_exam']) {
    const seen = new Map();
    for (const c of codes) {
      const t = examText(snap.courses[c][kind], snap.campus);
      if (!t) continue;
      if (seen.has(t)) exams.push(`${kind === 'mid_sem_exam' ? 'Midsem' : 'Compre'} ${t}: ${seen.get(t)} and ${c}`);
      else seen.set(t, c);
    }
  }
  const missing = [];
  for (const c of codes) {
    const types = new Set((snap.courses[c].sections || []).map(typeOf));
    const have = new Set(picked.filter((p) => p.code === c).map((p) => typeOf(p.section)));
    for (const t of types) if (!have.has(t)) missing.push(`${c} needs a ${{ L: 'lecture', T: 'tutorial', P: 'practical' }[t]} section`);
  }
  const days = Object.fromEntries(DAYS.map((d) => [d, [...slots.keys()].filter((k) => k.split(' ')[0] === d).length]));
  return {
    clash_free: !clashes.length && !exams.length,
    class_clashes: [...new Set(clashes)], exam_clashes: exams, incomplete: missing,
    hours_per_day: days,
    units: codes.reduce((n, c) => n + (snap.courses[c].total_credits || 0), 0),
  };
}

export function listElectives(snap, ref, { branch, kind }) {
  const b = String(branch ?? '').toUpperCase().trim();
  const k = String(kind ?? '').toUpperCase();
  if (!['DEL', 'HUEL'].includes(k)) throw new ToolError('kind must be "DEL" (discipline electives) or "HUEL" (humanities electives).');
  const data = ref.branches[b];
  if (!data) throw new ToolError(`No branch ${b || '(none given)'}. Branch codes: ${Object.keys(ref.branches).sort().join(', ')}.`);
  const list = (k === 'DEL' ? data.dels : data.huels) || [];
  const offered = list.map(normCode).filter((c) => snap.courses[c]);
  return {
    campus: snap.campus, branch: b, kind: k,
    offered_this_semester: offered.map((c) => ({ code: c, title: title(snap, c), units: snap.courses[c].total_credits })),
    not_offered_count: list.length - offered.length,
  };
}

export function getPrerequisites(ref, snap, { course }) {
  const code = normCode(course);
  const p = ref.prereqs[code];
  if (!p) {
    const known = snap?.titles[code];
    if (known) return { course: code, title: known, prerequisites: 'none listed' };
    const near = suggest(code, Object.keys(ref.prereqs));
    throw new ToolError(`No course ${code} in the bulletin data.${near.length ? ` Did you mean ${near.join(' or ')}?` : ''}`);
  }
  if (!p.has_prerequisites || !(p.groups || []).length) return { course: code, title: snap?.titles[code] ?? null, prerequisites: 'none' };
  return {
    course: code, title: snap?.titles[code] ?? null,
    // Every group must be met; within a group, any one option does.
    all_of: p.groups.map((g) => ({ any_of: (g.options || []).map((o) => o.type === 'co/pre' ? `${o.course_code} (or alongside)` : o.course_code) })),
  };
}

/** Same id rule as the crawler's shardKey and AcadDrivesService.shardUrl. */
export const shardId = (code) => normCode(code).replace(/\s+/g, '_').replace(/\//g, '-');

export function findPastPapers(shard, solutionsOf, { course, exam, year }, linkFor) {
  const code = normCode(course);
  if (!shard) throw new ToolError(`No past papers filed under ${code}. Check the code with search_courses; cross-listed courses are often filed under their other code.`);
  const files = shard.files.filter((f) => f.resource_type === 'pyq' || f.resource_type === 'solutions');
  const pairs = solutionsOf(files);
  const byId = Object.fromEntries(files.map((f) => [f.id, f]));
  const term = (f) => (f.acad_year ? `${f.acad_year}-${String((f.acad_year + 1) % 100).padStart(2, '0')}${f.semester ? ` sem ${f.semester}` : ''}` : null);
  const want = exam ? String(exam).toLowerCase() : null;
  const papers = files
    .filter((f) => f.resource_type === 'pyq')
    .filter((f) => !want || f.exam === want)
    .filter((f) => !year || f.acad_year === Number(year) || f.acad_year === Number(year) - 1)
    .sort((a, b) => (b.acad_year ?? 0) - (a.acad_year ?? 0));
  // Names come from students' drives, so they reach the model short and flat.
  const clean = (s) => String(s ?? '').replace(/[\u0000-\u001f\u007f]+/g, ' ').slice(0, 120);
  const out = papers.slice(0, 20).map((f) => ({
    name: clean(f.name), exam: f.exam ?? null, term: term(f), link: linkFor(f.storagePath),
    ...(pairs[f.id] && byId[pairs[f.id]] ? { solution: { name: clean(byId[pairs[f.id]].name), link: linkFor(byId[pairs[f.id]].storagePath) } } : {}),
  }));
  if (!out.length) {
    const exams = [...new Set(files.map((f) => f.exam).filter(Boolean))];
    throw new ToolError(`No ${want ?? ''} papers${year ? ` from ${year}` : ''} for ${code}.${exams.length ? ` Exams it has: ${exams.join(', ')}.` : ''}`);
  }
  return {
    course: code, papers: out,
    ...(papers.length > 20 ? { more: papers.length - 20, hint: 'Filter by exam or year to see others.' } : {}),
    note: 'Links work for 24 hours, open only that file, and are tied to your account.',
  };
}

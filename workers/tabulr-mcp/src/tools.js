// The MCP tools: pure functions over the campus snapshot, the reference
// snapshot and Acad Drives shards, so they test without Cloudflare.
// Every answer is compact JSON; every error says what to try next.

import { CAMPUSES } from './snapshot.js';
import { ToolError, Ask, campusName, label, matches, normCode, resolveCourse, resolveCourses, suggest, title } from './names.js';

const HOURS = { 1: '8AM', 2: '9AM', 3: '10AM', 4: '11AM', 5: '12PM', 6: '1PM', 7: '2PM', 8: '3PM', 9: '4PM', 10: '5PM', 11: '6PM', 12: '7PM' };
const DAYS = ['M', 'T', 'W', 'Th', 'F', 'S'];
// ExamSlotConstants.campusTimeSlotNames in lib/constants/app_constants.dart.
const EXAM_SLOTS = {
  pilani: { FN: '8:00AM-11:00AM', AN: '3:00PM-6:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
  goa: { FN: '10:00AM-1:00PM', AN: '2:00PM-5:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
  hyderabad: { FN: '9:30AM-12:30PM', AN: '2:00PM-5:00PM', MS1: '9:30AM-11:00AM', MS2: '11:30AM-1:00PM', MS3: '2:00PM-3:30PM', MS4: '4:00PM-5:30PM' },
};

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

const typeOf = (s) => String(s.type).replace('SectionType.', '');
const times = (s) => (s.schedule || []).map((e) =>
  `${(e.days || []).map((d) => String(d).replace('DayOfWeek.', '')).join('')} ${(e.hours || []).map((h) => HOURS[h] ?? h).join(',')}`);
function examText(e, campus) {
  if (!e?.date) return null;
  const slot = String(e.timeSlot).replace('TimeSlot.', '');
  return `${String(e.date).slice(0, 10)} ${EXAM_SLOTS[campus]?.[slot] ?? slot}`;
}

/**
 * Which semester [snap] covers, read off its own compre dates: an admin's
 * calendar can move on before the next timetable is uploaded. Null when the
 * timetable has no exam dates yet. [now] is overridden in tests.
 */
export function semesterOf(snap, now = Date.now()) {
  const dates = Object.values(snap.courses).map((c) => String(c.end_sem_exam?.date ?? '').slice(0, 10))
    .filter((d) => /^\d{4}-\d{2}-\d{2}$/.test(d)).sort();
  if (!dates.length) return null;
  // The middle date names the semester, so one mistyped year can't.
  const [y, m] = dates[dates.length >> 1].split('-').map(Number);
  const start = m >= 10 ? y : y - 1;
  const term = m >= 10 || m <= 2 ? 'First semester' : m <= 6 ? 'Second semester' : 'Summer term';
  const name = `${term} ${start}-${String((start + 1) % 100).padStart(2, '0')}`;
  const last = dates.at(-1);
  const today = new Date(now + 5.5 * 3_600_000).toISOString().slice(0, 10); // IST
  return today > last
    ? `${name}. This semester is OVER (its last compre was ${last}); Tabulr does not have the next timetable yet.`
    : name;
}

/**
 * A link that opens [picks] ({code, id}) in the app's import window. The picks
 * are in the link itself, so nothing is stored; sharedFromPicks in
 * lib/services/data/timetable_sharing_service.dart reads it back.
 */
export function openLink(campus, picks) {
  const by = new Map();
  for (const { code, id } of picks) by.set(code, [...(by.get(code) ?? []), id]);
  // Brackets would end a Markdown link early ("BITS F240 (RMIT)").
  const esc = (s) => encodeURIComponent(s.replace(/\s+/g, '')).replace(/\(/g, '%28').replace(/\)/g, '%29');
  return `https://tabulr.net/s/${campus}.${[...by].map(([code, ids]) => [code, ...ids].map(esc).join('_')).join('.')}`;
}

export function campusFor(args, props) {
  const c = String(args.campus ?? props.campus ?? '').toLowerCase();
  if (!CAMPUSES.includes(c)) throw new ToolError(`campus must be one of ${CAMPUSES.join(', ')}.`);
  return c;
}

// --- Tools ---

export function searchCourses(snap, { query }) {
  const q = String(query ?? '').trim();
  if (q.length < 2) throw new ToolError('query needs at least 2 characters: a name like "data structures" or "DBMS", or a code like "CS F211".');
  const hits = matches(snap, q);
  if (!hits.length) {
    const near = suggest(normCode(q), Object.keys(snap.titles));
    throw new ToolError(`Nothing matches "${q}".${near.length ? ` Closest: ${near.map((c) => label(snap, c)).join(', ')}.` : ' Try fewer title words, or the full name instead of a short form.'}`);
  }
  return {
    results: hits.slice(0, 15).map(([, c]) => {
      const doc = snap.courses[c];
      return { title: title(snap, c), code: c, units: doc?.total_credits ?? null, offered_this_semester: !!doc };
    }),
    ...(hits.length > 15 ? { more: hits.length - 15, hint: 'Narrow the query to see the rest.' } : {}),
  };
}

export function getSections(snap, { course }, answers) {
  const [code] = resolveCourses(snap, [course], answers);
  const doc = snap.courses[code];
  const by = { L: [], T: [], P: [] };
  for (const s of doc.sections || []) (by[typeOf(s)] ??= []).push({ id: s.sectionId, instructor: s.instructor, room: s.room, times: times(s) });
  const need = Object.entries(by).filter(([, v]) => v.length).map(([k]) => k);
  return {
    title: title(snap, code), code, units: doc.total_credits,
    pick_one_each_of: need,
    lectures: by.L, tutorials: by.T, practicals: by.P,
    midsem: examText(doc.mid_sem_exam, snap.campus), compre: examText(doc.end_sem_exam, snap.campus),
  };
}

export function checkTimetable(snap, { sections }, answers) {
  if (!Array.isArray(sections) || !sections.length) {
    throw new ToolError('sections must list picks like ["DBMS L1", "CS F212 P2", "Maths 3 T3"]; get ids from get_sections.');
  }
  const picked = []; // {code, id, section}
  const parts = sections.map((raw) => {
    const m = String(raw).trim().match(/^(.*?)[\s-]+([LTP]\d+)$/i);
    if (!m) throw new ToolError(`"${raw}" isn't a section pick; write it as the course then the section id, like "CS F211 L1".`);
    return [m[1], m[2].toUpperCase()];
  });
  const found = resolveCourses(snap, parts.map(([course]) => course), answers);
  for (const [i, [, id]] of parts.entries()) {
    const code = found[i];
    const doc = snap.courses[code];
    const section = (doc.sections || []).find((s) => s.sectionId.toUpperCase() === id);
    if (!section) throw new ToolError(`${label(snap, code)} has no section ${id}. Its sections: ${(doc.sections || []).map((s) => s.sectionId).join(', ')}.`);
    picked.push({ code, id: section.sectionId, section });
  }
  const slots = new Map();
  const clashes = [];
  for (const p of picked) for (const e of p.section.schedule || []) for (const d of e.days || []) for (const h of e.hours || []) {
    const day = String(d).replace('DayOfWeek.', '');
    const k = `${day} ${HOURS[h] ?? h}`;
    const other = slots.get(k);
    const me = `${label(snap, p.code)} ${p.id}`;
    if (other && other !== me) clashes.push(`${k}: ${other} and ${me}`);
    else slots.set(k, me);
  }
  const exams = [];
  const codes = [...new Set(picked.map((p) => p.code))];
  for (const kind of ['mid_sem_exam', 'end_sem_exam']) {
    const seen = new Map();
    for (const c of codes) {
      const t = examText(snap.courses[c][kind], snap.campus);
      if (!t) continue;
      if (seen.has(t)) exams.push(`${kind === 'mid_sem_exam' ? 'Midsem' : 'Compre'} ${t}: ${label(snap, seen.get(t))} and ${label(snap, c)}`);
      else seen.set(t, c);
    }
  }
  const missing = [];
  for (const c of codes) {
    const types = new Set((snap.courses[c].sections || []).map(typeOf));
    const have = new Set(picked.filter((p) => p.code === c).map((p) => typeOf(p.section)));
    for (const t of types) if (!have.has(t)) missing.push(`${label(snap, c)} needs a ${{ L: 'lecture', T: 'tutorial', P: 'practical' }[t]} section`);
  }
  const days = Object.fromEntries(DAYS.map((d) => [d, [...slots.keys()].filter((k) => k.split(' ')[0] === d).length]));
  return {
    courses: codes.map((c) => label(snap, c)),
    clash_free: !clashes.length && !exams.length,
    class_clashes: [...new Set(clashes)], exam_clashes: exams, incomplete: missing,
    hours_per_day: days,
    units: codes.reduce((n, c) => n + (snap.courses[c].total_credits || 0), 0),
    // The app can't hold two classes in one slot.
    ...(clashes.length ? {} : { open_in_tabulr: openLink(snap.campus, picked) }),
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
    branch: b, kind: k,
    offered_this_semester: offered.map((c) => ({ title: title(snap, c), code: c, units: snap.courses[c].total_credits })),
    not_offered_count: list.length - offered.length,
  };
}

export function getPrerequisites(ref, snap, { course }, answers) {
  const code = ref.prereqs[normCode(course)] ? normCode(course) : resolveCourses(snap, [course], answers, { offered: false })[0];
  const p = ref.prereqs[code];
  const head = { title: title(snap, code), code };
  if (!p) return { ...head, prerequisites: 'none listed' };
  if (!p.has_prerequisites || !(p.groups || []).length) return { ...head, prerequisites: 'none' };
  return {
    ...head,
    // Every group must be met; within a group, any one option does.
    all_of: p.groups.map((g) => ({ any_of: (g.options || []).map((o) => `${label(snap, o.course_code)}${o.type === 'co/pre' ? ', or alongside' : ''}`) })),
  };
}

/** What the generator form asks when the student has said nothing about their week. */
export const PREFERENCE_FIELDS = {
  free_day: {
    type: 'string', title: 'A day with no classes', default: 'any',
    oneOf: [['any', 'No preference'], ['M', 'Monday'], ['T', 'Tuesday'], ['W', 'Wednesday'], ['Th', 'Thursday'], ['F', 'Friday'], ['S', 'Saturday']]
      .map(([value, text]) => ({ const: value, title: text })),
  },
  earliest: {
    type: 'string', title: 'Earliest class', default: 'any',
    oneOf: [['any', 'No preference'], ['2', '9 AM'], ['3', '10 AM']].map(([value, text]) => ({ const: value, title: text })),
  },
  lunch: { type: 'boolean', title: 'Keep 12 to 2 PM free for lunch', default: false },
  compact: { type: 'boolean', title: 'Avoid long gaps between classes', default: false },
};
const PREFERENCE_ARGS = ['freeDays', 'earliest', 'latest', 'maxHoursPerDay', 'preferredInstructors', 'avoidedInstructors', 'minimizeGaps', 'protectLunch'];

/**
 * The generator's request for [args]: names resolved, and the student's form
 * answers filled in. Asks (with [canAsk]) about unclear names and, if they
 * haven't said anything about their week, what they'd like from it.
 */
export function generateRequest(snap, args, answers = {}, canAsk = false) {
  const fields = {};
  const codes = (list) => (list || []).map((r) => resolveCourse(snap, r, answers, fields));
  const mandatory = [...new Set(codes(args.mandatory))];
  const optional = [...new Set(codes(args.optional))].filter((c) => !mandatory.includes(c));
  const unclear = Object.keys(fields).length > 0;
  const askWeek = canAsk && !answers.asked && args.askPreferences !== false && !PREFERENCE_ARGS.some((k) => args[k] !== undefined);
  if (askWeek) Object.assign(fields, PREFERENCE_FIELDS);
  if (unclear || askWeek) {
    throw new Ask([
      `Building for the ${campusName(snap.campus)} campus.`,
      unclear ? 'Some names fit more than one course.' : '',
      askWeek ? 'How would you like your week? Leave anything as it is if you don\'t mind.' : '',
    ].filter(Boolean).join(' '), fields);
  }
  const { askPreferences, ...rest } = args;
  return {
    ...rest, mandatory, optional,
    ...(DAYS.includes(answers.free_day) ? { freeDays: [answers.free_day] } : {}),
    ...(['2', '3'].includes(answers.earliest) ? { earliest: Number(answers.earliest) } : {}),
    ...(answers.lunch === true ? { protectLunch: true } : {}),
    ...(answers.compact === true ? { minimizeGaps: true } : {}),
    campus: snap.campus,
  };
}

/**
 * What the student asked for in [req] that [picks] break. The generator
 * returns its closest fits rather than nothing, so this has to say.
 */
function notMet(snap, req, picks) {
  const rules = [
    [`no classes on ${(req.freeDays || []).join(', ')}`, (d) => req.freeDays?.includes(d)],
    [`nothing before ${HOURS[req.earliest]}`, (d, h) => h < req.earliest],
    [`nothing after ${HOURS[req.latest]}`, (d, h) => h > req.latest],
    ['12PM-2PM free', (d, h) => req.protectLunch && (h === 5 || h === 6)],
  ];
  const broken = rules.map(([wish, breaks]) => {
    const by = picks.flatMap(({ code, id }) => {
      const section = snap.courses[code].sections.find((s) => s.sectionId === id);
      const bad = (section.schedule || []).flatMap((e) => (e.days || []).map((d) => String(d).replace('DayOfWeek.', ''))
        .flatMap((d) => (e.hours || []).filter((h) => breaks(d, h)).map((h) => `${d} ${HOURS[h]}`)));
      return bad.length ? [`${label(snap, code)} ${id} on ${bad.join(', ')}`] : [];
    });
    return by.length ? `${wish}: ${by.join('; ')}` : null;
  }).filter(Boolean);
  return broken.length ? { not_met: broken } : {};
}

/** The generator's [out] for [req], with course names, unmet wishes and a link to open each option. */
export function describeOptions(snap, out, req = {}) {
  const picks = (o) => o.sections.map((s) => ({ code: s.course, id: s.section }));
  return {
    ...out,
    options: out.options.map((o) => ({
      ...o,
      sections: o.sections.map((s) => ({ title: title(snap, s.course), ...s })),
      exams: Object.fromEntries(Object.entries(o.exams).map(([c, e]) => [label(snap, c), e])),
      ...notMet(snap, req, picks(o)),
      open_in_tabulr: openLink(snap.campus, picks(o)),
    })),
  };
}

/** Same id rule as the crawler's shardKey and AcadDrivesService.shardUrl. */
export const shardId = (code) => normCode(code).replace(/\s+/g, '_').replace(/\//g, '-');

export function findPastPapers(shard, solutionsOf, { course, exam, year, title: name }, linkFor) {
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
    ...(name ? { title: name } : {}), code, papers: out,
    ...(papers.length > 20 ? { more: papers.length - 20, hint: 'Filter by exam or year to see others.' } : {}),
    note: 'Links work for 24 hours, open only that file, and are tied to your account.',
  };
}

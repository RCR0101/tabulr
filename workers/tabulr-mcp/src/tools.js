// The MCP tools: pure functions over the campus snapshot, the reference
// snapshot and Acad Drives shards, so they test without Cloudflare.
// Every answer is compact JSON; every error says what to try next.

import { CAMPUSES } from './snapshot.js';
import { ToolError, Ask, BRANCH_FIELDS, campusField, campusName, eachCourse, label, matches, normCode, parseBranch, resolveCourse, resolveCourses, suggest, title } from './names.js';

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

export const getSections = (snap, { courses }, answers) => eachCourse(snap, courses, answers, {}, (code) => sectionsOf(snap, code));

function sectionsOf(snap, code) {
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

/** ["DBMS L1", ...] as [{code, id, section}]. */
function parsePicks(snap, sections, answers) {
  if (!Array.isArray(sections) || !sections.length) {
    throw new ToolError('sections must list picks like ["DBMS L1", "CS F212 P2", "Maths 3 T3"]; get ids from get_sections.');
  }
  const parts = sections.map((raw) => {
    const m = String(raw).trim().match(/^(.*?)[\s-]+([LTP]\d+)$/i);
    if (!m) throw new ToolError(`"${raw}" isn't a section pick; write it as the course then the section id, like "CS F211 L1".`);
    return [m[1], m[2].toUpperCase()];
  });
  const found = resolveCourses(snap, parts.map(([course]) => course), answers);
  return parts.map(([, id], i) => {
    const doc = snap.courses[found[i]];
    const section = (doc.sections || []).find((s) => s.sectionId.toUpperCase() === id);
    if (!section) throw new ToolError(`${label(snap, found[i])} has no section ${id}. Its sections: ${(doc.sections || []).map((s) => s.sectionId).join(', ')}.`);
    return { code: found[i], id: section.sectionId, section };
  });
}

/** Every [day, hour] a section meets. */
const meets = (section) => (section.schedule || []).flatMap((e) => (e.days || [])
  .flatMap((d) => (e.hours || []).map((h) => [String(d).replace('DayOfWeek.', ''), h])));

/** Courses in [codes] that share an exam slot: [{kind, when, codes}]. */
function examClashes(snap, codes) {
  const out = [];
  for (const [kind, field] of [['midsem', 'mid_sem_exam'], ['compre', 'end_sem_exam']]) {
    const at = new Map();
    for (const c of codes) {
      const when = examText(snap.courses[c][field], snap.campus);
      if (when) at.set(when, [...(at.get(when) ?? []), c]);
    }
    for (const [when, group] of at) if (group.length > 1) out.push({ kind, when, codes: group });
  }
  return out;
}

export function checkTimetable(snap, { sections }, answers) {
  const picked = parsePicks(snap, sections, answers);
  const slots = new Map();
  const clashes = [];
  for (const p of picked) for (const [day, h] of meets(p.section)) {
    const k = `${day} ${HOURS[h] ?? h}`;
    const other = slots.get(k);
    const me = `${label(snap, p.code)} ${p.id}`;
    if (other && other !== me) clashes.push(`${k}: ${other} and ${me}`);
    else slots.set(k, me);
  }
  const codes = [...new Set(picked.map((p) => p.code))];
  const exams = examClashes(snap, codes).map(({ kind, when, codes: group }) =>
    `${kind === 'midsem' ? 'Midsem' : 'Compre'} ${when}: ${group.map((c) => label(snap, c)).join(' and ')}`);
  const missing = [];
  for (const c of codes) {
    const types = new Set((snap.courses[c].sections || []).map(typeOf));
    const have = new Set(picked.filter((p) => p.code === c).map((p) => typeOf(p.section)));
    for (const t of types) if (!have.has(t)) missing.push(`${label(snap, c)} needs a ${{ L: 'lecture', T: 'tutorial', P: 'practical' }[t]} section`);
  }
  const days = Object.fromEntries(DAYS.map((d) => [d, [...slots.keys()].filter((k) => k.split(' ')[0] === d).length]));
  return {
    courses: codes.map((c) => label(snap, c)),
    sections: picked.map((p) => ({ title: title(snap, p.code), course: p.code, section: p.id, instructor: p.section.instructor, room: p.section.room, times: times(p.section) })),
    clash_free: !clashes.length && !exams.length,
    class_clashes: [...new Set(clashes)], exam_clashes: exams, incomplete: missing,
    hours_per_day: days,
    units: codes.reduce((n, c) => n + (snap.courses[c].total_credits || 0), 0),
    // The app can't hold two classes in one slot.
    ...(clashes.length ? {} : { open_in_tabulr: openLink(snap.campus, picked) }),
  };
}

const SLOT_TYPES = { lecture: 'L', tutorial: 'T', practical: 'P' };

/**
 * The other sections of [course] that fit around the rest of [sections],
 * grouped by time. Works for a course not in the timetable yet, too.
 */
export function swapSection(snap, { sections, course, type }, answers) {
  const picked = parsePicks(snap, sections, answers);
  const [code] = resolveCourses(snap, [course], answers);
  const doc = snap.courses[code];
  const have = picked.filter((p) => p.code === code);
  const types = [...new Set((doc.sections || []).map(typeOf))].filter((t) => !type || t === SLOT_TYPES[type]);
  if (!types.length) throw new ToolError(`${label(snap, code)} has no ${type} sections.`);
  const result = types.map((t) => {
    const now = have.find((p) => typeOf(p.section) === t);
    const rest = picked.filter((p) => p !== now);
    const busy = new Map(rest.flatMap((p) => meets(p.section).map(([d, h]) => [`${d} ${h}`, `${label(snap, p.code)} ${p.id}`])));
    const groups = new Map();
    for (const s of (doc.sections || []).filter((x) => typeOf(x) === t && x.sectionId !== now?.id)) {
      const when = times(s).join('; ');
      groups.set(when, [...(groups.get(when) ?? []), s]);
    }
    const fits = [], clash = [];
    for (const [when, same] of groups) {
      const against = [...new Set(meets(same[0]).map(([d, h]) => busy.get(`${d} ${h}`)).filter(Boolean))];
      const row = { sections: same.map((s) => `${s.sectionId} (${s.instructor})`), times: when };
      if (against.length) clash.push({ ...row, clashes_with: against });
      else fits.push({ ...row, ...(now ? { open_in_tabulr: openLink(snap.campus, picked.map((p) => (p === now ? { code, id: same[0].sectionId } : p))) } : {}) });
    }
    return {
      type: Object.keys(SLOT_TYPES).find((k) => SLOT_TYPES[k] === t) ?? t,
      now: now ? `${now.id} ${times(now.section).join('; ')}` : null, fits, clash,
    };
  });
  const exams = have.length ? [] : examClashes(snap, [...new Set([...picked.map((p) => p.code), code])]).filter((x) => x.codes.includes(code));
  return {
    course: label(snap, code), changes: result,
    ...(exams.length ? { exam_clashes: exams.map((x) => `${x.kind} ${x.when}: ${x.codes.map((c) => label(snap, c)).join(' and ')}`) } : {}),
    note: have.length ? 'Each link opens the whole timetable with the first section of that row swapped in.'
      : 'Not in the timetable yet: pick one row of each type, then run check_timetable on the full list.',
  };
}

/** The student's branch, asked for once if it isn't known. */
function branchOf(raw, answers, why) {
  if (raw) return parseBranch(raw);
  if (answers.branch) return answers.branch;
  throw new Ask(why, BRANCH_FIELDS);
}

// A dual degree does its first two years in the MSc branch, so the BE
// branch's later semesters all come a year later than its own chart says:
// getMergedCDCs in lib/services/data/branch_structure_service.dart.
const BE_SHIFT = { '2-1': '3-1', '2-2': '3-2', '3-1': '4-1', '3-2': '4-2' };

/** "2-1" -> its compulsory courses, each a list of codes to take one of. */
function coreChart(ref, b) {
  const parts = b.split('+');
  for (const part of parts) if (!ref.branches[part]) throw new ToolError(`Tabulr has no course list for branch ${part}. It has: ${Object.keys(ref.branches).sort().join(', ')}.`);
  const msc = parts.find((p) => p.startsWith('B')), be = parts.find((p) => p.startsWith('A'));
  const chart = {};
  const add = (sem, list) => { if (list?.length) chart[sem] = [...new Set([...(chart[sem] ?? []), ...list])]; };
  const own = (part) => Object.entries(ref.branches[part].cdcs ?? {});
  const combined = msc && be && ref.branches[`${msc}_${be}`]?.cdcs;
  if (combined && Object.keys(combined).length) for (const [sem, list] of Object.entries(combined)) add(sem, list);
  else if (msc && be) {
    for (const [sem, list] of own(msc)) add(sem, list);
    for (const [sem, list] of own(be)) if (BE_SHIFT[sem]) add(BE_SHIFT[sem], list);
  } else for (const part of parts) for (const [sem, list] of own(part)) add(sem, list);
  // "ECON F211|MGTS F211" is one requirement with a choice (CdcSlot in lib/models/cdc_slot.dart).
  return Object.fromEntries(Object.entries(chart).sort().map(([sem, list]) => [sem, list.map((x) => x.split('|').map(normCode))]));
}

function coreOf(ref, b, sem) {
  const chart = coreChart(ref, b);
  if (!chart[sem]) throw new ToolError(`No compulsory courses listed for ${b} in "${sem}". Semesters it has: ${Object.keys(chart).join(', ')}. "2-1" is second year, first semester.`);
  return chart[sem];
}

const ONE_DEGREE = 'This is for a single degree. For a dual degree the engineering courses come later: pass both branches, like "B4+A7".';

/** What [branch] has to take, in one semester or through the whole degree. */
export function coreCourses(snap, ref, { branch, year_semester }, answers = {}) {
  const b = branchOf(branch, answers, 'Which branch are you in?');
  const split = (slots, show) => {
    const choices = slots.filter((s) => s.length > 1);
    return { compulsory: slots.filter((s) => s.length === 1).map(([c]) => show(c)), ...(choices.length ? { choose_one_of: choices.map((s) => s.map(show)) } : {}) };
  };
  const note = b.includes('+') ? {} : { note: ONE_DEGREE };
  if (!year_semester) {
    return { branch: b, semesters: Object.fromEntries(Object.entries(coreChart(ref, b)).map(([sem, slots]) => [sem, split(slots, (c) => label(snap, c))])), ...note };
  }
  return {
    branch: b, year_semester,
    ...split(coreOf(ref, b, year_semester), (c) => ({ title: title(snap, c), code: c, units: snap.courses[c]?.total_credits ?? null, offered_this_semester: !!snap.courses[c] })),
    ...note,
  };
}

/**
 * [branch]'s electives: what runs now, or with [next_semester] what past
 * terms say about the next one ([history] from planning.js).
 */
export function listElectives(snap, ref, { branch, kind, next_semester }, answers = {}, history = null) {
  const b = branchOf(branch, answers, 'Which branch are you in?');
  const k = String(kind ?? '').toUpperCase();
  if (!['DEL', 'HUEL'].includes(k)) throw new ToolError('kind must be "DEL" (discipline electives) or "HUEL" (humanities electives).');
  const codes = new Set();
  for (const part of b.split('+')) {
    const data = ref.branches[part];
    if (!data) throw new ToolError(`Tabulr has no course list for branch ${part}. It has: ${Object.keys(ref.branches).sort().join(', ')}.`);
    ((k === 'DEL' ? data.dels : data.huels) || []).forEach((c) => codes.add(normCode(c)));
  }
  const row = (c) => ({ title: title(snap, c), code: c, units: snap.courses[c]?.total_credits ?? null });
  if (next_semester) {
    const past = [...codes].map((c) => [c, history(c)]);
    return {
      branch: b, kind: k, next_semester: past[0]?.[1].next_semester,
      likely: past.filter(([, h]) => h.ran > 0).sort((x, y) => y[1].ran - x[1].ran).map(([c, h]) => ({ ...row(c), ran_in: h.ran_in })),
      not_seen_count: past.filter(([, h]) => !h.ran).length,
      note: 'Judged from past terms. The official timetable for next semester is not out yet.',
    };
  }
  const offered = [...codes].filter((c) => snap.courses[c]);
  return {
    branch: b, kind: k,
    offered_this_semester: offered.map(row),
    not_offered_count: codes.size - offered.length,
  };
}

export const getPrerequisites = (ref, snap, { courses }, answers) =>
  eachCourse(snap, courses, answers, { offered: false }, (code) => prerequisitesOf(ref, snap, code));

function prerequisitesOf(ref, snap, code) {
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
export function generateRequest(snap, args, answers = {}, canAsk = false, ref = null) {
  const fields = {};
  const codes = (list) => (list || []).map((r) => resolveCourse(snap, r, answers, fields));
  let mandatory = [...new Set(codes(args.mandatory))].filter((c) => c !== answers.give_up);
  const notOffered = [];
  const core = new Set();
  if (args.core) {
    const slots = coreOf(ref, branchOf(args.branch, answers, 'Which branch are you in? It decides your compulsory courses.'), args.core);
    slots.flat().forEach((c) => core.add(c));
    // The fixed ones first, so a choice can be checked against them.
    for (const slot of slots.toSorted((a, b) => (a.length > 1) - (b.length > 1))) {
      if (slot.some((c) => mandatory.includes(c))) continue; // already chosen by name
      const runs = slot.filter((c) => snap.courses[c]);
      const key = `choice_${runs.join('').replace(/\W/g, '')}`;
      if (!runs.length) notOffered.push(slot.map((c) => label(snap, c)).join(' or '));
      else if (runs.length === 1 || runs.includes(answers[key])) mandatory.push(runs.length === 1 ? runs[0] : answers[key]);
      else fields[key] = { type: 'string', title: `Your ${args.core} has one of these. Which are you taking?`, oneOf: runs.map((c) => {
        const clash = examClashes(snap, [...mandatory, c]).find((x) => x.codes.includes(c));
        return { const: c, title: `${label(snap, c)}${clash ? `, but same ${clash.kind} as ${label(snap, clash.codes.find((x) => x !== c))}` : ''}` };
      }) };
    }
    mandatory = mandatory.filter((c) => c !== answers.give_up);
    if (!mandatory.length && !Object.keys(fields).length) throw new ToolError(`None of the compulsory courses for ${args.core} run at ${campusName(snap.campus)} this semester: ${notOffered.join(', ')}. They belong to the other half of the year; course_history shows when they usually run.`);
  }
  const optional = [...new Set(codes(args.optional))].filter((c) => !mandatory.includes(c));
  const unclear = Object.keys(fields).length > 0;
  let examClash = false;
  let compulsoryClash = false;
  if (!unclear) {
    const asking = [];
    for (const clash of examClashes(snap, mandatory)) {
      const { kind, when } = clash;
      // A pair often clashes in both exams: one answer settles both.
      const group = clash.codes.filter((c) => mandatory.includes(c));
      if (group.length < 2 || asking.some((g) => group.every((c) => g.includes(c)))) continue;
      const key = `${kind}_${when.replace(/\W/g, '')}`;
      if (group.includes(answers[key])) {
        mandatory = mandatory.filter((c) => c === answers[key] || !group.includes(c));
        continue;
      }
      examClash = true;
      compulsoryClash ||= group.every((c) => core.has(c));
      asking.push(group);
      fields[key] = {
        type: 'string', title: `These have the same ${kind} (${when}). Which would you keep?`,
        oneOf: group.map((c) => ({ const: c, title: label(snap, c) })),
      };
    }
  }
  const askWeek = canAsk && !answers.asked && args.askPreferences !== false && !PREFERENCE_ARGS.some((k) => args[k] !== undefined);
  // The campus too, unless they named it: it came from their email unseen.
  if (askWeek) Object.assign(fields, args.campus ? {} : { campus: campusField(snap.campus) }, PREFERENCE_FIELDS);
  if (unclear || examClash || askWeek) {
    throw new Ask([
      `Building for the ${campusName(snap.campus)} campus.`,
      unclear ? 'A few courses need a choice from you.' : '',
      compulsoryClash ? 'Two of your compulsory exams are printed at the same time, which your department has to sort out. To see a timetable for now, pick one.'
        : examClash ? 'Two exams at the same time can\'t both be taken, so one course has to go.' : '',
      askWeek ? 'How would you like your week? Leave anything as it is if you don\'t mind.' : '',
    ].filter(Boolean).join(' '), fields);
  }
  const { askPreferences, branch, core: _, ...rest } = args;
  return {
    ...rest, mandatory, optional, ...(notOffered.length ? { notOffered } : {}),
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

const facts = (snap, picks) => {
  const days = Object.fromEntries(DAYS.map((d) => [d, []]));
  for (const { code, id } of picks) for (const [d, h] of meets(sectionOf(snap, code, id))) days[d]?.push(h);
  const used = Object.values(days).filter((h) => h.length);
  return {
    free: DAYS.filter((d) => !days[d].length),
    early: used.filter((h) => h.includes(1)).length,
    gaps: used.reduce((n, h) => n + Math.max(...h) - Math.min(...h) + 1 - new Set(h).size, 0),
    start: Math.min(...used.flat()), end: Math.max(...used.flat()),
  };
};
const sectionOf = (snap, code, id) => snap.courses[code].sections.find((s) => s.sectionId === id);

/**
 * The kinds of week among the generator's ranked [options]: its best, then
 * the best-ranked one that beats it at something a student would choose by.
 * Ranked neighbours mostly differ by a tutorial number, which is no choice.
 */
function distinctWeeks(snap, options) {
  // Fewer optional courses would win every goal, so compare like with like.
  const size = (o) => new Set(o.sections.map((s) => s.course)).size;
  const all = options.filter((o) => size(o) === size(options[0])).map((o) => ({ o, f: facts(snap, picksOf(o)) }));
  const best = all[0];
  const chosen = new Map([[best, ['Best match overall']]]);
  const goals = [
    [(f) => -f.free.length, (f) => `Most free days (${f.free.join(', ')})`],
    [(f) => f.early, (f) => (f.early ? `Fewest 8AM starts (${f.early})` : 'No 8AM classes')],
    [(f) => f.gaps, (f) => `Fewest gaps (${f.gaps} free ${f.gaps === 1 ? 'hour' : 'hours'} between classes a week)`],
    [(f) => f.end, (f) => `Earliest finish (last class at ${HOURS[f.end]})`],
  ];
  for (const [cost, why] of goals) {
    const win = all.reduce((a, b) => (cost(b.f) < cost(a.f) ? b : a));
    if (cost(win.f) < cost(best.f)) chosen.set(win, [...(chosen.get(win) ?? []), why(win.f)]);
  }
  return [...chosen].map(([{ o, f }, why]) => ({
    ...o, best_for: why.join('; '),
    week: { free_days: f.free, first_class: HOURS[f.start], last_class: HOURS[f.end], gap_hours: f.gaps },
  }));
}

const picksOf = (o) => o.sections.map((s) => ({ code: s.course, id: s.section }));

/**
 * [out] with weeks its shortlist may lack: the top fifty are often one week
 * with different tutorials. Tries wishes the student didn't state, and keeps
 * only results that break no more of the ones they did.
 */
export async function withOtherWeeks(snap, req, out, generate) {
  const broken = (o) => notMet(snap, req, picksOf(o)).not_met?.length ?? 0;
  const [best] = out.options;
  const week = facts(snap, picksOf(best));
  const tries = [];
  if (!req.minimizeGaps && week.gaps) tries.push({ minimizeGaps: true });
  if (!req.earliest && week.early) tries.push({ earliest: 2 });
  if (!req.freeDays?.length) {
    const hours = (d) => picksOf(best).flatMap(({ code, id }) => meets(sectionOf(snap, code, id))).filter(([x]) => x === d).length;
    const lightest = DAYS.slice(0, 5).filter(hours).sort((a, b) => hours(a) - hours(b))[0];
    if (lightest) tries.push({ freeDays: [lightest] });
  }
  const options = [...out.options];
  for (const wish of tries) {
    const more = await generate({ ...req, ...wish, limit: 5 });
    options.push(...(more.options ?? []).filter((o) => broken(o) <= broken(best)));
  }
  return { ...out, options };
}

/** Other sections of the same kind that meet at exactly the same times. */
function sameTime(snap, code, id) {
  const me = sectionOf(snap, code, id);
  const when = times(me).join();
  return snap.courses[code].sections.filter((s) => s !== me && typeOf(s) === typeOf(me) && times(s).join() === when).map((s) => s.sectionId);
}

/** The generator's [out] for [req]: distinct weeks, with course names, unmet wishes and a link to open each. */
export function describeOptions(snap, out, req = {}) {
  const weeks = distinctWeeks(snap, out.options);
  return {
    ...(req.leftOut ? { left_out: req.leftOut.map(({ code, why }) => `${label(snap, code)}: ${why}`) } : {}),
    ...(req.notOffered ? { compulsory_but_not_running: req.notOffered } : {}),
    ...(weeks.length === 1 ? { note: 'Tabulr looked for other kinds of week (more free days, later starts, fewer gaps, earlier finish) and found none better than this one at any of them.' } : {}),
    options: weeks.map(({ rank, pros, cons, ...o }) => ({
      ...o,
      pros: pros.filter((p) => !p.startsWith('Within')), cons,
      sections: o.sections.map((s) => {
        const same = sameTime(snap, s.course, s.section);
        return { title: title(snap, s.course), ...s, ...(same.length ? { same_time: same } : {}) };
      }),
      exams: Object.fromEntries(Object.entries(o.exams).map(([c, e]) => [label(snap, c), e])),
      ...notMet(snap, req, picksOf(o)),
      open_in_tabulr: openLink(snap.campus, picksOf(o)),
    })),
  };
}

/**
 * Courses in [req] that can't be placed even alone, and why: [{code, why}].
 * Nothing the student drops or picks would change that.
 */
export async function unplaceable(snap, req, generate) {
  const out = [];
  for (const code of req.mandatory) {
    const alone = await generate({ ...req, mandatory: [code], optional: [], limit: 1 });
    if (alone.options?.length) continue;
    const sections = snap.courses[code].sections ?? [];
    const untimed = [...new Set(sections.map(typeOf))].some((t) => sections.filter((s) => typeOf(s) === t).every((s) => !meets(s).length));
    out.push({
      code, why: !sections.length ? 'the timetable lists no sections for it'
        : untimed ? 'the timetable does not give its times yet' : 'its own sections are printed at the same time as each other',
    });
  }
  return out;
}

/**
 * When [req]'s courses can't share a week, asks which to drop, offering only
 * those whose loss leaves a timetable. [generate] runs the generator.
 */
export async function askWhatToDrop(snap, req, generate) {
  const works = [];
  for (const c of req.mandatory.length > 1 ? req.mandatory : []) {
    const out = await generate({ ...req, mandatory: req.mandatory.filter((x) => x !== c), optional: [], limit: 1 });
    if (out.options?.length) works.push(c);
  }
  if (!works.length) return new ToolError('These courses clash however their sections are chosen, and dropping any one of them doesn\'t help. Ask the student which are essential and start from those.');
  return new Ask('These courses can\'t all fit in one week, whichever sections you pick.', {
    give_up: { type: 'string', title: 'Which would you leave out?', oneOf: works.map((c) => ({ const: c, title: label(snap, c) })) },
  });
}

/** Same id rule as the crawler's shardKey and AcadDrivesService.shardUrl. */
export const shardId = (code) => normCode(code).replace(/\s+/g, '_').replace(/\//g, '-');

export function findPastPapers(shard, solutionsOf, { course, exam, year, title: name, limit = 20 }, linkFor) {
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
  const out = papers.slice(0, limit).map((f) => ({
    name: clean(f.name), exam: f.exam ?? null, term: term(f), link: linkFor(f.storagePath),
    ...(pairs[f.id] && byId[pairs[f.id]] ? { solution: { name: clean(byId[pairs[f.id]].name), link: linkFor(byId[pairs[f.id]].storagePath) } } : {}),
  }));
  if (!out.length) {
    const exams = [...new Set(files.map((f) => f.exam).filter(Boolean))];
    throw new ToolError(`No ${want ?? ''} papers${year ? ` from ${year}` : ''} for ${code}.${exams.length ? ` Exams it has: ${exams.join(', ')}.` : ''}`);
  }
  return {
    ...(name ? { title: name } : {}), code, papers: out,
    ...(papers.length > limit ? { more: papers.length - limit, hint: 'Filter by exam or year to see others.' } : {}),
  };
}

// Lookups beyond this semester's timetable: what runs when, minors, dates,
// exam rooms and the student's own saved timetables. [extra] is a campus's
// signed-in-only data, snapshotted by snapshot.js from functions/mcp.js.

import ics from '../../../functions/ics.js';
import { Ask, ToolError, campusName, label, resolveCourses, title } from './names.js';
import { checkTimetable } from './tools.js';

const ist = (now) => new Date(now + 5.5 * 3_600_000).toISOString().slice(0, 10);

// Term ids look like 2026-27-1 (Terms in lib/models/course_history.dart).
const termName = (t) => `${t.endsWith('-1') ? 'First' : 'Second'} semester ${t.slice(0, 7)}`;
function nextTerm(t) {
  const y = Number(t.slice(0, 4));
  return t.endsWith('-1') ? `${t.slice(0, 7)}-2` : `${y + 1}-${String((y + 2) % 100).padStart(2, '0')}-1`;
}

/** Whether [extra] has a past semester of the kind coming next, to judge by. */
export function canJudge(extra) {
  const last = extra.history.map((t) => t.term).sort().at(-1);
  return !!last && extra.history.some((t) => t.term.at(-1) === nextTerm(last).at(-1));
}

/** code -> when it has run, judged against the semester after the newest on record. */
export function historyOf(extra) {
  // Another campus's record, standing in for one that has none (index.js).
  const where = extra.standIn ? ` at ${campusName(extra.standIn)}` : '';
  const terms = [...extra.history].sort((a, b) => a.term.localeCompare(b.term));
  if (!terms.length) throw new ToolError('Tabulr has no course history for this campus yet.');
  const next = nextTerm(terms.at(-1).term);
  const alike = terms.filter((t) => t.term.at(-1) === next.at(-1));
  const kind = next.endsWith('-1') ? 'first' : 'second';
  return (code) => {
    const id = code.replace(/\s+/g, '_');
    const ran = terms.filter((t) => t.courses[id]);
    const likeNext = alike.filter((t) => t.courses[id]).length;
    const last = ran.at(-1);
    return {
      next_semester: termName(next), ran: likeNext,
      ran_in: `${likeNext} of the last ${alike.length} ${kind} semesters on record${where}`,
      last_ran: last ? termName(last.term) : null,
      in_charge: last?.courses[id].ic ?? [],
      all: ran.map((t) => termName(t.term)).reverse(),
    };
  };
}

export function courseHistory(snap, extra, { courses }, answers) {
  const codes = resolveCourses(snap, courses, answers, { offered: false });
  const history = historyOf(extra);
  const elsewhere = extra.standIn && `Tabulr has no past semesters to judge by for ${campusName(snap.campus)}, so this is how ${campusName(extra.standIn)} ran them, people in charge included. Say so: the campuses often match for compulsory courses, less so for electives.`;
  const rows = codes.map((c) => {
    const { next_semester, ran, all, ...h } = history(c);
    return { title: title(snap, c), code: c, next: next_semester, ...h, semesters_it_ran: all };
  });
  return {
    next_semester: rows[0].next,
    ...(elsewhere ? { judged_from: elsewhere } : {}),
    courses: rows.map(({ next, ...r }) => r),
    note: 'Past terms are a guide, not a promise: the next timetable decides. Records have missing semesters.',
  };
}

export function minorRequirements(minors, snap, extra, { minor }) {
  const here = minors.filter((m) => !m.campuses?.length || m.campuses.includes(snap.campus));
  if (!minor) {
    return { minors: here.map((m) => ({ name: m.name, min_courses: m.minCourses ?? null, min_units: m.minUnits ?? null })) };
  }
  const q = minor.toLowerCase().replace(/\bminor\b|\bin\b/g, '').trim();
  const hit = here.filter((m) => m.name.toLowerCase() === q);
  const found = hit.length ? hit : here.filter((m) => q.split(/\s+/).every((w) => m.name.toLowerCase().includes(w)));
  if (found.length !== 1) throw new ToolError(`${found.length ? 'More than one' : 'No'} minor matches "${minor}". Minors: ${(found.length ? found : here).map((m) => m.name).join(', ')}.`);
  const [m] = found;
  let history = null;
  try { history = historyOf(extra); } catch { /* no record for this campus */ }
  return {
    minor: m.name, min_courses: m.minCourses ?? null, min_units: m.minUnits ?? null,
    ...(history ? { next_semester: history('').next_semester } : {}),
    groups: (m.groups || []).map((g) => ({
      name: g.name, need: g.required ?? null,
      courses: (g.courses || []).map((c) => ({
        course: label(snap, c.code), units: c.units ?? null,
        ...(c.alternatives?.length ? { or: c.alternatives.map((a) => label(snap, a)) } : {}),
        offered_this_semester: [c.code, ...(c.alternatives || [])].some((x) => !!snap.courses[x]),
        ...(history ? { ran_in: history(c.code).ran_in } : {}),
      })),
    })),
    ...(m.verified ? {} : { note: 'This list has not been checked against the Bulletin yet; tell the student to confirm it.' }),
  };
}

export function academicCalendar(extra, { about, from, to }, now = Date.now()) {
  const day = /^\d{4}-\d{2}-\d{2}$/;
  for (const [k, v] of Object.entries({ from, to })) if (v && !day.test(v)) throw new ToolError(`${k} must be a date like 2027-01-15.`);
  const all = extra.calendar.map((e) => ({ ...e, date: String(e.date).slice(0, 10), endDate: e.endDate ? String(e.endDate).slice(0, 10) : null }))
    .sort((a, b) => a.date.localeCompare(b.date));
  if (!all.length) throw new ToolError('Tabulr has no academic calendar for this campus yet.');
  const covers = `${all[0].date} to ${all.reduce((m, e) => (e.endDate > m ? e.endDate : m), all.at(-1).date)}`;
  const words = (about ?? '').toLowerCase().split(/\s+/).filter(Boolean);
  // A question about one thing ("last date to withdraw") may be about the past.
  const start = from ?? (words.length ? all[0].date : ist(now));
  const hits = all.filter((e) => (e.endDate ?? e.date) >= start && (!to || e.date <= to)
    && words.every((w) => `${e.label} ${e.category}`.toLowerCase().includes(w.replace(/s$/, ''))));
  return {
    today: ist(now), calendar_covers: covers,
    events: hits.slice(0, 40).map((e) => ({ date: e.date, ...(e.endDate && e.endDate !== e.date ? { until: e.endDate } : {}), what: e.label, kind: e.category })),
    ...(hits.length > 40 ? { more: hits.length - 40, hint: 'Narrow the dates or pass about.' } : {}),
    ...(hits.length ? {} : { note: 'Nothing on the calendar matches. It may not cover those dates yet.' }),
  };
}

const newestFirst = (list) => [...list].sort((a, b) => String(b.updated ?? '').localeCompare(String(a.updated ?? '')));

export function examSeating(snap, extra, { courses, bits_id }, answers, student, now = Date.now()) {
  if (!Object.keys(extra.seating).length) throw new ToolError(`Tabulr has no exam seating for ${campusName(snap.campus)}. Tell the student to check their campus's notice.`);
  let codes;
  if (courses?.length) codes = resolveCourses(snap, courses, answers, { offered: false });
  else {
    const mine = newestFirst(student.timetables ?? []).find((t) => t.campus === snap.campus);
    if (!mine) throw new ToolError('Say which courses: pass courses with the names the student gives.');
    codes = [...new Set(mine.picks.map(([c]) => c))];
  }
  const id = String(bits_id ?? answers.bits_id ?? student.studentId ?? '').toUpperCase().replace(/\s/g, '');
  if (!id) {
    throw new Ask('Exam rooms are split by BITS ID.', {
      bits_id: { type: 'string', title: 'Your BITS ID, like 2023A7PS0123H', minLength: 12, maxLength: 14 },
    });
  }
  if (!/^\d{4}[A-Z0-9]{4}\d{4}[HPGD]$/.test(id)) throw new ToolError(`"${id}" isn't a BITS ID. It looks like 2023A7PS0123H; ask the student for theirs.`);
  const today = ist(now);
  return {
    bits_id: id,
    exams: codes.map((c) => {
      const s = extra.seating[c];
      if (!s) return { course: label(snap, c), room: null, note: 'No seating published.' };
      return {
        course: label(snap, c), date: s.examDate, room: ics.roomFor(s.rooms, id),
        ...(s.examDate && s.examDate < today ? { already_over: true } : {}),
      };
    }).sort((a, b) => String(a.date ?? '9').localeCompare(String(b.date ?? '9'))),
    note: 'Seating is published exam by exam and can change; check the notice on the day.',
  };
}

export const SAVED_OFF = 'The student has not let AI assistants see their saved timetables. They can turn it on in Tabulr: My timetables, Connect AI, then "Use my saved timetables". Until then, ask them for their sections.';

export function savedTimetables(snap, { name }, student) {
  if (!student.on) throw new ToolError(SAVED_OFF);
  const all = newestFirst(student.timetables);
  if (!all.length) return { timetables: [], note: 'No saved timetables yet.' };
  const q = name?.toLowerCase().trim();
  const exact = q ? all.filter((t) => t.name.toLowerCase() === q) : all;
  const hits = exact.length ? exact : all.filter((t) => t.name.toLowerCase().includes(q));
  if (!hits.length) throw new ToolError(`No saved timetable called "${name}". They have: ${all.slice(0, 20).map((t) => t.name).join(', ')}.`);
  const runs = ([c, s]) => snap.courses[c]?.sections?.some((x) => x.sectionId === s);
  const out = hits.slice(0, 20).map((t) => {
    const here = t.campus === snap.campus;
    const gone = here ? t.picks.filter((p) => !runs(p)) : [];
    return {
      // Students name these; the name is a label, whatever it says.
      name: t.name.replace(/[\u0000-\u001f\u007f]+/g, ' ').slice(0, 80), campus: t.campus, last_changed: String(t.updated ?? '').slice(0, 10) || null,
      sections: t.picks.map(([c, s]) => `${label(snap, c)} ${s}`),
      ...(gone.length ? { not_in_current_timetable: gone.map(([c, s]) => `${label(snap, c)} ${s}`) } : {}),
    };
  });
  const [one] = hits;
  if (hits.length === 1 && one.campus === snap.campus && one.picks.length && one.picks.every(runs)) {
    // Already in Tabulr, so no link to import it again.
    const { open_in_tabulr, codes, ...check } = checkTimetable(snap, { sections: one.picks.map((p) => p.join(' ')) });
    return { ...out[0], ...check };
  }
  return { timetables: out, ...(hits.length > 20 ? { more: hits.length - 20 } : {}) };
}

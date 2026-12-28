// Lookups beyond this semester's timetable: what runs when, minors, dates,
// exam rooms and the student's own saved timetables. [extra] is a campus's
// signed-in-only data, snapshotted by snapshot.js from functions/mcp.js.

import ics from '../../../functions/ics.js';
import { changesTo } from './changes.js';
import { Ask, ToolError, campusName, eachCourse, label, normCode, resolveCourses, runsNow, title } from './names.js';
import { ONE_DEGREE, batchName, branchOf, checkTimetable, coreChart, pendingNote, shortTerm, termOf } from './tools.js';

const ist = (now) => new Date(now + 5.5 * 3_600_000).toISOString().slice(0, 10);
const HOURS = { 1: '8AM', 2: '9AM', 3: '10AM', 4: '11AM', 5: '12PM', 6: '1PM', 7: '2PM', 8: '3PM', 9: '4PM', 10: '5PM', 11: '6PM', 12: '7PM' };
const DAYS = ['M', 'T', 'W', 'Th', 'F', 'S'];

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

const minorsAt = (minors, snap) => minors.filter((m) => !m.campuses?.length || m.campuses.includes(snap.campus));

function findMinor(minors, snap, minor) {
  const here = minorsAt(minors, snap);
  const q = minor.toLowerCase().replace(/\bminor\b|\bin\b/g, '').trim();
  const hit = here.filter((m) => m.name.toLowerCase() === q);
  const found = hit.length ? hit : here.filter((m) => q.split(/\s+/).every((w) => m.name.toLowerCase().includes(w)));
  if (found.length !== 1) throw new ToolError(`${found.length ? 'More than one' : 'No'} minor matches "${minor}". Minors: ${(found.length ? found : here).map((m) => m.name).join(', ')}.`);
  return found[0];
}

export function minorRequirements(minors, snap, extra, { minor }) {
  if (!minor) {
    return { minors: minorsAt(minors, snap).map((m) => ({ name: m.name, min_courses: m.minCourses ?? null, min_units: m.minUnits ?? null })) };
  }
  const m = findMinor(minors, snap, minor);
  let history = null;
  if (extra) try { history = historyOf(extra); } catch { /* no record for this campus */ }
  return {
    minor: m.name, min_courses: m.minCourses ?? null, min_units: m.minUnits ?? null,
    ...(history ? { next_semester: history('').next_semester } : {}),
    groups: (m.groups || []).map((g) => ({
      name: g.name, need: g.required ?? null,
      courses: (g.courses || []).map((c) => {
        const codes = [c.code, ...(c.alternatives || [])];
        const units = c.units ?? codes.map((x) => snap.courses[x]?.total_credits).find((u) => u != null) ?? null;
        return {
          course: label(snap, c.code), units,
          ...(c.alternatives?.length ? { or: c.alternatives.map((a) => label(snap, a)) } : {}),
          offered_this_semester: codes.some((x) => runsNow(snap, x)),
          ...(history ? { ran_in: (codes.map((x) => history(x)).find((h) => h.ran > 0) ?? history(c.code)).ran_in } : {}),
        };
      }),
    })),
    ...(m.verified ? {} : { note: 'This list has not been checked against the Bulletin yet; tell the student to confirm it.' }),
  };
}

/**
 * What is left of [branch]'s compulsory courses after [completed] (as the
 * student said them) and everything up to the semester [completed_through],
 * and which of it they can take now. How many electives a degree needs isn't
 * in Tabulr's data, so electives are only listed, never counted down.
 */
export function degreeProgress(snap, ref, { branch, completed = [], taking = [], completed_through: through, minor }, answers = {}, minors = []) {
  if (!completed.length && !through) throw new ToolError('Pass completed with the courses they have finished, or completed_through with the last semester they finished, like "2-2".');
  if (through && !/^[1-5]-[12]$/.test(through)) throw new ToolError('completed_through must be a year and semester like "2-2".');
  const b = branchOf(branch, answers, 'Which branch are you in? It decides your compulsory courses.');
  const charts = coreChart(ref, b, answers.batch, snap);
  const chart = Object.entries(charts);
  const found = completed.length ? eachCourse(snap, completed, answers, { offered: false }, (code) => ({ code })).courses : [];
  const said = [...new Set(found.filter((f) => f.code).map((f) => f.code))];
  // Departments teach one course under their own codes; any of them counts.
  const twins = (c) => [c, ...(ref.duplicates?.[c] ?? [])];
  const done = new Set(said.flatMap(twins));
  const assumed = chart.filter(([sem]) => through && sem <= through).flatMap(([, slots]) => slots);
  for (const slot of assumed) slot.flatMap(twins).forEach((c) => done.add(c));

  // The records repeat some requirements.
  const unmet = (groups, have = done) => [...new Set((groups ?? []).filter((g) => (g.options ?? []).some((o) => o.type === 'pre')
    && !g.options.some((o) => have.has(o.course_code) || o.type === 'co/pre')).map((g) => g.options.map((o) => label(snap, o.course_code)).join(' or ')))];
  const name = (slot) => slot.map((c) => label(snap, c)).join(' or ');
  const slots = chart.flatMap(([sem, list]) => list.map((slot) => ({ sem, slot })));
  const left = slots.filter(({ slot }) => !slot.some((c) => done.has(c)));
  const now = [], waiting = [], remaining = {};
  for (const { sem, slot } of left) {
    (remaining[sem] ??= []).push(name(slot));
    const options = slot.map((c) => ({ c, needs: unmet(ref.prereqs[c]?.groups), erp: unmet(ref.prereqs[c]?.erp_groups) }));
    const open = options.filter((o) => !o.needs.length);
    if (!open.length) waiting.push({ course: name(slot), needs: options[0].needs });
    for (const { c, erp } of open) if (snap.courses[c]) now.push(`${label(snap, c)}${erp.length ? `, though the ERP also asks for ${erp.join(' and ')}` : ''}`);
  }

  // Next semester, supposing they pass what they are taking now.
  const doing = taking.length ? eachCourse(snap, taking, answers, { offered: false }, (code) => ({ code })).courses : [];
  const soon = new Set([...done, ...doing.filter((f) => f.code).flatMap((f) => twins(f.code))]);
  const term = termOf(snap)?.id.at(-1);
  const half = term ? (term === '1' ? '2' : '1') : null;
  const next = left.filter(({ sem, slot }) => (!half || sem.endsWith(`-${half}`)) && !slot.some((c) => soon.has(c)))
    .filter(({ slot }) => slot.some((c) => !unmet(ref.prereqs[c]?.groups, soon).length))
    .map(({ sem, slot }) => `${name(slot)} (chart semester ${sem})`);

  const core = new Set(slots.flatMap(({ slot }) => slot.flatMap(twins)));
  const pool = (kind) => new Set(b.split('+').flatMap((part) => ref.branches[part]?.[kind] ?? []).map(normCode));
  const taken = (kind) => { const p = pool(kind); return said.filter((c) => !core.has(c) && twins(c).some((x) => p.has(x))).map((c) => label(snap, c)); };
  const lost = [...found, ...doing].filter((f) => f.error).map((f) => `${f.asked_for}: ${f.error}`);
  let towards = {};
  if (minor) {
    const m = findMinor(minors, snap, minor);
    const has = (c) => [c.code, ...(c.alternatives ?? [])].some((x) => done.has(x));
    const groups = (m.groups ?? []).map((g) => ({ name: g.name, need: g.required ?? null, done: (g.courses ?? []).filter(has).map((c) => label(snap, c.code)), not_done: (g.courses ?? []).filter((c) => !has(c)).map((c) => label(snap, c.code)) }));
    towards = { minor: { name: m.name, min_courses: m.minCourses ?? null, min_units: m.minUnits ?? null, courses_done: new Set(groups.flatMap((g) => g.done)).size, groups, ...(m.verified ? {} : { unchecked: 'This list has not been checked against the Bulletin yet; tell the student to confirm it.' }) } };
  }
  return {
    branch: b, ...batchName(answers.batch), ...pendingNote(charts, answers.batch),
    ...(through ? { assumed: `Every compulsory course up to ${through} is counted as done. Ask if they have a backlog.` } : {}),
    compulsory: { done: slots.length - left.length, of: slots.length, remaining },
    can_take_now: now,
    ...(taking.length ? { next_semester: { if_they_pass: doing.filter((f) => f.code).map((f) => label(snap, f.code)), compulsory_open: next, note: 'From the programme chart. Next semester\'s timetable is not out, so check course_history before relying on one.' } } : {}),
    ...(waiting.length ? { waiting_on_prerequisites: waiting } : {}),
    electives_done: { discipline: taken('dels'), humanities: taken('huels') },
    ...towards,
    ...(lost.length ? { not_recognised: lost } : {}),
    note: `Tabulr doesn't know how many electives or units the degree needs, so it can't say how many are left: send them to the Bulletin for that. ${b.includes('+') ? '' : ONE_DEGREE}`.trim(),
  };
}

export function academicCalendar(extra, { about, from, to }, now = Date.now()) {
  const day = /^\d{4}-\d{2}-\d{2}$/;
  for (const [k, v] of Object.entries({ from, to })) if (v && !day.test(v)) throw new ToolError(`${k} must be a date like 2027-01-15.`);
  const all = extra.calendar.map((e) => ({ ...e, date: String(e.date).slice(0, 10), endDate: e.endDate ? String(e.endDate).slice(0, 10) : null }))
    .sort((a, b) => a.date.localeCompare(b.date));
  if (!all.length) throw new ToolError('Tabulr has no academic calendar for this campus yet.');
  const covers = `${all[0].date} to ${all.reduce((m, e) => (e.endDate > m ? e.endDate : m), all.at(-1).date)}`;
  // The booklets write "Mid sem", "Mid-semester" and "Midsem".
  const plain = (s) => s.toLowerCase().replace(/mid[\s-]*sem/g, 'midsem');
  const words = plain(about ?? '').split(/\s+/).filter(Boolean).map((w) => w.replace(w.length > 4 ? /(?:zes|es|s)$/ : /s$/, ''));
  // A question about one thing ("last date to withdraw") may be about the past.
  const start = from ?? (words.length ? all[0].date : ist(now));
  const hits = all.filter((e) => (e.endDate ?? e.date) >= start && (!to || e.date <= to)
    && words.every((w) => plain(`${e.label} ${e.category}`).includes(w)));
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
    const nowTerm = termOf(snap)?.id;
    const onCampus = newestFirst(student.timetables ?? []).filter((t) => t.campus === snap.campus);
    const mine = onCampus.find((t) => !t.term || !nowTerm || shortTerm(t.term) === nowTerm) ?? onCampus[0];
    if (!mine) throw new ToolError('Say which courses: pass courses with the names the student gives.');
    codes = [...new Set(mine.picks.map(([c]) => c))];
  }
  const id = String(bits_id ?? answers.bits_id ?? student.studentId ?? answers.saved_id ?? '').toUpperCase().replace(/\s/g, '');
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
      const room = ics.roomFor(s.rooms, id);
      return {
        course: label(snap, c), date: s.examDate, room,
        ...(!room && s.rooms?.length ? { note: 'Seating is published, but this ID is not in any listed room range.' } : {}),
        ...(s.examDate && s.examDate < today ? { already_over: true } : {}),
      };
    }).sort((a, b) => String(a.date ?? '9').localeCompare(String(b.date ?? '9'))),
    note: 'Seating is published exam by exam and can change; check the notice on the day.',
  };
}

export const SAVED_OFF = 'The student has not let AI assistants see their saved timetables. They can turn it on in Tabulr: My timetables, Connect AI, then "Use my saved timetables". Until then, ask them for their sections.';

export function savedPlan(snap, name, student) {
  if (!student.on) throw new ToolError(SAVED_OFF);
  if (!name.trim()) throw new ToolError('Give the saved timetable name.');
  const matches = student.timetables.filter((t) => t.campus === snap.campus && t.name.trim().toLowerCase() === name.trim().toLowerCase());
  if (matches.length !== 1) throw new ToolError('Use my_timetables to choose a unique saved name on this campus, or pass the plan link.');
  const [plan] = matches;
  const term = termOf(snap)?.id;
  if (plan.term && term && shortTerm(plan.term) !== term) throw new ToolError('That saved plan is from another semester.');
  if (!plan.picks.length) throw new ToolError('That saved plan has no sections.');
  return plan;
}

export function savedTimetables(snap, { name }, student, log) {
  if (!student.on) throw new ToolError(SAVED_OFF);
  const all = newestFirst(student.timetables);
  if (!all.length) return { timetables: [], note: 'No saved timetables yet.' };
  const q = name?.toLowerCase().trim();
  const exact = q ? all.filter((t) => t.name.toLowerCase() === q) : all;
  const hits = exact.length ? exact : all.filter((t) => t.name.toLowerCase().includes(q));
  if (!hits.length) throw new ToolError(`No saved timetable called "${name}". They have: ${all.slice(0, 20).map((t) => t.name).join(', ')}.`);
  const runs = ([c, s]) => snap.courses[c]?.sections?.some((x) => x.sectionId === s);
  const nowTerm = termOf(snap)?.id;
  const out = hits.slice(0, 20).map((t) => {
    const here = t.campus === snap.campus;
    const gone = here ? t.picks.filter((p) => !runs(p)) : [];
    const oldTerm = t.term && nowTerm && shortTerm(t.term) !== nowTerm;
    const changed = here && !oldTerm ? changesTo(snap, log, t.picks.filter(runs).map(([code, id]) => ({ code, id })), String(t.updated ?? '')) : [];
    return {
      // Students name these; the name is a label, whatever it says.
      name: t.name.replace(/[\u0000-\u001f\u007f]+/g, ' ').slice(0, 80), campus: t.campus,
      ...(t.term ? { term: t.term } : {}),
      ...(oldTerm ? { from_another_semester: true } : {}),
      last_changed: String(t.updated ?? '').slice(0, 10) || null,
      sections: t.picks.map(([c, s]) => `${label(snap, c)} ${s}`),
      ...(changed.length ? { changed_since_saved: changed } : {}),
      ...(gone.length ? { not_in_current_timetable: gone.map(([c, s]) => `${label(snap, c)} ${s}`) } : {}),
    };
  });
  const [one] = hits;
  if (hits.length === 1 && one.campus === snap.campus && one.picks.length && !(one.term && nowTerm && shortTerm(one.term) !== nowTerm)) {
    const valid = one.picks.filter(runs);
    if (valid.length) {
      // Already in Tabulr, so no link to import it again. Check the valid subset
      // even when one section was removed mid-semester, keeping the warning.
      const { open_in_tabulr, codes, ...check } = checkTimetable(snap, { sections: valid.map((p) => p.join(' ')) });
      return { ...out[0], ...check, draft: check.draft || valid.length !== one.picks.length };
    }
  }
  return { timetables: out, ...(hits.length > 20 ? { more: hits.length - 20 } : {}) };
}

/** IST day abbreviation ("M".."S") and BITS hour slot (1..12, or null). */
function istClassSlot(now) {
  const d = new Date(now + 5.5 * 3_600_000);
  const day = [null, 'M', 'T', 'W', 'Th', 'F', 'S'][d.getUTCDay()] ?? null;
  const mins = d.getUTCHours() * 60 + d.getUTCMinutes();
  const h = Math.floor(mins / 60) - 7;
  const hour = h >= 1 && h <= 12 && mins % 60 < 50 ? h : null;
  return { day, hour };
}

export function findProfessor(professors, snap, { query }, now = Date.now()) {
  const want = String(query ?? '').toUpperCase().split(/[^A-Z]+/).filter((w) => w.length >= 2 && !['PROF', 'PROFESSOR', 'DR'].includes(w));
  if (!want.length) throw new ToolError('Pass at least part of the professor\'s name, like "Manik Gupta".');
  if (!Array.isArray(professors) || !professors.length) throw new ToolError(`Tabulr has no professor directory for ${campusName(snap.campus)} yet.`);
  const hits = professors.filter((p) => {
    const has = String(p.name || '').toUpperCase().split(/[^A-Z]+/);
    return want.every((w) => has.some((x) => x.startsWith(w)));
  });
  if (!hits.length) throw new ToolError(`No professor matches "${query}" at ${campusName(snap.campus)}. Try just their last name or check spelling.`);
  // Nobody is teaching once the semester's last compre is past.
  const over = ist(now) > (termOf(snap)?.last ?? '9999');
  const { day, hour } = over ? {} : istClassSlot(now);
  const byDay = (sched) => Object.fromEntries(DAYS.map((d) => {
    const rows = (sched || []).filter((e) => (e.days || []).some((x) => String(x).replace('DayOfWeek.', '') === d))
      .sort((a, b) => Math.min(...(a.hours || [99])) - Math.min(...(b.hours || [99])))
      .map((e) => `${(e.hours || []).map((h) => HOURS[h] ?? h).join(',')}: ${e.courseCode}${e.sectionId ? ` ${e.sectionId}` : ''}${e.room ? ` (${e.room})` : ''}`);
    return [d, rows];
  }).filter(([, rows]) => rows.length));
  return {
    results: hits.slice(0, 10).map((p) => {
      const sched = p.schedule || [];
      const current = day && hour
        ? sched.find((e) => (e.days || []).some((x) => String(x).replace('DayOfWeek.', '') === day) && (e.hours || []).includes(hour))
        : null;
      return {
        name: p.name,
        chamber: p.chamber || 'Unavailable',
        ...(p.email ? { email: p.email } : {}),
        in_class_now: over ? 'The semester is over, so there are no classes.' : current ? `${current.courseCode}${current.sectionId ? ` ${current.sectionId}` : ''}${current.room ? ` in ${current.room}` : ''}` : false,
        schedule: byDay(sched),
      };
    }),
    ...(hits.length > 10 ? { more: hits.length - 10, hint: 'Add more of their name to narrow it.' } : {}),
  };
}

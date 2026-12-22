// What moved between two uploads of one semester's timetable. The snapshot
// refresh records it, so check_timetable can tell a student their lab moved.

import { label } from './names.js';
import { examDay, shortDay, termOf, times } from './tools.js';

const KEPT = 30; // updates on record; a semester sees far fewer
const tight = (id) => String(id).replace(/\s+/g, '');
const flat = (s) => String(s ?? '').replace(/\s+/g, ' ').trim();
const facts = (s) => ({ time: times(s).sort().join('; '), room: flat(s.room), instructor: flat(s.instructor) });

/** {code: {gone} or {midsem, compre, sections: {id: {gone} or {time, room, instructor}}}}, each change as [was, now]. */
function diff(before, after) {
  const out = {};
  for (const [code, a] of Object.entries(before.courses)) {
    const b = after.courses[code];
    if (!b) { out[code] = { gone: true }; continue; }
    const row = {};
    for (const [kind, field] of [['midsem', 'mid_sem_exam'], ['compre', 'end_sem_exam']]) {
      const pair = [examDay(a[field], before.campus), examDay(b[field], after.campus)];
      if (pair[0] !== pair[1]) row[kind] = pair;
    }
    const now = new Map((b.sections || []).map((s) => [tight(s.sectionId), s]));
    const sections = {};
    for (const s of a.sections || []) {
      const id = tight(s.sectionId);
      if (!now.has(id)) { sections[id] = { gone: true }; continue; }
      const was = facts(s), is = facts(now.get(id));
      const moved = Object.keys(was).filter((k) => was[k].toUpperCase() !== is[k].toUpperCase());
      if (moved.length) sections[id] = Object.fromEntries(moved.map((k) => [k, [was[k], is[k]]]));
    }
    if (Object.keys(sections).length) row.sections = sections;
    if (Object.keys(row).length) out[code] = row;
  }
  return out;
}

/**
 * The campus's [log] ({term, updates}, or null) after an upload turned
 * [before] into [after], or null when there is nothing to write. A new
 * semester starts it afresh: its sections are other classes.
 */
export function recordChanges(log, before, after, { on, version }) {
  const term = termOf(after)?.id;
  if (!term) return null;
  // Running twice for one upload must not record it twice.
  const kept = log?.term === term ? log.updates.filter((u) => u.version !== version) : [];
  const courses = termOf(before)?.id === term ? diff(before, after) : {};
  if (!Object.keys(courses).length) return log && log.term !== term ? { term, updates: [] } : null;
  return { term, updates: [...kept, { on, version, courses }].slice(-KEPT) };
}

const current = (snap, log) => (log?.term && log.term === termOf(snap)?.id ? log.updates ?? [] : []);

/** Uploads are stamped in UTC; the app and admin edits write IST without a zone. */
const moment = (s) => (s ? Date.parse(/(?:Z|[+-]\d\d:?\d\d)$/i.test(s) || !s.includes('T') ? s : `${s}+05:30`) || 0 : 0);

/** What changed for [picks] ({code, id}) since the ISO time [since], in words. */
export function changesTo(snap, log, picks, since = '') {
  const updates = current(snap, log).filter((u) => moment(String(u.on)) > moment(String(since)));
  const out = [];
  const tell = (name, what, pairs) => {
    // Moved and moved back is no change.
    const [was, now, on] = [pairs[0]?.[0][0], pairs.at(-1)?.[0][1], pairs.at(-1)?.[1]];
    if (pairs.length && was !== now) out.push(`${name}: ${what} was ${was || 'blank'}, now ${now || 'blank'} (timetable update of ${shortDay(on)})`);
  };
  const seen = (get) => updates.map((u) => [get(u.courses), u.on]).filter(([pair]) => pair);
  for (const code of new Set(picks.map((p) => p.code))) {
    for (const kind of ['midsem', 'compre']) tell(label(snap, code), kind, seen((c) => c[code]?.[kind]));
    for (const p of picks.filter((x) => x.code === code)) {
      for (const what of ['time', 'room', 'instructor']) tell(`${label(snap, code)} ${tight(p.id)}`, what, seen((c) => c[code]?.sections?.[tight(p.id)]?.[what]));
    }
  }
  return out;
}

/** " It was removed ..." for a section that used to be there, or "". */
export function removedNote(snap, log, code, id) {
  const hit = current(snap, log).findLast((u) => u.courses[code]?.gone || u.courses[code]?.sections?.[tight(id)]?.gone);
  return hit ? ` It was removed in the timetable update of ${shortDay(hit.on)}.` : '';
}

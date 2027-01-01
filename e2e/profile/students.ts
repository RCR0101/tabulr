import { FIRESTORE, put, student } from '../compat/seed';

/**
 * Students with different amounts in their account, for finding what only
 * breaks when there is nothing, or a great deal.
 */
export type Level = 'empty' | 'normal' | 'heavy';
type Picked = { courseCode: string; sectionId: string; section: object };

const now = '2026-12-24T00:00:00.000Z';
const timetable = (id: string, name: string, selectedSections: Picked[], more: object = {}) => ({
  id, name, createdAt: now, updatedAt: now, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [], selectedSections, ...more,
});
const plan = (id: string, key: string, rows: string[]) =>
  put(`users/${id}H/student_plans/${Buffer.from(`hyderabad.${key}`).toString('base64url')}`, { revision: 1, rows });

/** [weeks] are clash-free; [codes] are courses running now, the first ones on the first week. */
export async function fill(id: string, level: Level, weeks: Picked[][], codes: string[], titles: Record<string, string> = {}) {
  await student(id);
  const at = `users/${id}H`;
  if (level === 'empty') {
    // As it is after the first visit: nothing made yet.
    await fetch(`${FIRESTORE}/v1/projects/demo-tabulr/databases/(default)/documents/${at}/timetables/t1`, { method: 'DELETE', headers: { Authorization: 'Bearer owner' } });
    return;
  }
  await put(`${at}/timetables/t1`, { timetableData: timetable('t1', 'Plan A', weeks[0], { updatedAt: '2026-12-31T10:00:00.000Z' }) });
  if (level === 'normal') return;

  await put(`${at}/profile/data`, { studentId: '2023B4A70123H', primaryBranch: 'B4', secondaryBranch: 'A7', currentSemester: '4-2', joinYear: null });
  await put('reference/branches/data/B4', { branch_code: 'B4', dels: codes.slice(20, 30), huels: codes.slice(30, 36), cdcs: { '2-2': codes.slice(0, 4), '3-2': codes.slice(4, 8), '4-2': codes.slice(8, 11) }, updated_at: now });
  const names = ['Plan B', 'if CS F303 fills up', 'No 8 AMs', 'A very long name for a timetable that was typed on a laptop and never shortened again',
    'friday off', 'with minor', 'PS backup', 'thesis', 'Copy of Plan A', 'Copy of Copy of Plan A', 'final', 'final final', 'use this one', 'DEL heavy', 'light'];
  for (const [i, name] of names.entries()) await put(`${at}/timetables/h${i}`, { timetableData: timetable(`h${i}`, name, weeks[i % weeks.length]) });
  // Two courses at one hour, a week from last semester, and one with nothing on it.
  const clash = { ...(weeks[0][0] as any), courseCode: weeks[1].find((s) => s.courseCode !== weeks[0][0].courseCode)!.courseCode };
  await put(`${at}/timetables/clash`, { timetableData: timetable('clash', 'Clashing on purpose', [...weeks[0], clash]) });
  await put(`${at}/timetables/old`, { timetableData: timetable('old', 'Last semester', weeks[0].slice(0, 3), { term: '2026-2027_sem1' }) });
  await put(`${at}/timetables/blank`, { timetableData: timetable('blank', 'Nothing yet', []) });

  const grades = ['A', 'A-', 'B', 'B-', 'C', 'C-', 'D', 'NC', 'GD'];
  for (const [s, sem] of ['1-1', '1-2', '2-1', '2-2', '3-1', '3-2', 'ST 1', '4-1'].entries()) {
    const courses = Array.from({ length: sem === 'ST 1' ? 1 : 7 }, (_, i) => {
      const code = codes[(40 + s * 7 + i) % codes.length];
      return { courseCode: code, courseTitle: titles[code] ?? `Course ${code}`, credits: 3, courseType: 'Normal', grade: grades[(s * 3 + i) % grades.length] };
    });
    // The worker that encrypts these is faked as an echo.
    await put(`${at}/cgpa_semesters/${sem}`, { encryptedData: JSON.stringify({ semesterName: sem, courses }), encryptionVersion: 2, lastUpdated: new Date(now) });
  }
  const days = ['M', 'T', 'W', 'Th', 'F', 'S'];
  await put(`${at}/calendar_prefs/data`, { customEvents: Array.from({ length: 24 }, (_, i) => ({
    id: `e${i}`, title: ['Gym', 'Club meeting', 'Lab report', 'Mess duty', 'Placement talk on a very long subject indeed', 'Call home'][i % 6], description: i % 3 ? '' : 'Bring the file',
    type: 'custom', professorId: null, professorName: null, day: `DayOfWeek.${days[i % 6]}`, hour: 1 + (i * 5) % 12, durationHours: 1 + (i % 3),
  })) });
  const mine = weeks[0].map((s) => s.courseCode);
  for (let i = 0; i < 40; i++) {
    const day = new Date(Date.now() + (i - 12) * 86_400_000);
    await put(`announcements/heavy-${i}`, {
      title: ['Quiz in class', 'Lab moved to another room', 'No class', 'Assignment due', 'Extra class for everyone who missed the last two because of the fest'][i % 5], description: i % 2 ? '' : 'Chapters 1 to 3. Closed book.',
      courseCode: mine[i % mine.length], sectionId: i % 3 ? '' : 'L1', campus: 'hyderabad', eventDate: day, startTime: i % 4 ? { hour: 8 + (i % 9), minute: 0 } : null, endTime: null,
      authorUid: i % 7 ? 'f20230001H' : `${id}H`, authorName: 'Classmate', upvotes: i % 5, downvotes: 0, createdAt: new Date(now), source: { type: 'none' }, confidence: 'fairly_sure',
      disputeState: i % 11 ? 'undisputed' : 'disputed', totalFlagWeight: 0, topFlagReason: i % 11 ? null : 'The date is wrong', topFlagCounterSource: null, correctionText: null, correctionSource: null,
      verificationState: ['unverified', 'community_verified', 'contested', 'partially_verified'][i % 4], confirmWeight: 0, denyWeight: 0, confirmCount: i % 6, denyCount: i % 3,
    });
  }
  const version = (name: string, at_: string, week: Picked[]) => JSON.stringify([name, at_, timetable('t1', 'Plan A', week)]);
  await plan(id, 'draft.t1', [version('Recovered draft', '2026-12-31T10:00:00.000Z', weeks[0].slice(1))]);
  await plan(id, 'checkpoints.t1', [version('Before registration', '2026-12-28T10:00:00.000Z', weeks[1]), version('With electives', '2026-12-20T10:00:00.000Z', weeks[0].slice(0, 2))]);
}

/** Grades come back as they were sent. */
export const echoGrades = async (r: any) => {
  const headers = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type' };
  if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 204, headers });
  let body: any; try { body = r.request().postDataJSON(); } catch { /* not the grades */ }
  if (!body?.action) return r.abort();
  return r.fulfill({ status: 200, headers, contentType: 'application/json', body: JSON.stringify(body.items ? { results: body.items.map((result: string) => ({ ok: true, result })) } : { result: body.data }) });
};

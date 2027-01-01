/** Fake campus data for the local Firestore emulator. Nothing here is real. */
/** Another pair of emulators can run beside the tests', on ports of its own. */
export const FIRESTORE = process.env.E2E_FIRESTORE ?? 'http://127.0.0.1:8181', AUTH = process.env.E2E_AUTH ?? 'http://127.0.0.1:9199';
const BASE = FIRESTORE + '/v1/projects/demo-tabulr/databases/(default)/documents';

const value = (v: unknown): object => {
  if (v === null) return { nullValue: null };
  if (v instanceof Date) return { timestampValue: v.toISOString() };
  if (typeof v === 'string') return { stringValue: v };
  if (typeof v === 'boolean') return { booleanValue: v };
  if (typeof v === 'number') return Number.isInteger(v) ? { integerValue: String(v) } : { doubleValue: v };
  if (Array.isArray(v)) return { arrayValue: { values: v.map(value) } };
  return { mapValue: { fields: fields(v as object) } };
};
const fields = (o: object) => Object.fromEntries(Object.entries(o).map(([k, v]) => [k, value(v)]));

export async function put(path: string, data: object) {
  const r = await fetch(`${BASE}/${path}`, {
    method: 'PATCH',
    headers: { 'Content-Type': 'application/json', Authorization: 'Bearer owner' },
    body: JSON.stringify({ fields: fields(data) }),
  });
  if (!r.ok) throw new Error(`seed ${path}: ${r.status} ${await r.text()}`);
}

const TITLES: [string, string][] = [
  ['CS F211', 'DATA STRUCTURES & ALGO'], ['CS F212', 'DATABASE SYSTEMS'],
  ['CS F241', 'MICROPROC & INTERFACING'], ['BITS F225', 'ENVIRONMENTAL STUDIES'],
  ['HSS F222', 'LINGUISTICS'], ['HSS F235', 'INTRODUCTORY PHILOSOPHY'],
  ['GS F211', 'MODERN POLITICAL CONCEPTS'], ['CS F320', 'FOUNDATIONS OF DATA SCI'],
];
const DAYS = [['M', 'W', 'F'], ['T', 'Th', 'S']];

export default async function seed() {
  // Playwright only waits for Firestore; sign-in starts a moment later.
  for (let i = 0; !(await fetch(AUTH).catch(() => null)); i++) {
    if (i > 60) throw new Error('the sign-in emulator never started');
    await new Promise((r) => setTimeout(r, 500));
  }
  const now = '2026-12-24T00:00:00.000Z';
  const courses = TITLES.map(([code], i) => ({
    __code: code, _docId: code.replace(' ', '_'), course_code: code, total_credits: 3, lecture_credits: 3, practical_credits: 0,
    mid_sem_exam: { date: `2027-03-${String(8 + (i % 6)).padStart(2, '0')}T00:00:00.000Z`, timeSlot: `TimeSlot.MS${(i % 4) + 1}` },
    end_sem_exam: { date: `2027-05-${String(3 + i).padStart(2, '0')}T00:00:00.000Z`, timeSlot: i % 2 ? 'TimeSlot.AN' : 'TimeSlot.FN' },
    sections: [1, 2].map((n) => ({
      sectionId: `L${n}`, type: 'SectionType.L', instructor: `Test Teacher ${i}${n}`, room: `F10${n}`,
      schedule: [{ days: DAYS[(i + n) % 2].map((d) => `DayOfWeek.${d}`), hours: [1 + ((i + n) % 9)] }],
    })),
  }));
  const master = TITLES.map(([course_code, title]) => ({ course_code, title, credits: 3, credit_hours: 0, type: 'Normal' }));
  const at = 'campuses/hyderabad';
  await put(`${at}/metadata/current`, { version: '1', lastUpdated: now, totalCourses: courses.length, campus: 'Hyderabad', campusCode: 'hyderabad' });
  await put(`${at}/catalog/timetable`, { version: '1', count: courses.length, coursesJson: JSON.stringify(courses) });
  await put(`${at}/catalog/courses_master`, { version: now, count: master.length, entriesJson: JSON.stringify(master) });
  await put(`${at}/catalog/course_history`, { version: now, terms: 0, entriesJson: '[]' });
  await put(`${at}/academicCalendar/current`, { examYear: 2027, updatedAt: now, events: [
    { date: '2027-01-07', endDate: null, dayOfWeek: 'Th', category: 'milestone', label: 'Classwork begins' }] });
  for (const c of courses) await put(`${at}/timetable/${c._docId}`, c);
  const code = (i: number) => TITLES[i][0];
  await put('reference/branches/data/A7', {
    branch_code: 'A7', dels: [code(7)], huels: [code(4), code(5), code(6)],
    cdcs: { '2-1': [], '2-2': [code(0), code(1), code(2), code(3)] }, updated_at: now,
  });
  await put(`${at}/exam_seating/CS_F211`, { exam_date: '3 May 2027', rooms: [
    { roomNo: 'F102', idFrom: '2023A7PS0001H', idTo: '2023A7PS0500H', studentCount: 40 },
    { roomNo: 'G208', idFrom: '2023A7PS0501H', idTo: '2023A7PS0999H', studentCount: 40 },
  ] });
  await put('minors/ds', { name: 'Data Science', description: '', minCourses: 2, minUnits: 6, campuses: ['hyderabad'], status: 'verified',
    groups: [{ name: 'Core', required: 2, courses: [{ code: code(0) }, { code: code(7) }] }], updatedAt: now });
  await put('reference/branches/data/_metadata', { version: '2.0.0', lastUpdated: now, branches: ['A7'] });
  await put('reference/app_config', {
    current_term: '2026-2027_sem2', mcp_off: false, maintenance: false,
    semester_dates: { semesterStart: '2027-01-07T00:00:00.000', semesterEnd: '2027-05-18T00:00:00.000', midsemStart: '2027-03-08T00:00:00.000', midsemEnd: '2027-03-15T00:00:00.000', endsemStart: '2027-05-03T00:00:00.000', endsemEnd: '2027-05-18T00:00:00.000' },
  });
}

/** Documents under a path, for checking what the app saved. */
export async function list(path: string): Promise<any[]> {
  const r = await fetch(`${BASE}/${path}`, { headers: { Authorization: 'Bearer owner' } });
  if (!r.ok) throw new Error(`list ${path}: ${r.status} ${await r.text()}`);
  return ((await r.json()) as any).documents ?? [];
}

/** By default one section is stale. Sync tests use two active sections. */
export async function student(id: string, options: { currentSections?: boolean } = {}) {
  const now = '2026-12-24T00:00:00.000Z';
  const pick = (courseCode: string, days: string[], hour: number) => ({
    courseCode, sectionId: 'L1',
    section: { sectionId: 'L1', type: 'SectionType.L', instructor: 'Test Teacher', room: 'F101', schedule: [{ days, hours: [hour] }] },
  });
  await put(`users/${id}H/settings/preferences`, { userId: `${id}H`, completedTutorials: ['onboarding_skipped', 'week_tip'], lastUpdated: now });
  await put(`users/${id}H/timetables/t1`, {
    timetableData: {
      id: 't1', name: 'Plan A', createdAt: now, updatedAt: now, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
      selectedSections: options.currentSections
        ? [pick('CS F211', ['DayOfWeek.T', 'DayOfWeek.Th', 'DayOfWeek.S'], 2),
           pick('CS F212', ['DayOfWeek.M', 'DayOfWeek.W', 'DayOfWeek.F'], 3)]
        : [pick('CS F211', ['DayOfWeek.M'], 3), pick('OLD F999', ['DayOfWeek.T'], 4)],
    },
  });
}

import compat, { put } from '../compat/seed';

const depts = ['CS', 'EEE', 'ME', 'CE', 'CHE', 'BIO', 'CHEM', 'PHY', 'MATH', 'ECON', 'HSS', 'GS', 'PHA', 'ECE', 'BITS'];
const DAYS = [['M', 'W', 'F'], ['T', 'Th', 'S'], ['M', 'W'], ['T', 'Th']];
const section = (i: number, n: number, kind: string) => ({
  sectionId: `${kind}${n}`, type: `SectionType.${kind}`, instructor: `Teacher ${(i * 7 + n) % 300}`, room: `F${100 + ((i + n) % 60)}`,
  // Tutorials and labs keep to late hours, so any six courses in a row fit together.
  schedule: [kind === 'L'
    ? { days: DAYS[(i + n) % 4].map((d) => `DayOfWeek.${d}`), hours: [1 + ((i * 3 + n * 2) % 9)] }
    : { days: [`DayOfWeek.${['M', 'T', 'W', 'Th', 'F', 'S'][(i + n) % 6]}`], hours: kind === 'P' ? [11, 12] : [10] }],
});
export const courses = Array.from({ length: 405 }, (_, i) => {
  const code = i ? `${depts[i % depts.length]} F${200 + i}` : 'CS F211'; // in the test student's timetable
  return {
    __code: code, _docId: code.replace(' ', '_'), course_code: code, total_credits: 3, lecture_credits: 3, practical_credits: 0,
    mid_sem_exam: { date: `2027-03-${String(8 + (i % 6)).padStart(2, '0')}T00:00:00.000Z`, timeSlot: `TimeSlot.MS${(i % 4) + 1}` },
    end_sem_exam: { date: `2027-05-${String(3 + (i % 14)).padStart(2, '0')}T00:00:00.000Z`, timeSlot: i % 2 ? 'TimeSlot.AN' : 'TimeSlot.FN' },
    sections: [section(i, 1, 'L'), ...(i % 2 ? [section(i, 2, 'L')] : []), ...(i % 3 ? [section(i, 1, 'T')] : []), ...(i % 5 ? [] : [section(i, 1, 'P'), section(i, 2, 'P')])],
  };
});

/** Six courses in one timetable. */
export const planner = (id: string) => put(`users/${id}H/timetables/t1`, {
  timetableData: {
    id: 't1', name: 'Plan A', createdAt: '2026-12-24T00:00:00.000Z', updatedAt: '2026-12-24T00:00:00.000Z', campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
    selectedSections: courses.slice(0, 6).flatMap((c) => ['L1', 'T1', 'P1'].flatMap((id) => {
      const s = c.sections.find((x) => x.sectionId === id);
      return s ? [{ courseCode: c.course_code, sectionId: id, section: s }] : [];
    })),
  },
});

/** A made-up campus the size of Hyderabad's: 405 courses, about 1,000 sections. */
export default async function seed() {
  await compat();
  // The catalogue also lists what isn't running: about 2,900 in all.
  const master = Array.from({ length: 2876 }, (_, i) => ({
    course_code: courses[i]?.course_code ?? `${depts[i % depts.length]} G${200 + i}`, title: `SAMPLE COURSE NUMBER ${i}`, credits: 3, credit_hours: 0, type: 'Normal',
  }));
  const at = 'campuses/hyderabad', now = '2026-12-24T00:00:01.000Z';
  await put(`${at}/catalog/timetable`, { version: '2', count: courses.length, coursesJson: JSON.stringify(courses) });
  await put(`${at}/catalog/courses_master`, { version: now, count: master.length, entriesJson: JSON.stringify(master) });
  await put(`${at}/metadata/current`, { version: '2', lastUpdated: now, totalCourses: courses.length, campus: 'Hyderabad', campusCode: 'hyderabad' });
  const code = (i: number) => courses[i].course_code;
  await put('reference/branches/data/A7', {
    branch_code: 'A7', dels: [20, 35, 50, 65].map(code), huels: [10, 25, 40].map(code),
    cdcs: { '2-1': [], '2-2': [0, 15, 30, 45].map(code) }, updated_at: now,
  });
}

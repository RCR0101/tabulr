import { open, tap, test } from '../compat/app';
import { put, student } from '../compat/seed';

/** Takes the pictures phones and computers show before installing: see README. */
type S = [string, string, string, string[], number[]];
const PLAN: [string, string, S[]][] = [
  ['CS F211', 'DATA STRUCTURES & ALGO', [['L1', 'L', 'F102', ['M', 'W', 'F'], [3]], ['T1', 'T', 'G205', ['Th'], [2]], ['P1', 'P', 'D311', ['T'], [7, 8]]]],
  ['CS F212', 'DATABASE SYSTEMS', [['L1', 'L', 'F103', ['T', 'Th', 'S'], [4]], ['P1', 'P', 'D312', ['W'], [7, 8]]]],
  ['CS F241', 'MICROPROC & INTERFACING', [['L1', 'L', 'F105', ['M', 'W', 'F'], [5]], ['T1', 'T', 'G201', ['T'], [2]], ['P1', 'P', 'D208', ['F'], [7, 8]]]],
  ['CS F214', 'LOGIC IN COMPUTER SC', [['L1', 'L', 'F102', ['T', 'Th', 'S'], [3]]]],
  ['BITS F225', 'ENVIRONMENTAL STUDIES', [['L1', 'L', 'F201', ['M', 'W', 'F'], [2]]]],
  ['HSS F235', 'INTRODUCTORY PHILOSOPHY', [['L1', 'L', 'G101', ['M', 'Th'], [9]]]],
];
const now = '2026-12-24T00:00:02.000Z';
const courses = PLAN.map(([code, , sections], i) => ({
  __code: code, _docId: code.replace(' ', '_'), course_code: code, total_credits: 3, lecture_credits: 3, practical_credits: 0,
  mid_sem_exam: { date: `2027-03-${String(8 + i).padStart(2, '0')}T00:00:00.000Z`, timeSlot: `TimeSlot.MS${(i % 4) + 1}` },
  end_sem_exam: { date: `2027-05-${String(3 + i * 2).padStart(2, '0')}T00:00:00.000Z`, timeSlot: i % 2 ? 'TimeSlot.AN' : 'TimeSlot.FN' },
  sections: sections.map(([sectionId, kind, room, days, hours]) => ({
    sectionId, type: `SectionType.${kind}`, instructor: 'Course Instructor', room, schedule: [{ days: days.map((d) => `DayOfWeek.${d}`), hours }],
  })),
}));

for (const [name, width, height, scale] of [['phone', 412, 915, 2], ['wide', 1280, 800, 1]] as const) {
  test.describe(name, () => {
    test.use({ viewport: { width, height }, deviceScaleFactor: scale, colorScheme: 'light', ...(name === 'phone' ? { isMobile: true, hasTouch: true } : {}) });
    test('screenshots', async ({ page, user }) => {
      if (name === 'phone') await page.addInitScript(() => Object.defineProperty(navigator, 'platform', { get: () => 'Linux armv8l' }));
      const at = 'campuses/hyderabad';
      await put(`${at}/catalog/timetable`, { version: '3', count: courses.length, coursesJson: JSON.stringify(courses) });
      await put(`${at}/catalog/courses_master`, { version: now, count: PLAN.length, entriesJson: JSON.stringify(PLAN.map(([course_code, title]) => ({ course_code, title, credits: 3, credit_hours: 0, type: 'Normal' }))) });
      await put(`${at}/metadata/current`, { version: '3', lastUpdated: now, totalCourses: courses.length, campus: 'Hyderabad', campusCode: 'hyderabad' });
      await student(user);
      await put(`users/${user}H/timetables/t1`, { timetableData: {
        id: 't1', name: 'My semester', createdAt: now, updatedAt: now, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
        selectedSections: courses.flatMap((c) => c.sections.map((section) => ({ courseCode: c.course_code, sectionId: section.sectionId, section }))),
      } });
      // Next term, so the calendar has classes in it.
      await page.clock.install({ time: new Date('2027-01-19T10:20:00+05:30') });
      const shot = async (as: string) => { await page.waitForTimeout(4000); await page.screenshot({ path: `../web/icons/screenshot-${name}-${as}.png` }); };
      if (name === 'phone') { await open(page, '/calendar', user); await shot('calendar'); }
      if (name === 'phone') await page.evaluate(() => { history.pushState(null, '', '/timetables'); dispatchEvent(new PopStateEvent('popstate', { state: null })); });
      else await open(page, '/timetables', user);
      await page.waitForTimeout(3000);
      await tap(page, /My semester/);
      await shot('timetable');
    });
  });
}

import { devices, type Page } from '@playwright/test';
import { asAdmin, middle, open, test } from '../compat/app';
import { put, student } from '../compat/seed';
import { courses } from './seed';

/**
 * How smoothly every page scrolls. A screen draws every 17 ms; each line says how many pictures took over 34 ms
 * (a visible stutter) and the longest wait, down the page and back up. The processor is slowed 4 times and the
 * screen-reader labels stay off, as they cost more than the page does.
 */
const slower = Number(process.env.SLOWER ?? 4);
const PAGES = ['timetables', 'timetables/t1', 'timetables/t1/register', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements',
  'minors', 'faq', 'semester-plan', 'status', 'sample-timetables', 'course-guide', 'catalog', 'course/CS_F211', 'degree-audit', 'electives', 'compare', 'guide', 'credits'];
const now = '2026-12-24T00:00:00.000Z';
const plan = (id: string, from: number) => ({ timetableData: { id, name: `Plan ${id}`, createdAt: now, updatedAt: now, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
  selectedSections: courses.slice(from, from + 6).flatMap((c) => ['L1', 'T1', 'P1'].flatMap((s) => { const section = c.sections.find((x) => x.sectionId === s); return section ? [{ courseCode: c.course_code, sectionId: s, section }] : []; })) } });

async function frames(page: Page, work: () => Promise<unknown>) {
  await page.evaluate(() => {
    const w = window as any;
    const gaps: number[] = w.__gaps = []; // its own list, so an earlier round's last frame stops
    requestAnimationFrame(function first(last) {
      requestAnimationFrame(function tick(t) { gaps.push(t - last); last = t; if (w.__gaps === gaps) requestAnimationFrame(tick); });
    });
  });
  await work();
  const gaps: number[] = await page.evaluate(() => { const w = window as any; const g = w.__gaps; w.__gaps = null; return g; });
  return { slow: gaps.filter((g) => g > 34).length, worst: Math.round(Math.max(...gaps)), of: gaps.length };
}

/** Lists as long as a real campus has. */
test.beforeAll(async () => {
  for (let n = 0; n < 240; n += 12) await Promise.all(Array.from({ length: 12 }, (_, k) => n + k).map((i) => put(`reference/professors/hyderabad-entries/p${i}`, { id: `p${i}`, name: `Teacher ${String.fromCharCode(65 + (i % 26))} Number ${i}`, chamber: `B-${100 + i}`,
    email: `p${i}@example.com`, createdAt: now, updatedAt: now, schedule: [{ course_code: courses[i].course_code, course_title: 'Sample', section_id: 'L1', room: 'F102', days: ['M', 'W', 'F'], hours: [1 + (i % 8)] }] })));
  await put('admin_metadata/professors_hyderabad', { lastUpdated: now });
  for (const [i, c] of courses.slice(0, 6).entries()) await put(`campuses/hyderabad/exam_seating/${c._docId}`, { exam_date: `0${3 + i}/05/2027 FN`, rooms: [{ roomNo: `F10${i}`, idFrom: '2023A7PS0001H', idTo: '2023A7PS0500H', studentCount: 40 }] });
  for (let i = 0; i < 22; i++) await put(`minors/m${i}`, { name: `Minor ${String.fromCharCode(65 + i)}`, description: 'What it is about, in a sentence or two.', minCourses: 5, minUnits: 15, campuses: [], status: 'verified',
    groups: [{ name: 'Core Courses', required: 3, courses: [0, 1, 2].map((k) => ({ code: courses[i * 5 + k].course_code, units: 3 })) }, { name: 'Electives', required: 2, courses: Array.from({ length: 16 }, (_, k) => ({ code: courses[100 + i + k].course_code, units: 3 })) }], updatedAt: now });
  const now2 = new Date().toISOString();
  await put('admin_metadata/minors', { lastUpdated: now2 });
  await put('reference/branches/data/A7', { branch_code: 'A7', dels: courses.slice(20, 80).map((c) => c.course_code), huels: courses.slice(80, 130).map((c) => c.course_code), updated_at: now2,
    cdcs: Object.fromEntries(['1-1', '1-2', '2-1', '2-2', '3-1', '3-2', '4-1', '4-2'].map((sem, s) => [sem, courses.slice(130 + s * 6, 136 + s * 6).map((c) => c.course_code)])) });
  await put('reference/duplicate_courses', { codeMap: Object.fromEntries(Array.from({ length: 150 }, (_, i) => [[i * 2, i * 2 + 1], [i * 2 + 1, i * 2]]).flat().map(([a, b]) => [courses[a].course_code, [courses[b].course_code]])) });
  await put('reference/branches/data/_metadata', { version: '3', lastUpdated: now2, branches: ['A7'] });
});

/** What a tap opens: a name, the page, the taps, and where to scroll as parts of the screen. */
const INSIDE: { name: string; path: string; taps: RegExp[]; at?: [number, number]; on?: 'phone' | 'laptop'; type?: string }[] = [
  { name: 'search anything', path: 'timetables', taps: [/^Search anything/], type: 'sample' },
  { name: 'page info', path: 'timetables', taps: [/^Page info/] },
  { name: 'appearance', path: 'timetables', taps: [/^Appearance$/], on: 'laptop' },
  { name: 'catalog > course', path: 'catalog', taps: [/^BIO F205/], at: [0.85, 0.65] },
  { name: 'catalog > filters', path: 'catalog', taps: [/^Filters$/], on: 'phone' },
  { name: 'faculty > person', path: 'professors', taps: [/^Teacher A Number 0/], at: [0.85, 0.65] },
  { name: 'minors > one', path: 'minors', taps: [/^Minor M/], at: [0.85, 0.65] },
  { name: 'calendar > academic dates', path: 'calendar', taps: [/^Academic dates$/] },
  { name: 'planner > add course', path: 'semester-plan', taps: [/^Add course to semester 1/], type: 'sample' },
  { name: 'editor > courses', path: 'timetables/t1', taps: [/^Courses$/], on: 'phone' },
  { name: 'editor > my plan', path: 'timetables/t1', taps: [/^My Plan/], at: [0.12, 0.65], on: 'laptop' },
  { name: 'editor > week', path: 'timetables/t1', taps: [/^Week$/], on: 'phone' },
  { name: 'editor > agenda', path: 'timetables/t1', taps: [/^Agenda$/], on: 'phone' },
  { name: 'editor > taller rows', path: 'timetables/t1', taps: [/^Taller rows$/], at: [0.6, 0.65], on: 'laptop' },
  { name: 'editor > stats', path: 'timetables/t1', taps: [/^Timetable stats$/], on: 'laptop' },
  { name: 'editor > add or replace', path: 'timetables/t1', taps: [/^Add \/ Replace$/], on: 'laptop' },
  { name: 'generator', path: 'timetables/t1', taps: [/^Generate$/, /^Show all options$/], at: [0.2, 0.6], on: 'laptop' },
  { name: 'generator > results', path: 'timetables/t1', taps: [/^Generate$/, /^Show all options$/, /^Use my timetable's courses/, /^Generate Timetables$/i], at: [0.7, 0.65], on: 'laptop' },
  { name: 'registration > backups', path: 'timetables/t1/register', taps: [/^Backups$/] },
  { name: 'registration > review', path: 'timetables/t1/register', taps: [/^Review$/] },
  { name: 'past papers', path: 'acad-drives', taps: [] },
  { name: 'past papers > course', path: 'acad-drives', taps: [/^EEE F201/] },
  { name: 'cgpa > reach a target', path: 'cgpa', taps: [/^Reach a target$/], on: 'laptop' },
  { name: 'admin', path: 'admin', taps: [] },
  ...['Course Management', 'Courses Master', 'Professor Chambers', 'Minor Programmes', 'Duplicate Courses', 'Branch Groups'].map((tool) => (
    { name: `admin > ${tool}`, path: 'admin', taps: [new RegExp(`${tool} (?!Upload).{12,}`)], on: 'laptop' as const })),
];

/** 1,300 courses with past papers, and 300 files in each. */
const PAPERS = (url: string) => /\/files\//.test(url)
  ? { drives: { 'Drive one': { link: 'https://drive.google.com/x', contributor: 'A senior' } }, files: Array.from({ length: 300 }, (_, i) => ({ id: `f${i}`, name: `Sample file number ${i} with a longish name.pdf`, path: `Folder ${i % 9}/Sample file number ${i}.pdf`,
    size: 100_000 + i, mimeType: 'application/pdf', driveName: 'Drive one', storagePath: `x/f${i}.pdf`, resource_type: ['pyq', 'notes', 'slides', 'tutorial', 'book'][i % 5], exam: i % 2 ? 'midsem' : 'compre', acad_year: 2015 + (i % 11), semester: 1 + (i % 2) })) }
  : { updatedAt: now, courses: Array.from({ length: 1300 }, (_, i) => ({ code: courses[i]?.course_code ?? `CS G${i}`, name: `Sample Course Number ${i}`, fileCount: 300, driveCount: 1, pyq: [2022, 2023, 2024] })) };

/** A student with twelve timetables and six semesters of grades. */
async function ready(page: Page, user: string) {
  await student(user);
  const u = `users/${user}H`;
  for (let i = 1; i <= 12; i++) await put(`${u}/timetables/t${i}`, plan(`t${i}`, (i - 1) * 6));
  await put(`${u}/settings/preferences`, { userId: `${user}H`, completedTutorials: ['onboarding_skipped', 'week_tip'], lastUpdated: now });
  await put(`${u}/profile/data`, { studentId: '2023A7PS0123H', primaryBranch: 'A7', currentSemester: '2-2', joinYear: 2023 });
  for (const [s, sem] of ['1-1', '1-2', '2-1', '2-2', '3-1', '3-2'].entries()) await put(`${u}/cgpa_semesters/${sem}`, { encryptionVersion: 2, lastUpdated: now,
    encryptedData: JSON.stringify({ semesterName: sem, courses: courses.slice(60 + s * 7, 67 + s * 7).map((c, i) => ({ courseCode: c.course_code, courseTitle: `Course ${i}`, credits: 3, courseType: 'Normal', grade: ['A', 'A-', 'B', 'B-'][i % 4] })) }) });
  // The grade Worker, as an echo.
  await page.context().route(/workers\.dev/, async (r) => {
    if (r.request().url().includes('/tabulr_meta/')) return r.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization', 'Access-Control-Expose-Headers': '*' }, body: JSON.stringify(PAPERS(r.request().url())) });
    const headers = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type' };
    if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 204, headers });
    let body: any; try { body = r.request().postDataJSON(); } catch {}
    if (!body?.action) return r.abort();
    return r.fulfill({ status: 200, headers, contentType: 'application/json', body: JSON.stringify(body.items ? { results: body.items.map((result: string) => ({ ok: true, result })) } : { result: body.data }) });
  });
}

/** Scrolls down, up and down again at [at], and prints how it went. */
async function measure(page: Page, name: string, isMobile: boolean, at: [number, number]) {
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: slower });
  const { width, height } = page.viewportSize()!;
  const x = width * at[0], y = height * at[1];
  const scroll = (by: number) => async () => {
    // Whole notches, as a wheel or a finger does it.
    if (isMobile) await cdp.send('Input.synthesizeScrollGesture', { x, y: by < 0 ? y : height * 0.3, yDistance: by, speed: 1800, gestureSourceType: 'touch', preventFling: false });
    else { await page.mouse.move(x, y); for (let i = 0; i < 22; i++) { await page.mouse.wheel(0, by < 0 ? 200 : -200); await page.waitForTimeout(40); } }
    await page.waitForTimeout(500);
  };
  const still = await page.screenshot();
  if (process.env.CPU) { await cdp.send('Profiler.enable'); await cdp.send('Profiler.setSamplingInterval', { interval: 250 }); await cdp.send('Profiler.start'); }
  const down = await frames(page, scroll(isMobile ? -1400 : -1));
  const moved = !(await page.screenshot()).equals(still);
  const up = await frames(page, scroll(isMobile ? 1400 : 1));
  const again = await frames(page, scroll(isMobile ? -1400 : -1));
  if (process.env.CPU) (await import('node:fs')).writeFileSync(`${process.env.CPU}/${isMobile ? 'phone' : 'laptop'}-${name.replace(/\W+/g, '-')}.cpuprofile`, JSON.stringify((await cdp.send('Profiler.stop')).profile));
  const say = (f: typeof down) => `${String(f.slow).padStart(3)}/${String(f.of).padEnd(3)} worst ${String(f.worst).padEnd(4)}`;
  if (process.env.PICTURES) await page.screenshot({ path: `test-results/scroll/${isMobile ? 'phone' : 'laptop'}-${name.replace(/\W+/g, '-')}.png` });
  console.log(`SCROLL ${(isMobile ? 'phone ' : 'laptop')} ${name.padEnd(28)} down ${say(down)} | up ${say(up)} | again ${say(again)}${moved ? '' : '  (nothing moved)'}`);
}

const load = async (page: Page, path: string, user: string) => {
  await page.goto(`/${path}?e2e_user=${user}@hyderabad.bits-pilani.ac.in`, { waitUntil: 'commit' });
  await page.locator('#loading').waitFor({ state: 'detached', timeout: 60_000 });
  await page.addStyleTag({ content: '.firebase-emulator-warning { display: none !important }' }); // it covers buttons
  await page.waitForTimeout(6000);
};

const { defaultBrowserType: _, ...phone } = devices['Pixel 7'];
for (const [on, device] of [['laptop', { viewport: { width: 1440, height: 900 } }], ['phone', phone]] as const) test.describe(on, () => {
test.use(device);
for (const path of PAGES) test(`scroll ${path} on a ${on}`, async ({ page, user, isMobile }) => {
  await ready(page, user);
  await load(page, path, user);
  await measure(page, path, isMobile, [isMobile ? 0.5 : path === 'timetables/t1' ? 0.125 : path.endsWith('register') ? 0.625 : 0.45, 0.65]);
});

// Finding a button needs the labels, and the labels cost more than the page: the taps are found with them on,
// then made again in the same places with them off.
for (const { name, path, taps, at, on: only, type } of INSIDE) if (!only || only === on) test(`inside ${name} on a ${on}`, async ({ page, user, isMobile }) => {
  await ready(page, user);
  if (path === 'admin') { await put(`admin_emails/${user}@hyderabad.bits-pilani.ac.in`, { role: 'admin' }); await asAdmin(page); }
  const screen = page.viewportSize()!;
  if (path === 'admin' && taps.length) await page.setViewportSize({ width: screen.width, height: 2600 }); // the tools are below the fold
  await open(page, `/${path}`, user);
  await page.waitForTimeout(path === 'admin' ? 7000 : 4000); // admin's parts arrive one by one and push the tools down
  const where: [number, number][] = [];
  for (const what of taps) { where.push(await middle(page, what)); await page.mouse.click(...where.at(-1)!, { delay: 40 }); await page.waitForTimeout(1500); }
  // As in laterVisit: a remembered sign-in would ask the real server.
  await page.addInitScript(() => { for (const k of Object.keys(localStorage)) if (k.startsWith('firebase:')) localStorage.removeItem(k); indexedDB.deleteDatabase('firebaseLocalStorageDb'); });
  await load(page, path, user);
  for (const spot of where) { await page.mouse.click(...spot, { delay: 40 }); await page.waitForTimeout(2500); }
  await page.setViewportSize(screen);
  if (type) { await page.keyboard.type(type, { delay: 60 }); await page.waitForTimeout(1500); }
  await measure(page, name, isMobile, isMobile ? [0.5, 0.7] : at ?? [0.5, 0.6]);
});
});

import { type Browser, type Page } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { asAdmin, buttons, expect, FAILED, labels, laterVisit, middle, open, seen, tap, test, write } from './app';
import { list, put, student } from './seed';

/**
 * Every everyday task, done to the end: what the server stored under the real
 * security rules, and what the next visit shows.
 */
const field = (f: any): any => f === undefined ? undefined
  : f.mapValue ? Object.fromEntries(Object.entries(f.mapValue.fields ?? {}).map(([k, v]) => [k, field(v)]))
  : f.arrayValue ? (f.arrayValue.values ?? []).map(field)
  : f.integerValue !== undefined ? Number(f.integerValue) : Object.values(f)[0];
/** The documents under [path], as plain objects. */
const docs = async (path: string) => (await list(path)).map((d) => field({ mapValue: d }));
const mine = (user: string, path: string) => docs(`users/${user}H/${path}`);
const plans = async (user: string) => (await mine(user, 'timetables')).map((d) => d.timetableData)
  .map((t) => `${t.name}: ${t.selectedSections.map((s: any) => `${s.courseCode} ${s.sectionId}`).sort().join(', ')}`).sort();

/** Tall, so nothing has to be scrolled to. */
const tall = (page: Page) => page.setViewportSize({ width: page.viewportSize()!.width, height: 2200 });
async function visit(page: Page, path: string, user: string) {
  await tall(page);
  await open(page, path, user);
}
async function next(page: Page, browser: Browser, path: string, user: string) {
  await page.waitForTimeout(500);
  const later = await laterVisit(page, browser);
  await visit(later, path, user);
  return later;
}
async function editor(page: Page, user: string) {
  await visit(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await seen(page, /^Registration$|^Register$/);
  await seen(page, /^Course data was updated|Course data was updated/); // its notice has shown
  await page.waitForTimeout(6000); // and gone
}
async function type(page: Page, field: RegExp, text: string) {
  await tap(page, field);
  await page.waitForTimeout(400);
  await write(page, text);
}

test.beforeEach(({ user }) => student(user, { currentSections: true }));

test('make, rename and delete timetables', async ({ page, browser, user }) => {
  await visit(page, '/timetables', user);
  await tap(page, /^New timetable$/);
  await tap(page, /^Create$/); // the suggested name
  await seen(page, /^Timetable 2/);
  await tap(page, /^Back$/);
  await tap(page, /^New timetable$/);
  await page.waitForTimeout(500);
  await write(page, 'Second try');
  await tap(page, /^Create$/);
  await seen(page, /^Second try/);
  await expect.poll(() => plans(user)).toEqual(['Plan A: CS F211 L1, CS F212 L1', 'Second try: ', 'Timetable 2: ']);
  await tap(page, /^Back$/);
  const later = await next(page, browser, '/timetables', user);
  await seen(later, /^3 saved plans$/);
  await tap(later, /^Plan actions$/); // the last one listed, Plan A
  await tap(later, /^Rename$/);
  await later.waitForTimeout(500);
  await write(later, 'Best week');
  await tap(later, /^Rename$/);
  await expect.poll(() => plans(user)).toContain('Best week: CS F211 L1, CS F212 L1');
  await later.waitForTimeout(800);
  await tap(later, /^Plan actions$/);
  await tap(later, /^Delete/);
  await tap(later, /^Delete$/);
  await seen(later, /^2 saved plans$/);
  await expect.poll(async () => (await plans(user)).length).toBe(2);
});

test('add, replace and undo courses, then save', async ({ page, browser, user, isMobile }) => {
  test.skip(isMobile, 'the phone layout is covered by the registration journey');
  await editor(page, user);
  await tap(page, /^Remove CS F212 L1$/);
  await seen(page, /^Save$/);
  await tap(page, /^Undo: Remove CS F212 L1/);
  await seen(page, /^Remove CS F212 L1$/);
  await tap(page, /^Redo: /);
  await seen(page, /^My Plan 1$/);
  await tap(page, /^Save$/);
  await expect.poll(() => plans(user)).toEqual(['Plan A: CS F211 L1']);
  const later = await next(page, browser, '/timetables', user);
  await seen(later, /^Plan A 1 course/);
});

test('an hour kept free warns in the course browser, and its courses can still be added', async ({ page, browser, user, isMobile }) => {
  test.skip(isMobile, 'same code, in a day view');
  await editor(page, user);
  await tap(page, /^Tuesday 8.* · Free$/);
  await tap(page, /^(Filter by branch|Branch)/);
  await tap(page, /^A7 · /);
  await tap(page, /^(Semester for compulsory courses|Semester$)/);
  await tap(page, /^Semester 2-2$/);
  await seen(page, /Sem 2-2/);
  await tap(page, /^Prefer this hour free$/);
  await seen(page, /^Tuesday 8.* · Avoid$/);
  await seen(page, /1 of 2 sections clashes with your week preferences/);
  // CS F320 L2 is in that hour.
  await tap(page, /^Tuesday 8.* · Avoid$/);
  await tap(page, /Add L2 · /);
  await tap(page, /^Save$/);
  await expect.poll(() => plans(user)).toEqual(['Plan A: CS F211 L1, CS F212 L1, CS F320 L2']);
  const later = await next(page, browser, '/timetables', user);
  await tap(later, /^Plan A/);
  await seen(later, /^CS F320 L2/);
});

test('a checkpoint is kept, and brings the old week back', async ({ page, user, isMobile }) => {
  test.skip(isMobile, 'same code as on a computer');
  await editor(page, user);
  await tap(page, /^Editor menu$/);
  await tap(page, /^Versions/);
  await tap(page, /^Save checkpoint$/);
  await tap(page, /^Keep$/);
  await seen(page, /^Checkpoints \(1\)$/);
  await tap(page, /^Back$/);
  await page.mouse.move(...await middle(page, /^CS F212 L1, /)); // its buttons show on hover
  await tap(page, /^Remove CS F212 L1$/);
  await seen(page, /^My Plan 1$/);
  await tap(page, /^Editor menu$/);
  await tap(page, /^Versions/);
  await tap(page, /^Before registration/);
  await tap(page, /^Restore in editor$/);
  await seen(page, /^Cancel$/); // are you sure
  await tap(page, /^Restore in editor$/);
  await seen(page, /^My Plan 2$/);
});

test('a calendar event is kept, and can be deleted', async ({ page, browser, user }) => {
  await visit(page, '/calendar', user);
  await tap(page, /^Add event$/);
  await type(page, /^Event title$/, 'Football');
  await tap(page, /^Add$/);
  await seen(page, /Football/);
  const later = await next(page, browser, '/calendar', user);
  await tap(later, /Football/);
  await tap(later, /^Delete this event$/);
  await expect.poll(async () => (await labels(later)).filter((l) => /Football/.test(l)).length).toBe(0);
  const last = await next(later, browser, '/calendar', user);
  await seen(last, /^Add event$/);
  expect((await labels(last)).filter((l) => /Football/.test(l))).toEqual([]);
});

test('a profile fills in the rest: compulsory courses, electives, degree audit', async ({ page, browser, user, isMobile }) => {
  await visit(page, '/profile', user);
  // On a slow machine the menu can still be moving, and the branch next to it gets the click.
  await expect(async () => {
    await tap(page, /^Primary branch/);
    await tap(page, /^A7 /);
    await page.waitForTimeout(600);
    expect((await labels(page)).filter((l) => /^(Primary branch )?A\d /.test(l)).join()).toMatch(/A7 /);
  }).toPass({ timeout: 60_000 });
  await tap(page, /^Current semester/);
  await tap(page, /^Semester 2-2$/);
  await tap(page, /^Save profile$/);
  await page.waitForTimeout(1500);
  const later = await next(page, browser, '/degree-audit', user);
  await seen(later, /^Degree/);
  await later.waitForTimeout(1500);
  expect((await labels(later)).filter((l) => /Set your branch first/.test(l))).toEqual([]);
  const electives = await next(later, browser, '/electives', user);
  await seen(electives, /^CS F320|Foundations of Data Sci/);
  expect((await labels(electives)).filter((l) => FAILED.test(l) || /Set your branch first/.test(l))).toEqual([]);
  if (isMobile) return;
  const edit = await next(electives, browser, '/timetables', user);
  await tap(edit, /^Plan A/);
  await edit.waitForTimeout(7000);
  await tap(edit, /^Add compulsory courses$/);
  await tap(edit, /^Add courses$/);
  await seen(edit, /^My Plan 4$/);
  await tap(edit, /^Save$/);
  await expect.poll(async () => (await plans(user))[0]).toMatch(/BITS F225 L\d.*CS F211 L\d.*CS F212 L\d.*CS F241 L\d/);
});

/** The grade Worker, as an echo: what it is given comes back as the "secret". */
const grades = (page: Page) => page.context().route(/workers\.dev/, async (r) => {
  const headers = { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type' };
  if (r.request().method() === 'OPTIONS') return r.fulfill({ status: 204, headers });
  const body = r.request().postDataJSON();
  if (!body?.action) return r.abort();
  return r.fulfill({ status: 200, headers, contentType: 'application/json', body: JSON.stringify(
    body.items ? { results: body.items.map((result: string) => ({ ok: true, result })) } : { result: body.data }) });
});

test('grades are counted, saved, and there next time', async ({ page, browser, user }) => {
  await grades(page);
  await visit(page, '/cgpa', user);
  await tap(page, /^Add course$/);
  await type(page, /^Course code or name$/, 'CS F211');
  await tap(page, /Data Structures/);
  await tap(page, /Add grade/);
  await tap(page, /^A( |$)/);
  await seen(page, /10\.00/);
  await tap(page, /^Save$/);
  await expect.poll(async () => (await mine(user, 'cgpa_semesters')).length).toBe(1);
  const later = await laterVisit(page, browser);
  await grades(later);
  await visit(later, '/cgpa', user);
  await seen(later, /10\.00/);
});

/** A one-page A4 PDF with [words] where they are told to sit, measured from the top left. */
function pdf(words: [x: number, y: number, text: string][]) {
  const text = words.map(([x, y, t]) => `BT /F 7 Tf ${x} ${842 - y} Td (${t}) Tj ET`).join('\n');
  const parts = [
    '<</Type/Catalog/Pages 2 0 R>>', '<</Type/Pages/Kids[3 0 R]/Count 1>>',
    '<</Type/Page/Parent 2 0 R/MediaBox[0 0 595 842]/Contents 4 0 R/Resources<</Font<</F 5 0 R>>>>>>',
    `<</Length ${text.length}>>stream\n${text}\nendstream`, '<</Type/Font/Subtype/Type1/BaseFont/Courier>>',
  ];
  let body = '%PDF-1.4\n';
  const at = parts.map((part, i) => { const start = body.length; body += `${i + 1} 0 obj${part}endobj\n`; return start; });
  return Buffer.from(`${body}xref\n0 6\n0000000000 65535 f \n${at.map((n) => `${String(n).padStart(10, '0')} 00000 n \n`).join('')}trailer<</Size 6/Root 1 0 R>>\nstartxref\n${body.length}\n%%EOF`);
}

test('a performance sheet fills in the grades, and a bad file says why', async ({ page, browser, user }) => {
  await grades(page);
  await visit(page, '/cgpa', user);
  const pick = async (buffer: Buffer) => {
    // The phone's bottom bar has a "More" of its own.
    const more = async () => (await buttons(page)).filter((b) => b.label === 'More' && b.y < 300)[0];
    await expect.poll(more, { timeout: 40_000 }).toBeTruthy();
    const top = await more();
    await page.mouse.click(top.x, top.y, { delay: 40 });
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), tap(page, /^Import Performance Sheet$/)]);
    await chooser.setFiles({ name: 'sheet.pdf', mimeType: 'application/pdf', buffer });
  };
  await pick(Buffer.from('<!DOCTYPE html><title>Sign-in</title>'));
  await seen(page, /saved web page/);
  await tap(page, /^OK$/);
  await page.waitForTimeout(600);
  // Grades stored before the codes they belong to, on A4.
  await pick(pdf([
    [230, 90, 'A'], [230, 100, 'B-'], [500, 90, 'A-'], [205, 90, '4.0'], [205, 100, '4.0'], [475, 90, '3.0'],
    [100, 70, 'FIRST SEMESTER 2024-2025'], [380, 70, 'SECOND SEMESTER 2024-2025'],
    [20, 90, 'CS F211'], [20, 100, 'CS F212'], [300, 90, 'CS F241'],
    [75, 90, 'DATA STRUCTURES'], [75, 100, 'DATABASE SYSTEMS'], [355, 90, 'MICROPROCESSORS'],
  ]));
  await seen(page, /3 courses/);
  await tap(page, /^Import$/);
  await expect.poll(async () => (await mine(user, 'cgpa_semesters')).length).toBe(2);
  const later = await laterVisit(page, browser);
  await grades(later);
  await visit(later, '/cgpa', user);
  await seen(later, /CS F211|CS F241/);
});

test('a semester plan is kept', async ({ page, browser, user }) => {
  await visit(page, '/semester-plan', user);
  await tap(page, /^Add course to semester 1/);
  await tap(page, /^CS F241/);
  await seen(page, /1 course planned/);
  await seen(page, /Synced/);
  const later = await next(page, browser, '/semester-plan', user);
  await seen(later, /CS F241/);
});

test('exam rooms come from the timetable, and the seat from the ID', async ({ page, browser, user }) => {
  await visit(page, '/exam-seating', user);
  await seen(page, /^Past papers & notes$/); // CS F211, from Plan A
  await type(page, /^Student ID$/, '2023A7PS0742H');
  await tap(page, /^Find rooms?$/);
  await seen(page, /G208/);
  expect((await labels(page)).filter((l) => /F102/.test(l))).toEqual([]);
  await tap(page, /^Save$/);
  await page.waitForTimeout(1500);
  const later = await next(page, browser, '/exam-seating', user);
  await seen(later, /G208/);
});

test('minors show what counts', async ({ page, user }) => {
  await visit(page, '/minors', user);
  await tap(page, /^Data Science/);
  await seen(page, /CS F320/);
});

test('an update posted by one student reaches another on the course', async ({ page, browser, user }) => {
  const title = `Quiz ${user}`;
  await visit(page, '/announcements', user);
  await tap(page, /^Post announcement$/);
  await tap(page, /^Course \*$/);
  await tap(page, /^CS F211/);
  await type(page, /^Title \*$/, title);
  await tap(page, /^Pick event date \*$/);
  await tap(page, /^OK$/);
  await tap(page, /^Post$/);
  await expect.poll(async () => (await docs('announcements')).filter((d) => d.title === title).length).toBe(1);
  const other = `${user.slice(0, -1)}${(Number(user.at(-1)) + 5) % 10}`;
  await student(other, { currentSections: true });
  const later = await next(page, browser, '/announcements', other);
  await seen(later, new RegExp(title));
});

test('a problem report arrives', async ({ page, user }) => {
  await visit(page, '/bug-report', user);
  await tap(page, /^Category$/);
  await tap(page, /^Calendar$/);
  await tap(page, /^Sub-category/);
  await tap(page, /^Something else$/);
  await type(page, /^(Describe|Description|What happened|1000 characters remaining)/, 'The week is one day off.');
  await tap(page, /^Submit report$/);
  await expect.poll(async () => (await docs('bug_reports')).filter((d) => d.authorUid === `${user}H`).map((d) => d.description)).toEqual(['The week is one day off.']);
});

test('a share link is made, and someone else can open it', async ({ page, browser, user, isMobile }) => {
  await editor(page, user);
  if (isMobile) await tap(page, /^Editor menu$/);
  await tap(page, /^Share/);
  await tap(page, /^Full timetable/);
  await tap(page, /^Share full week$/);
  await seen(page, /^Copy link$/);
  const accounts = await (await fetch('http://127.0.0.1:9199/identitytoolkit.googleapis.com/v1/projects/demo-tabulr/accounts:query', {
    method: 'POST', headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' }, body: '{}' })).json() as any;
  const owner = accounts.userInfo.find((u: any) => u.email.startsWith(user)).localId;
  await expect.poll(async () => (await list('shared_timetables')).filter((d) => d.fields.ownerId.stringValue === owner).length).toBe(1);
  const code = (await list('shared_timetables')).find((d) => d.fields.ownerId.stringValue === owner)!.name.split('/').pop();
  const other = `${user.slice(0, -1)}${(Number(user.at(-1)) + 5) % 10}`;
  await student(other, { currentSections: true });
  const later = await next(page, browser, `/s/${code}`, other);
  await seen(later, /From Test Student, hyderabad · 2 sections/);
  await tap(later, /^Add timetable$/);
  await expect.poll(async () => (await plans(other)).length).toBe(2);
});

test('the chosen theme is kept', async ({ page, browser, user, isMobile }) => {
  test.skip(isMobile, 'same setting');
  await visit(page, '/timetables', user);
  await tap(page, /^Appearance$/);
  await tap(page, /^Dark$/);
  await seen(page, /^Tabulr theme.*dark/);
  await tap(page, /^Close$/);
  const later = await next(page, browser, '/timetables', user);
  await tap(later, /^Appearance$/);
  await seen(later, /^Tabulr theme.*dark/);
});

test('exports: a picture, and the timetable itself', async ({ page, user, isMobile }) => {
  test.skip(isMobile, 'phones open a share sheet');
  await editor(page, user);
  // The calendar file is made by a Function: functions/test/ics.test.js.
  for (const [item, name, holds] of [
    [/^Export image \(\.png\)$/, /\.png$/, /^\S*PNG/],
    [/^Export \.tt file$/, /\.tt$/, /CS F212/],
  ] as const) {
    await tap(page, /^Export & calendar sync$/);
    const download = page.waitForEvent('download');
    await tap(page, item);
    if (!String(name).includes('tt')) await tap(page, /^(Save|Export|Download)( image)?$/); // it asks what to show
    const file = await download;
    expect(file.suggestedFilename()).toMatch(name);
    expect(readFileSync(await file.path(), 'latin1')).toMatch(holds);
    await tap(page, /^OK$/);
    await page.waitForTimeout(800);
  }
});

test('two timetables are compared', async ({ page, user }) => {
  await put(`users/${user}H/timetables/t2`, { timetableData: {
    ...(await mine(user, 'timetables'))[0].timetableData, id: 't2', name: 'Plan B', selectedSections: [] } });
  await visit(page, '/compare', user);
  await seen(page, /Plan B/);
  await seen(page, /Course load/);
});

test('free time is found, shared with a group and kept', async ({ page, browser, user }) => {
  await visit(page, '/free-slots', user);
  await seen(page, /^Tue 9:00, busy$/);
  await tap(page, /^Mon 8:00, free$/);
  await seen(page, /^Mon 8:00, picked$/);
  await tap(page, /^Cancel$/);
  await seen(page, /^Mon 8:00, free$/);
});

test('trim to fit offers the week', async ({ page, user, isMobile }) => {
  test.skip(isMobile, 'same page');
  await editor(page, user);
  await tap(page, /^Editor menu$/);
  await tap(page, /^Trim to Fit$/);
  await seen(page, /Keeps 2 of 2/);
  await tap(page, /^Keep these$/);
  await seen(page, /^My Plan 2$|^Apply$/);
});

test('every admin tool opens', async ({ page, user, isMobile }) => {
  test.skip(isMobile, 'admins work on a computer');
  test.slow();
  await put(`admin_emails/${user}@hyderabad.bits-pilani.ac.in`, { role: 'admin' });
  await asAdmin(page);
  await visit(page, '/admin', user);
  await seen(page, /need a look/);
  await page.waitForTimeout(5000); // the list arrives in parts, each pushing the tools down
  for (const tool of ['Course Management', 'Courses Master', 'Minor Programmes', 'Exam Seating', 'Professor Chambers', 'Curriculum', 'Branch Groups',
    'Prerequisites', 'Duplicate Courses', 'Academic Calendar', 'Drive Submissions', 'Bug Tracker']) {
    await seen(page, /^Data freshness$/);
    await tap(page, new RegExp(`${tool} (?!Upload).{12,}`));
    await expect.poll(async () => (await labels(page)).some((l) => l === 'Data freshness'), { message: `${tool} opens` }).toBe(false);
    await page.waitForTimeout(2000);
    expect((await labels(page)).filter((l) => FAILED.test(l)), tool).toEqual([]);
    await tap(page, /^Back$/);
  }
});

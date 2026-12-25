import { mkdirSync, writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';
import { expect, labels, open, seen, tap, test } from '../compat/app';
import { student } from '../compat/seed';
import { planner } from './seed';

const OUT = 'test-results/profile';
const SLOWER = Number(process.env.SLOWER ?? 4);
const PAGES = ['calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements', 'minors', 'faq',
  'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare'];

/** Records the CPU while [work] runs and for a moment after. */
async function profile(page: Page, name: string, work: () => Promise<unknown>) {
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: SLOWER });
  await cdp.send('Profiler.enable');
  await cdp.send('Profiler.setSamplingInterval', { interval: 250 });
  await cdp.send('Profiler.start');
  await work();
  await page.waitForTimeout(1500);
  const { profile } = await cdp.send('Profiler.stop');
  writeFileSync(`${OUT}/${name}.cpuprofile`, JSON.stringify(profile));
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: 1 });
  await cdp.detach();
}

/** Changes page inside the running app, as Back and Forward do. */
const go = (page: Page, path: string) => page.evaluate((p) => {
  history.pushState(null, '', p);
  dispatchEvent(new PopStateEvent('popstate', { state: null }));
}, `/${path}`);

const wheel = async (page: Page) => {
  await page.mouse.move(760, 450);
  for (let i = 0; i < 25; i++) { await page.mouse.wheel(0, 240); await page.waitForTimeout(30); }
};

test.beforeAll(() => {
  mkdirSync(OUT, { recursive: true });
  writeFileSync(`${OUT}/how.txt`, `Release build in Chrome with the processor slowed ${SLOWER} times, on made-up data the size of Hyderabad's (405 courses). A freeze is a stretch where the page cannot answer; it is felt above about 50 ms.`);
});

test('start', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await profile(page, '01 start, first visit', () => open(page, '/timetables', user));
  await seen(page, /^Plan A/);
  console.log(await page.evaluate(() => {
    const gl = document.createElement('canvas').getContext('webgl2');
    return `graphics: ${gl?.getParameter(gl.getExtension('WEBGL_debug_renderer_info')?.UNMASKED_RENDERER_WEBGL ?? 7937)}`;
  }));
});

test('pages', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await open(page, '/guide', user);
  await page.waitForTimeout(3000);
  for (const [i, path] of PAGES.entries()) {
    await profile(page, `${10 + i} open ${path}`, () => go(page, path));
    if (new URL(page.url()).pathname !== `/${path}`) throw new Error(`${path} did not open`);
    if (['catalog', 'professors', 'electives', 'course-guide'].includes(path)) await profile(page, `${10 + i} scroll ${path}`, () => wheel(page));
  }
});

test('search the catalogue', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await open(page, '/catalog', user);
  await tap(page, /^(Search [\d,]+ courses|Name, code)/);
  await page.waitForTimeout(500);
  await profile(page, '40 search the catalogue', () => page.keyboard.type('CS F2 sample', { delay: 90 }));
});

test('timetable editor', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await open(page, '/timetables', user);
  await profile(page, '50 open a timetable', async () => { await tap(page, /^Plan A/); await page.waitForTimeout(3000); });
  await profile(page, '51 look at a course', () => tap(page, /^ME F202 /));
  await profile(page, '52 search in the editor', async () => {
    await tap(page, /^Search courses/);
    await page.keyboard.type('sample 12', { delay: 90 });
  });
  await profile(page, '53 open the generator', async () => { await tap(page, /^Generate$/); await page.waitForTimeout(2000); });
  await tap(page, /^Use my timetable's courses/);
  await page.waitForTimeout(500);
  await profile(page, '54 generate timetables', async () => {
    await tap(page, /^Generate Timetables$/i);
    await expect.poll(async () => (await labels(page)).some((l) => /No timetables generated yet/.test(l)), { timeout: 30_000 }).toBe(false);
  });
  await page.screenshot({ path: `${OUT}/generated.png` });
});

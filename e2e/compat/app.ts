import { BrowserContext, expect, Page, test as base } from '@playwright/test';

/** Anything the app says when it has given up. */
export const FAILED = /couldn.t load|went wrong|failed to load|try again|no longer available/i;

/** Every element that says something: an aria-label, or a leaf's text. */
const NODES = `[...document.querySelectorAll('flt-semantics-host *')].map((e) => [e,
  (e.getAttribute('aria-label') || (e.childElementCount ? '' : e.textContent) || '').replace(/\\s+/g, ' ').trim()]).filter((x) => x[1])`;

export const labels = (page: Page): Promise<string[]> => page.evaluate(`${NODES}.map((x) => x[1])`);

export const seen = (page: Page, what: RegExp) =>
  expect.poll(async () => (await labels(page)).filter((l) => what.test(l)).length, { message: `on screen: ${what}`, timeout: 40_000 }).toBeGreaterThan(0);

/** The middle of [what], once it has stopped moving: pop-ups slide in. */
export async function middle(page: Page, what: RegExp): Promise<[number, number]> {
  await seen(page, what);
  const where = () => page.evaluate<number[]>(`(() => {
    const r = ${NODES}.filter((x) => ${what}.test(x[1])).at(-1)?.[0].getBoundingClientRect();
    return r ? [r.x + r.width / 2, r.y + r.height / 2] : [];
  })()`);
  let at = await where();
  await expect.poll(async () => {
    const before = at;
    at = await where();
    return at.length > 0 && String(at) === String(before);
  }, { message: `holds still: ${what}`, intervals: [250] }).toBe(true);
  return [at[0], at[1]];
}

/** Clicks where [what] sits. The canvas takes the pointer, so nodes can't be clicked. */
export const tap = async (page: Page, what: RegExp) => page.mouse.click(...await middle(page, what));

export async function open(page: Page, path: string, user?: string) {
  await page.goto(path + (user ? `?e2e_user=${user}@hyderabad.bits-pilani.ac.in` : ''), { waitUntil: 'commit' });
  await page.locator('#loading').waitFor({ state: 'detached', timeout: 60_000 });
  // The emulator's banner covers the bottom buttons on phones.
  await page.addStyleTag({ content: '.firebase-emulator-warning { display: none !important }' });
  // Turns the labels on. Asked again until it takes: the app may not be listening yet.
  await expect.poll(() => page.evaluate(() => {
    // Phones only take a tap in the exact middle, as a screen reader makes.
    document.querySelector('flt-semantics-placeholder')?.dispatchEvent(new MouseEvent('click', { bubbles: true, clientX: innerWidth / 2, clientY: innerHeight / 2 }));
    return document.querySelectorAll('flt-semantics').length;
  }), { timeout: 40_000 }).toBeGreaterThan(0);
}

/** Keeps a browser on this machine and Google's static files. */
export const fence = (context: BrowserContext) =>
  context.route((u) => /^http/.test(u.protocol) && !/^127\.0\.0\.1$|(^|\.)gstatic\.com$/.test(u.hostname), (r) => r.abort());

/** Fenced in, and fails on crashes. */
export const test = base.extend<{ crashes: string[]; user: string }>({
  user: async ({}, use, info) => {
    const n = info.parallelIndex * 1000 + info.project.name.length * 10 + info.line;
    await use(`f2023${String((n + Date.now()) % 1_000_000).padStart(6, '0')}`);
  },
  crashes: [async ({ context }, use, info) => {
    const crashes: string[] = [];
    await fence(context);
    // Flutter reads this to tell a phone from a computer; Playwright leaves the computer's.
    if (/^(Android|WhatsApp)$/.test(info.project.name)) await context.addInitScript(() => Object.defineProperty(navigator, 'platform', { get: () => 'Linux armv8l' }));
    const expected = /127\.0\.0\.1:5999|ClientException|cloud_functions|Could not reach Cloud Firestore|code=unavailable|Cross-Origin Request Blocked|due to access control checks/;
    const note = (text: string) => { if (!expected.test(text)) crashes.push(text.slice(0, 300)); };
    context.on('weberror', (e) => note(String(e.error())));
    context.on('console', (m) => {
      // The Wasm build prints an uncaught error as a plain message.
      if (/^(error|log)$/.test(m.type()) && /Error: |LateInit|has not been init|Null check|RangeError|TypeError|Assertion|Bad state|Concurrent mod/.test(m.text())) note(m.text());
    });
    // The app's own reports name the Dart line.
    const reports: any[] = [];
    context.on('request', (r) => {
      if (r.method() === 'POST' && /workers\.dev\/log$/.test(r.url())) reports.push(...r.postDataJSON().entries.filter((e: any) => e.category === 'CRASH'));
    });
    await use(crashes);
    if (crashes.length) {
      // @ts-ignore: plain JavaScript
      const { mapReader, readStack } = await import('../../scripts/crashes.mjs');
      const find = mapReader('../build/web-e2e');
      for (const { context: c } of reports) crashes.push([c.error_message, ...readStack(c.stack_trace, find)].join('\n    '));
    }
    expect(crashes, 'crashes in the console').toEqual([]);
  }, { auto: true }],
});
export { expect };

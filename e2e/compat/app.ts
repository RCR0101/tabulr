import { type Browser, type BrowserContext, type BrowserContextOptions, expect, type Page, test as base } from '@playwright/test';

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
  // Two drawn frames between looks: a stalled machine holds a sliding button still
  // for longer than any fixed wait. A page in the background draws none.
  const where = () => page.evaluate<number[]>(`(async () => {
    await Promise.race([new Promise((ok) => requestAnimationFrame(() => requestAnimationFrame(ok))), new Promise((ok) => setTimeout(ok, 3000))]);
    const r = ${NODES}.filter((x) => ${what}.test(x[1])).at(-1)?.[0].getBoundingClientRect();
    return r ? [r.x + r.width / 2, r.y + r.height / 2] : [];
  })()`);
  let at = await where(), still = 0;
  // Twice in a row: on a busy machine the labels are there before the picture.
  await expect.poll(async () => {
    const before = at;
    at = await where();
    still = at.length > 0 && String(at) === String(before) ? still + 1 : 0;
    return still > 1;
  }, { message: `holds still: ${what}`, intervals: [200] }).toBe(true);
  return [at[0], at[1]];
}

/** Clicks where [what] sits. The canvas takes the pointer, so nodes can't be clicked. */
export const tap = async (page: Page, what: RegExp) => page.mouse.click(...await middle(page, what), { delay: 40 });

/** Types [text] into the box in use. Safari drops keys typed just after a click, so again until all of it is there. */
export async function write(page: Page, text: string) {
  const value = () => page.evaluate(() => {
    let e: any = document.activeElement;
    while (e?.shadowRoot?.activeElement) e = e.shadowRoot.activeElement;
    return /^(INPUT|TEXTAREA)$/.test(e?.tagName) ? e.value as string : null;
  });
  let again = false;
  await expect(async () => {
    await expect.poll(value, { timeout: 5_000 }).not.toBeNull();
    if (again) await page.keyboard.press('ControlOrMeta+A');
    again = true;
    await page.keyboard.type(text, { delay: 25 });
    await expect.poll(value, { timeout: 2_000 }).toBe(text);
  }).toPass({ timeout: 40_000 });
}

/** [late] is part of a Firestore path whose answers are held back six seconds. */
export async function open(page: Page, path: string, user?: string, late?: string) {
  await page.goto(path + (user ? `?e2e_user=${user}@hyderabad.bits-pilani.ac.in` : '') + (late ? `&e2e_late=${encodeURIComponent(late)}` : ''), { waitUntil: 'commit' });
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

/** Changes page inside the running app, as Back and Forward do. */
export const go = (page: Page, path: string) => page.evaluate((p) => {
  history.pushState(null, '', p);
  dispatchEvent(new PopStateEvent('popstate', { state: null }));
}, `/${path}`);

export type Button = { label: string; x: number; y: number; on: boolean };

/** Everything pressable and on screen, once per label. */
export const buttons = (page: Page): Promise<Button[]> => page.evaluate(() => {
  const out = new Map<string, Button>();
  for (const e of document.querySelectorAll('flt-semantics-host [role=button], flt-semantics-host [flt-tappable], flt-semantics-host [role=tab], flt-semantics-host [role=checkbox], flt-semantics-host [role=switch], flt-semantics-host [role=radio]')) {
    const r = e.getBoundingClientRect();
    const x = r.x + r.width / 2, y = r.y + r.height / 2;
    const label = (e.getAttribute('aria-label') || e.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    if (r.width < 4 || r.height < 4 || x < 0 || y < 0 || x > innerWidth || y > innerHeight) continue;
    const key = label || `(no label ${Math.round(x)},${Math.round(y)})`;
    if (!out.has(key)) out.set(key, { label: key, x, y, on: e.getAttribute('aria-disabled') !== 'true' });
  }
  return [...out.values()];
});

/** Keeps a browser on this machine and Google's static files. */
export const fence = (context: BrowserContext) =>
  context.route((u) => /^http/.test(u.protocol) && !/^127\.0\.0\.1$|(^|\.)gstatic\.com$/.test(u.hostname), (r) => r.abort());

/** The same device storage, but not the remembered sign-in, which would go to the real server. */
export async function laterVisit(page: Page, browser: Browser, options: BrowserContextOptions = {}) {
  const device = await page.context().storageState();
  for (const o of device.origins) o.localStorage = o.localStorage.filter((e) => !e.name.startsWith('firebase:'));
  await page.context().close();
  return visitor(browser, { ...options, storageState: device });
}

/** One more person, on a device of their own. */
export async function visitor(browser: Browser, options: BrowserContextOptions = {}) {
  const again = await browser.newContext(options);
  opened.push(again);
  await watch(again, base.info().project.name.match(/^(Android|WhatsApp)$/) !== null);
  return again.newPage();
}

/** Lets this page's account in as an admin. The callable that says so is faked; the rules need admin_emails too. */
export const asAdmin = (page: Page) => page.route(/checkAdminStatus/, (r) => r.fulfill({
  status: 200, contentType: 'application/json',
  headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type, x-firebase-gmpid, x-firebase-client' },
  body: JSON.stringify({ result: { isAdmin: true } }),
}));

const EXPECTED = /127\.0\.0\.1:5999|ClientException|cloud_functions|Could not reach Cloud Firestore|code=unavailable|Cross-Origin Request Blocked|due to access control checks/;
/** What the running test's browsers have complained about. */
let crashes: string[] = [], reports: any[] = [], opened: BrowserContext[] = [];

async function watch(context: BrowserContext, android: boolean) {
  await fence(context);
  // Flutter reads this to tell a phone from a computer; Playwright leaves the computer's.
  if (android) await context.addInitScript(() => Object.defineProperty(navigator, 'platform', { get: () => 'Linux armv8l' }));
  await context.addInitScript(() => { (Error as any).stackTraceLimit = 40; }); // Chrome stops at 10
  const [into, sent] = [crashes, reports]; // this test's, however late the message
  const note = (text: string) => { if (!EXPECTED.test(text)) into.push(text.slice(0, 300) + (/creator: [\s\S]{0,400}/.exec(text)?.[0] ?? '')); };
  context.on('weberror', (e) => note(e.error()?.message ? String(e.error()) : String(e.error()?.stack ?? e.error())));
  context.on('console', (m) => {
    // The Wasm build prints an uncaught error as a plain message.
    if (/^(error|log)$/.test(m.type()) && /Error: |LateInit|has not been init|Null check|RangeError|TypeError|Assertion|Bad state|Concurrent mod|overflowed|exception was thrown|Shader compilation|CONTEXT_LOST|not a subtype/i.test(m.text())) note(m.text());
  });
  // The app's own reports name the Dart line.
  context.on('request', (r) => {
    if (r.method() === 'POST' && /workers\.dev\/log$/.test(r.url())) sent.push(...r.postDataJSON().entries.filter((e: any) => e.category === 'CRASH'));
  });
}

/** Fenced in, and fails on crashes. */
export const test = base.extend<{ crashes: string[]; user: string }>({
  user: async ({}, use, info) => {
    const n = info.parallelIndex * 1000 + info.project.name.length * 10 + info.line;
    await use(`f2023${String((n + Date.now()) % 1_000_000).padStart(6, '0')}`);
  },
  crashes: [async ({ context }, use, info) => {
    [crashes, reports, opened] = [[], [], []];
    await watch(context, /^(Android|WhatsApp)$/.test(info.project.name));
    await use(crashes);
    // Left open, they run on through the tests after this one.
    for (const c of opened) await c.close();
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

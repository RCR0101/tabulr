import { mkdirSync, writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';
import { open, tap, test } from '../compat/app';
import { student } from '../compat/seed';
import { planner } from './seed';

const OUT = 'test-results/firebase';
const PAGES = ['timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'acad-drives', 'professors', 'announcements', 'minors',
  'faq', 'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare', 'bug-report'];
type Row = { path: string; kind: 'read' | 'write'; what: string; n: number };

/** A path with the ids taken out: users/{id}/timetables. */
const shape = (name: string) => name.replace(/^.*?\/documents\/?/, '')
  .split('/').map((p, i, all) => (i % 2 && (all[0] === 'users' ? i === 1 || i === 3 && all[2] === 'timetables' : i === all.length - 1 && !/^(campuses|reference|admin_metadata)$/.test(all[0]) || /^[A-Z]+_[A-Z]\d/.test(p)) ? '{id}' : p)).join('/');

/** Counts documents the way Firebase bills them, from the SDK's own log of what crossed the wire. */
function meter(page: Page) {
  const rows: Row[] = [], targets = new Map<string, { what: string; n: number; path: string }>();
  let path = '', unread = 0;
  const write = (writes: any[]) => writes.forEach((w) => {
    const name = w.update?.name ?? w.delete ?? w.transform?.document ?? '';
    rows.push({ path, kind: 'write', what: `${w.delete ? 'delete ' : ''}${shape(name)}`, n: 1 });
  });
  page.on('console', (m) => {
    const line = m.text(), at = line.indexOf('{');
    if (!/@firebase\/firestore/.test(line) || at < 0 || !/sending|received|Sending RPC/i.test(line)) return;
    let d: any;
    try { d = JSON.parse(line.slice(at)); } catch { unread++; return; }
    const stream = /stream (\S+)/.exec(line)?.[1] ?? '';
    if (d.addTarget) {
      const t = d.addTarget, q = t.query?.structuredQuery;
      const what = q ? `${shape(`${t.query.parent}/${q.from?.[0]?.collectionId}`)}${q.where ? ' (filtered)' : ''}` : shape(t.documents?.documents?.[0] ?? '');
      targets.set(`${stream}:${t.targetId}`, { what, n: 0, path });
    }
    const change = d.documentChange;
    for (const id of change?.targetIds ?? []) { const t = targets.get(`${stream}:${id}`); if (t) { t.n++; rows.push({ path: t.path, kind: 'read', what: t.what, n: 1 }); } }
    if (d.writes) write(d.writes);
  });
  return {
    at: (p: string) => { path = p; },
    done: () => {
      // A query or a missing document still costs one read.
      for (const t of targets.values()) if (!t.n) rows.push({ path: t.path, kind: 'read', what: `${t.what} (nothing there)`, n: 1 });
      if (unread) console.log(`${unread} lines of the log could not be read`);
      return rows;
    },
  };
}

const listen = (page: Page) => page.addInitScript(() => {
  import('https://www.gstatic.com/firebasejs/11.9.1/firebase-firestore.js' as string).then((f) => f.setLogLevel('debug')).catch((e) => console.error('no Firestore log', e));
});

test('reads and writes', async ({ page, user }) => {
  test.setTimeout(240_000);
  await student(user);
  await planner(user);
  await listen(page);
  const count = meter(page);
  for (const visit of ['first visit', 'return visit']) {
    count.at(`${visit}: start`);
    await open(page, '/guide', user);
    await page.waitForTimeout(4000);
    for (const path of PAGES) {
      count.at(`${visit}: ${path}`);
      await page.evaluate((p) => { history.pushState(null, '', p); dispatchEvent(new PopStateEvent('popstate', { state: null })); }, `/${path}`);
      await page.waitForTimeout(1800);
    }
    if (visit === 'first visit') {
      count.at('open a timetable, change it and save');
      await page.evaluate(() => { history.pushState(null, '', '/timetables'); dispatchEvent(new PopStateEvent('popstate', { state: null })); });
      await tap(page, /^Plan A/);
      await page.waitForTimeout(3000);
      await tap(page, /^Remove /); // on the class under the pointer
      await page.waitForTimeout(500);
      await tap(page, /^Save( timetable)?$/);
      await page.waitForTimeout(3000);
      // Keep what the app stored on the device, but not the sign-in: the
      // emulator cannot restore one.
      await page.goto('/version.json');
      await page.evaluate(async () => {
        Object.keys(localStorage).filter((k) => k.startsWith('firebase:')).forEach((k) => localStorage.removeItem(k));
        await new Promise((r) => { const d = indexedDB.deleteDatabase('firebaseLocalStorageDb'); d.onsuccess = d.onerror = d.onblocked = r; });
      });
    }
  }
  mkdirSync(OUT, { recursive: true });
  writeFileSync(`${OUT}/rows.json`, JSON.stringify(count.done()));
});

import { mkdirSync, writeFileSync } from 'node:fs';
import { expect, type Page } from '@playwright/test';
import { go, open, tap, test } from '../compat/app';
import { put, student } from '../compat/seed';
import { planner } from './seed';

const OUT = 'test-results/firebase';
const PAGES = ['timetables', 'course/CS_F211', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'acad-drives', 'professors', 'announcements', 'minors',
  'faq', 'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare', 'bug-report'];
type Row = { path: string; kind: 'read' | 'write'; what: string; n: number };

/** A path with the ids taken out: users/{id}/timetables. */
const shape = (name: string) => name.replace(/^.*?\/documents\/?/, '')
  .split('/').map((p, i, all) => (i % 2 && (all[0] === 'users' ? i === 1 || i === 3 && all[2] === 'timetables' : i === all.length - 1 && !/^(campuses|reference|admin_metadata)$/.test(all[0]) || /^[A-Z]+_[A-Z]\d/.test(p)) ? '{id}' : p)).join('/');

const now = '2026-12-24T00:00:01.000Z';
/**
 * The lists every student loads, as long as the real ones were in January 2027:
 * their rows, and the one document each that functions/bundles.js keeps. Without
 * the rows this test once missed 1,100 reads.
 */
async function lists() {
  const rows = (n: number, row: (i: number) => object) => Array.from({ length: n }, (_, i) => row(i));
  const all: { name: string; marker: string; at: string; id?: string; rows: any[] }[] = [
    { name: 'prerequisites', marker: 'reference/prerequisites', at: 'reference/prerequisites/courses', rows: rows(776, (i) => ({ course_code: `CS F${200 + i}`, has_prerequisites: false, groups: [] })) },
    { name: 'professors_hyderabad', marker: 'admin_metadata/professors_hyderabad', at: 'reference/professors/hyderabad-entries', rows: rows(363, (i) => ({ id: `p${i}`, name: `Teacher ${i}`, chamber: 'A1', schedule: [] })) },
    { name: 'branches', marker: 'reference/branches/data/_metadata', at: 'reference/branches/data', id: '_docId', rows: rows(21, (i) => ({ branch_code: i ? `X${i}` : 'A7', cdcs: {}, dels: [], huels: [] })) },
    { name: 'minors', marker: 'admin_metadata/minors', at: 'minors', id: '_id', rows: rows(23, (i) => ({ name: `Minor ${i}`, groups: [], campuses: ['hyderabad'], status: 'verified' })) },
    { name: 'exam_seating_hyderabad', marker: 'admin_metadata/exam_seating_hyderabad', at: 'campuses/hyderabad/exam_seating', id: '_docId', rows: rows(300, (i) => ({ exam_date: '3 May 2027', rooms: [{ roomNo: 'F102', idFrom: '2023A7PS0001H', idTo: '2023A7PS0500H', studentCount: 40 }] })) },
  ];
  const jobs: [string, object][] = [];
  for (const l of all) {
    const ids = l.rows.map((r, i) => r.branch_code ?? r.course_code?.replace(' ', '_') ?? `r${i}`);
    l.rows.forEach((r, i) => jobs.push([`${l.at}/${ids[i]}`, r]));
    const json = JSON.stringify(l.rows.map((r, i) => (l.id ? { ...r, [l.id]: ids[i] } : r)));
    jobs.push([l.marker, { lastUpdated: now, ...(l.name === 'branches' && { branches: ids }) }], [`bundles/${l.name}`, { stamp: now, count: l.rows.length, json }]);
  }
  while (jobs.length) await Promise.all(jobs.splice(0, 40).map(([p, d]) => put(p, d)));
}

/** Most documents each part may read. Raise one only for reads worth having. */
const BUDGET = { 'first visit': 45, 'return visit': 36, edit: 10 };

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
  await lists();
  await listen(page);
  const count = meter(page);
  for (const visit of ['first visit', 'return visit']) {
    count.at(`${visit}: start`);
    await open(page, '/guide', user);
    await page.waitForTimeout(4000);
    for (const path of PAGES) {
      count.at(`${visit}: ${path}`);
      await go(page, path);
      await page.waitForTimeout(1800);
    }
    if (visit === 'first visit') {
      count.at('open a timetable, change it and save');
      await go(page, 'timetables');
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
  const rows = count.done();
  writeFileSync(`${OUT}/rows.json`, JSON.stringify(rows));
  const reads = (part: string) => rows.filter((r) => r.kind === 'read' && r.path.startsWith(part)).length;
  const used = { 'first visit': reads('first visit'), 'return visit': reads('return visit'), edit: reads('open a timetable') };
  console.log(used);
  for (const [part, most] of Object.entries(BUDGET)) expect(used[part as keyof typeof used], `documents read: ${part}`).toBeLessThanOrEqual(most);
  expect(used['first visit'], 'the count itself works').toBeGreaterThan(20);
});

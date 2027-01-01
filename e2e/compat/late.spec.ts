import { expect, labels, open, test, visitor } from './app';
import { put, student } from './seed';

/**
 * A page asks for several things at once, and any of them can be the last to
 * arrive. Whichever it is, the page must end up the same. Course names used to
 * lose this race: whatever opened before they came showed "BITS F330" as the
 * name until it was closed.
 */
const PAGES = [
  'timetables', 'timetables/t1', 'timetables/t1/register', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements',
  'minors', 'sample-timetables', 'course-guide', 'catalog', 'course/CS_F211', 'degree-audit', 'electives', 'semester-plan', 'compare', 'profile',
];

/** What the clock changes. */
const same = (all: string[]) => [...new Set(all.map((l) => l.replace(/\b(\d+ ?(s|m|min|h|hours?|minutes?)( ago)?|just now)\b/g, '#')))].sort();

for (const path of PAGES) {
  test(`${path} ends up the same whatever arrives last`, async ({ page, browser, user }, info) => {
    test.skip(info.project.name !== 'Chrome', 'the order is ours, not the browser\'s');
    test.setTimeout(400_000);
    await student(user);
    await put(`users/${user}H/profile/data`, { primaryBranch: 'A7', currentSemester: '2-2', studentId: '2024A7PS0001H' }).catch(() => {});
    const visit = async (late?: string) => {
      const on = late === undefined ? page : await visitor(browser);
      const reads = new Set<string>();
      on.on('console', (m) => { const r = /^READ (.+)$/.exec(m.text()); if (r) reads.add(r[1]); });
      await open(on, `/${path}`, user, late || undefined);
      await on.waitForTimeout(late ? 11_000 : 6_000);
      // Settled: the same twice.
      let before = '', now = '';
      await expect.poll(async () => { before = now; now = JSON.stringify(same(await labels(on))); return now === before && now.length > 2; }, { timeout: 30_000, intervals: [1000] }).toBe(true);
      if (late !== undefined) await on.context().close();
      return { reads, shown: JSON.parse(now) as string[] };
    };
    await visit(); // the first visit shows tips once
    const usual = await visit('');
    const wrong: string[] = [];
    const queue = [...usual.reads];
    await Promise.all([1, 2, 3].map(async () => {
      for (let late = queue.shift(); late; late = queue.shift()) {
        const then = await visit(late);
        const gone = usual.shown.filter((l) => !then.shown.includes(l)), extra = then.shown.filter((l) => !usual.shown.includes(l));
        if (gone.length || extra.length) wrong.push(`${late} last\n   missing: ${gone.slice(0, 8).join(' | ')}\n   instead: ${extra.slice(0, 8).join(' | ')}`);
      }
    }));
    console.log(`${path}: ${usual.reads.size} reads`);
    expect(wrong.join('\n')).toBe('');
  });
}

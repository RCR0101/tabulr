import { createServer, request } from 'node:http';
import type { AddressInfo } from 'node:net';
import { test, expect } from '@playwright/test';
import { waitForFirstFrame } from './_helpers';

/** web/offline.js: a page of our own without a connection, and nothing stored. */
test('says so when offline, and comes back by itself', async ({ page, baseURL }) => {
  // The site through a connection this test can really cut: Firefox's pretend
  // offline mode skips the worker.
  const relay = () => createServer((q, r) => {
    q.pipe(request(new URL(q.url!, baseURL), { method: q.method, headers: q.headers }, (a) => {
      r.writeHead(a.statusCode!, a.headers);
      a.pipe(r);
    }).on('error', () => r.destroy()));
  });
  let line = relay().listen(0, '127.0.0.1');
  await new Promise((r) => line.once('listening', r));
  const { port } = line.address() as AddressInfo;
  const site = `http://127.0.0.1:${port}`;

  await page.goto(site, { waitUntil: 'commit' });
  await waitForFirstFrame(page);
  await page.evaluate(async () => { await navigator.serviceWorker.ready; });
  // The next start keeps the worker, and is served through it.
  await page.reload({ waitUntil: 'commit' });
  await waitForFirstFrame(page);
  expect(await page.evaluate(() => navigator.serviceWorker.controller?.scriptURL ?? '')).toContain('/offline.js');

  line.close();
  line.closeAllConnections();
  await page.goto(`${site}/calendar`, { waitUntil: 'commit' }).catch(() => {});
  await expect(page.getByRole('heading', { name: "You're offline" })).toBeVisible();

  line = relay().listen(port, '127.0.0.1');
  await new Promise((r) => line.once('listening', r));
  await page.evaluate(() => { dispatchEvent(new Event('online')); });
  await waitForFirstFrame(page);
  expect(new URL(page.url()).pathname).toBe('/calendar');
  expect(await page.evaluate(() => caches.keys())).toEqual([]);
  line.close();
  line.closeAllConnections();
});

test('a leftover worker from an old release is still removed', async ({ page, browserName }) => {
  test.skip(browserName !== 'webkit', 'only WebKit lets a test make up a worker file');
  await page.route('**/old-worker.js', (r) => r.fulfill({ contentType: 'text/javascript', body: "self.addEventListener('fetch', () => {});" }));
  await page.goto('/robots.txt');
  await page.evaluate(() => navigator.serviceWorker.register('/old-worker.js'));
  await page.goto('/', { waitUntil: 'commit' });
  await waitForFirstFrame(page);
  await expect.poll(() => page.evaluate(async () =>
    (await navigator.serviceWorker.getRegistrations()).map((r) => new URL((r.active ?? r.waiting ?? r.installing)!.scriptURL).pathname)))
    .toEqual(['/offline.js']);
});

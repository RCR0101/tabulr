import { test as base, expect } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { fence } from './app';

// The app's own crash is the point here, so not the `test` that fails on one.
base('a crash is reported with the version and the line it came from', async ({ page, context }) => {
  await fence(context);
  const sent: any[] = [];
  await context.route(/workers\.dev\/log$/, (r) => {
    if (r.request().method() === 'POST') sent.push(r.request().postDataJSON());
    return r.fulfill({ json: {}, headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*' } });
  });
  await page.goto('/faq?e2e_crash=1', { waitUntil: 'commit' });
  const crash = () => sent.flatMap((b) => b.entries.map((e: any) => ({ ...e, metadata: b.metadata })))
    .find((e) => e.category === 'CRASH' && /crash on purpose/.test(e.context.error_message));
  await expect.poll(() => !!crash(), { timeout: 60_000 }).toBe(true);

  const { version } = JSON.parse(readFileSync('../build/web-e2e/version.json', 'utf8'));
  expect(crash().metadata.version).toBe(version.split('+')[0]);
  expect(crash().metadata.commit).toBeTruthy();
  expect(crash().context.page).toBe('/faq');
  // @ts-ignore: plain JavaScript
  const { mapReader, readStack } = await import('../../scripts/crashes.mjs');
  const lines = readStack(crash().context.stack_trace, mapReader('../build/web-e2e'));
  expect(lines.join('\n')).toContain('lib/utils/e2e_backend.dart');
});

base('a start that fails is reported by the next one that works', async ({ page, context }) => {
  await fence(context);
  const sent: any[] = [];
  await context.route(/workers\.dev\/log$/, (r) => {
    if (r.request().method() === 'POST') sent.push(...r.request().postDataJSON().entries);
    return r.fulfill({ json: {}, headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*' } });
  });
  await context.route(/flutter_bootstrap\.js/, (r) => r.abort(), { times: 1 });
  await page.goto('/faq');
  await expect.poll(() => page.evaluate(() => localStorage.getItem('boot_error'))).toContain('flutter_bootstrap.js');
  await page.goto('/faq');
  await expect.poll(() => sent.some((e) => e.category === 'BOOT' && /flutter_bootstrap/.test(JSON.stringify(e.context))), { timeout: 60_000 }).toBe(true);
});

for (const [what, old, loads] of [['the new page opens in one go', false, 1], ['an old page brought back is loaded again', true, 2]] as const)
  base(`after a release, ${what}`, async ({ page, context }) => {
    await fence(context);
    await context.addInitScript(() => { if (!localStorage.getItem('app_version')) localStorage.setItem('app_version', '1.0.0+1'); });
    let pages = 0;
    const order: string[] = [];
    await context.route(/googletagmanager/, (r) => { order.push('analytics'); return r.abort(); });
    await page.route(/\/faq$/, async (r) => {
      pages++;
      const reply = await r.fetch();
      const body = await reply.text();
      await r.fulfill({ response: reply, body: old && pages === 1 ? body.replace(/(name="app-version" content=")[^"]*/, '$11.0.0+1') : body });
    });
    await page.goto('/faq', { waitUntil: 'commit' });
    await expect.poll(() => page.evaluate(() => !!document.querySelector('flutter-view') && !document.getElementById('loading')).catch(() => false), { timeout: 60_000 }).toBe(true);
    expect(pages).toBe(loads);
    const { version } = JSON.parse(readFileSync('../build/web-e2e/version.json', 'utf8'));
    expect(await page.evaluate(() => localStorage.getItem('app_version'))).toBe(version);
    await expect.poll(() => order.length, { message: 'analytics still loads' }).toBe(1);
  });

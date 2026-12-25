#!/usr/bin/env node
/**
 * What is crashing in the live app, and on which line. Reads the client logs
 * from R2 and turns their stacks back into Dart lines with the source maps CI
 * keeps for each commit. Prints no student ids. See docs/RUNBOOK.md, "Crashes".
 *
 *   node scripts/crashes.mjs [--days 1] [--version 2.5.152]
 *   node scripts/crashes.mjs --check    exits 1 if the newest version crashes too often
 */
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { createRequire, SourceMap } from 'node:module';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

/** Finds the Dart line for a place in a built file, from the maps in [dir]. */
export function mapReader(dir) {
  const maps = {};
  return (file, line, column) => {
    maps[file] ??= existsSync(join(dir, `${file}.map`))
      ? new SourceMap(JSON.parse(readFileSync(join(dir, `${file}.map`), 'utf8'))) : { findEntry: () => ({}) };
    const e = maps[file].findEntry(line, column);
    if (!e.originalSource) return null;
    const source = e.originalSource.replace(/^.*?(?=(lib|packages|flutter|dart-sdk|web_ui)\/)/, '');
    return `${source}:${e.originalLine + 1}${e.name ? `  ${e.name}` : ''}`;
  };
}

/** Stack lines as Dart lines, where the map knows them. */
export function readStack(stack, find) {
  return String(stack).split('\n').filter((l) => l.trim()).map((l) => {
    const wasm = l.match(/(main\.dart\.wasm)\S*?:0x([0-9a-f]+)/i);
    const js = l.match(/(main\.dart\.js(?:_\d+\.part\.js)?):(\d+):(\d+)/);
    const at = wasm ? find(wasm[1], 0, parseInt(wasm[2], 16)) : js ? find(js[1], js[2] - 1, js[3] - 1) : null;
    return at ?? l.trim().slice(0, 160);
  });
}

/** Share of visits with a crash, per version, oldest version first. */
export function crashRates(batches) {
  const by = {};
  for (const { metadata: m = {}, entries = [] } of batches) {
    if (!m.version || !m.session) continue;
    const v = (by[m.version] ??= { visits: new Set(), crashed: new Set() });
    v.visits.add(m.session);
    if (entries.some((e) => e.category === 'CRASH' || e.category === 'BOOT')) v.crashed.add(m.session);
  }
  return Object.entries(by)
    .map(([version, v]) => ({ version, visits: v.visits.size, crashed: v.crashed.size }))
    .sort((a, b) => a.version.localeCompare(b.version, 'en', { numeric: true }));
}

/** Why the newest version is worse than the one before, or bad by itself, or null. */
export function worse(rates) {
  const [now, old] = rates.filter((r) => r.visits >= 20).reverse();
  if (!now) return null;
  const share = (r) => r.crashed / r.visits;
  // Three visits at least, so one odd browser does not raise the alarm.
  if (now.crashed < 3 || !(share(now) > 0.03 || (old && share(now) > 0.01 && share(now) > 2 * share(old)))) return null;
  return `${now.version} crashes in ${now.crashed} of ${now.visits} visits${old ? `; ${old.version} did in ${old.crashed} of ${old.visits}` : ''}.`;
}

async function readLogs(days) {
  const need = createRequire(new URL('./acad-drives/package.json', import.meta.url));
  const { S3Client, ListObjectsV2Command, GetObjectCommand } = need('@aws-sdk/client-s3');
  const env = process.env;
  const s3 = new S3Client({
    region: 'auto', endpoint: env.CLOUDFLARE_R2_ENDPOINT,
    credentials: { accessKeyId: env.CLOUDFLARE_R2_ACCESS_KEY_ID, secretAccessKey: env.CLOUDFLARE_R2_SECRET_ACCESS_KEY },
  });
  const Bucket = 'tabulr-test-logs';
  const keys = [];
  for (let d = 0; d < days; d++) {
    const Prefix = `logs/${new Date(Date.now() - d * 864e5).toISOString().slice(0, 10)}/`;
    for (let ContinuationToken; ;) {
      const page = await s3.send(new ListObjectsV2Command({ Bucket, Prefix, ContinuationToken }));
      keys.push(...(page.Contents ?? []).map((o) => o.Key).filter((k) => /\/(log|perf)-/.test(k)));
      if (!(ContinuationToken = page.NextContinuationToken)) break;
    }
  }
  const batches = [];
  const next = async () => {
    for (let Key; (Key = keys.pop());) {
      const r = await s3.send(new GetObjectCommand({ Bucket, Key }));
      batches.push(JSON.parse(await r.Body.transformToString()));
    }
  };
  await Promise.all(Array.from({ length: 40 }, next));
  return batches;
}

/** The maps for a commit, downloaded from its CI run once. */
function mapsFor(commit) {
  if (!/^[0-9a-f]{40}$/.test(commit)) return mapReader('/nonexistent');
  const dir = join(homedir(), '.cache/tabulr-maps', commit);
  if (!existsSync(dir) || !readdirSync(dir).length) {
    try {
      execFileSync('gh', ['run', 'download', '-n', `maps-${commit}`, '-D', dir], { stdio: ['ignore', 'ignore', 'pipe'] });
    } catch (e) {
      console.log(`  (no source maps for ${commit.slice(0, 7)}: ${String(e.stderr || e.message).trim().split('\n')[0]})`);
    }
  }
  return mapReader(dir);
}

async function main() {
  const args = process.argv.slice(2);
  const option = (name, or) => (args.includes(name) ? args[args.indexOf(name) + 1] : or);
  const batches = (await readLogs(Number(option('--days', args.includes('--check') ? 2 : 1)))).filter((b) => !b.metadata?.debugMode);
  const rates = crashRates(batches);
  console.log('version      visits  with a crash');
  for (const r of rates) console.log(`${r.version.padEnd(12)} ${String(r.visits).padStart(6)}  ${r.crashed}`);

  const only = option('--version');
  const groups = {};
  for (const b of batches) for (const e of b.entries ?? []) {
    if (e.category !== 'CRASH' && e.category !== 'BOOT') continue;
    const version = b.metadata?.version ?? 'older';
    if (only && version !== only) continue;
    const c = e.context ?? {};
    const key = `${version}|${c.error_message ?? c.boot_error}|${String(c.stack_trace).split('\n').slice(0, 3)}`;
    const g = (groups[key] ??= { version, ...b.metadata, e, n: 0, who: new Set(), pages: new Set() });
    g.n++; g.who.add(b.metadata?.session ?? e.userId ?? 'guest'); if (c.page) g.pages.add(c.page);
  }
  const readers = {};
  for (const g of Object.values(groups).sort((a, b) => b.who.size - a.who.size).slice(0, 15)) {
    const c = g.e.context ?? {};
    console.log(`\n${g.version} ${g.build ?? ''}  ${g.n} times in ${g.who.size} visits  ${[...g.pages].join(' ')}`);
    console.log(`  ${String(c.error_message ?? c.boot_error).slice(0, 300)}`);
    if (!c.stack_trace) continue;
    const find = (readers[g.commit] ??= mapsFor(String(g.commit)));
    for (const l of readStack(c.stack_trace, find).slice(0, 12)) console.log(`    ${l}`);
    if (c.before?.length) console.log(`  before it: ${c.before.slice(-5).join(' > ')}`);
  }
  const why = args.includes('--check') && worse(rates);
  if (why) { console.log(`\n${why}`); process.exitCode = 1; }
}

if (process.argv[1] === fileURLToPath(import.meta.url)) await main();

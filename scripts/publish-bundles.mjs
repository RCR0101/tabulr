#!/usr/bin/env node
/**
 * Checks the one-document copies in `bundles/` against the lists they stand
 * for, and publishes the ones that are behind. functions/bundles.js does this
 * by itself after every edit; run it once after the first deploy, or if the
 * logs show students reading a list row by row (`load_shared`, source `scan`).
 *
 *   node scripts/publish-bundles.mjs [name ...]            dry run
 *   node scripts/publish-bundles.mjs --apply [--force]
 *
 * Needs `npm ci --prefix functions` and GOOGLE_APPLICATION_CREDENTIALS, or
 * FIRESTORE_EMULATOR_HOST.
 */
import { createRequire } from 'node:module';

const require = createRequire(new URL('../functions/package.json', import.meta.url));
process.env.GCLOUD_PROJECT ??= 'timetable-maker-3c8e0';
const admin = require('firebase-admin');
const { LISTS, publishBundle } = require('./bundles.js');

const args = process.argv.slice(2), apply = args.includes('--apply'), force = args.includes('--force');
const names = args.filter((a) => !a.startsWith('--'));
for (const n of names) if (!LISTS[n]) throw new Error(`No list called ${n}. One of: ${Object.keys(LISTS).join(', ')}`);

for (const name of names.length ? names : Object.keys(LISTS)) {
  const r = await publishBundle(admin.firestore(), name, { dryRun: !apply, force });
  console.log(`${name.padEnd(24)}${r.state.padEnd(16)}${r.count == null ? '' : `${r.count} rows, ${Math.ceil(r.bytes / 1024)} KB`}`);
}
if (!apply) console.log('\nDry run. --apply writes them.');

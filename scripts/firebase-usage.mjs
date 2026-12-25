#!/usr/bin/env node
/**
 * What Firebase really used, day by day, and which days were not students.
 * Read-only; needs `gcloud auth login` as a project owner or viewer.
 *
 *   node scripts/firebase-usage.mjs [--days 28]
 */
import { execFileSync } from 'node:child_process';

const PROJECT = 'timetable-maker-3c8e0', DAY = 86400;
const FREE = { reads: 50_000, writes: 20_000, deletes: 20_000 }; // a day, Firestore's free quota
const days = Number(process.argv[process.argv.indexOf('--days') + 1]) || 28;
const token = execFileSync('gcloud', ['auth', 'print-access-token'], { encoding: 'utf8' }).trim();
const end = new Date();

async function daily(metric, { mean = false, n = days } = {}) {
  const url = new URL(`https://monitoring.googleapis.com/v3/projects/${PROJECT}/timeSeries`);
  for (const [k, v] of Object.entries({
    filter: `metric.type="${metric}"`, 'interval.startTime': new Date(end - n * DAY * 1000).toISOString(), 'interval.endTime': end.toISOString(),
    'aggregation.alignmentPeriod': `${DAY}s`, 'aggregation.perSeriesAligner': mean ? 'ALIGN_MEAN' : 'ALIGN_SUM', 'aggregation.crossSeriesReducer': 'REDUCE_SUM',
  })) url.searchParams.set(k, v);
  const r = await fetch(url, { headers: { Authorization: `Bearer ${token}` } });
  if (!r.ok) throw new Error(`${metric}: ${r.status} ${await r.text()}`);
  const points = (await r.json()).timeSeries?.[0]?.points ?? [];
  return new Map(points.map((p) => [p.interval.endTime.slice(0, 10), Number(p.value.int64Value ?? p.value.doubleValue)]));
}

const F = 'firestore.googleapis.com/';
const [reads, writes, deletes, sent, stored] = await Promise.all([
  daily(`${F}document/read_count`), daily(`${F}document/write_count`), daily(`${F}document/delete_count`),
  daily('firebasehosting.googleapis.com/network/sent_bytes_count'), daily(`${F}storage/data_and_index_storage_bytes`, { mean: true, n: 3 }),
]);
const n = (x) => Math.round(x ?? 0).toLocaleString('en').padStart(11);
console.log('24 hours to     reads      writes     deletes  hosting MB');
let over = 0, total = 0;
for (const day of [...reads.keys()].sort()) {
  const r = reads.get(day), paid = Math.max(0, r - FREE.reads);
  over += paid; total += r;
  // One read of every Acad Drives file is about 122,000.
  console.log(`${day}${n(r)}${n(writes.get(day))}${n(deletes.get(day))}${n((sent.get(day) ?? 0) / 1e6)}${paid ? '  over the free reads' : ''}${r > 120_000 ? ', a script?' : ''}`);
}
console.log(`\n${n(total).trim()} reads, ${n(over).trim()} of them past the free ${n(FREE.reads).trim()} a day. Stored: ${((stored.values().next().value ?? 0) / 2 ** 30).toFixed(1)} GiB (1 is free).`);

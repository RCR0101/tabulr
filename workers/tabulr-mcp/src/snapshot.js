// Campus snapshots for the MCP tools, built from Firestore's REST API and
// kept in R2 so tool calls never read Firestore. Most of it is guest-readable
// under firestore.rules; the rest comes through [privateData].

import { recordChanges } from './changes.js';

export const CAMPUSES = ['hyderabad', 'pilani', 'goa'];
const BASE = 'https://firestore.googleapis.com/v1/projects/timetable-maker-3c8e0/databases/(default)/documents';
const FETCH_TIMEOUT_MS = 10_000;

/** A Firestore REST value as plain JSON. */
export function decode(v) {
  if (v == null) return null;
  if ('stringValue' in v) return v.stringValue;
  if ('integerValue' in v) return Number(v.integerValue);
  if ('doubleValue' in v) return v.doubleValue;
  if ('booleanValue' in v) return v.booleanValue;
  if ('nullValue' in v) return null;
  if ('timestampValue' in v) return v.timestampValue;
  if ('arrayValue' in v) return (v.arrayValue.values || []).map(decode);
  if ('mapValue' in v) return fields(v.mapValue.fields);
  return null;
}
const fields = (f = {}) => Object.fromEntries(Object.entries(f).map(([k, v]) => [k, decode(v)]));

export async function getDoc(path) {
  const r = await fetch(`${BASE}/${path}`, { signal: AbortSignal.timeout(FETCH_TIMEOUT_MS) });
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`Firestore ${r.status} on ${path}`);
  return fields((await r.json()).fields);
}

/** What only signed-in users may read, from mcpData in functions/mcp.js. */
export async function privateData(env, body) {
  const r = await fetch('https://asia-south1-timetable-maker-3c8e0.cloudfunctions.net/mcpData', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${env.MCP_CHECK_SECRET}` },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(FETCH_TIMEOUT_MS),
  });
  if (!r.ok) throw new Error(`mcpData ${r.status}`);
  return r.json();
}

/** Every doc of a collection, {docId: data}. */
async function listDocs(path) {
  const out = {};
  let pageToken = '';
  do {
    const r = await fetch(`${BASE}/${path}?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ''}`, { signal: AbortSignal.timeout(FETCH_TIMEOUT_MS) });
    if (!r.ok) throw new Error(`Firestore ${r.status} on ${path}`);
    const j = await r.json();
    for (const d of j.documents || []) out[d.name.split('/').pop()] = fields(d.fields);
    pageToken = j.nextPageToken || '';
  } while (pageToken);
  return out;
}

/** Doc ids use _ for the space in a course code (course_code.dart). */
export const docIdToCode = (id) => id.replace(/_/g, ' ');

/**
 * Rebuilds what changed since [previous] and returns the new snapshots plus
 * which keys to write. Costs one read per campus, plus the full set only for
 * a campus whose timetable version moved.
 */
export async function refresh(env) {
  const bucket = env.SNAPSHOTS;
  const written = [];
  const campusMetas = {};
  for (const campus of CAMPUSES) {
    const meta = await getDoc(`campuses/${campus}/metadata/current`);
    campusMetas[campus] = meta;
    if (!meta) continue;
    const key = `mcp/${campus}.json`;
    const head = await bucket.head(key);
    if (head?.customMetadata?.version === String(meta.version)) continue;
    const [timetable, master] = await Promise.all([
      listDocs(`campuses/${campus}/timetable`),
      getDoc(`campuses/${campus}/catalog/courses_master`),
    ]);
    const titles = {};
    for (const e of JSON.parse(master?.entriesJson || '[]')) titles[e.course_code] = e.title;
    const courses = {};
    for (const [id, doc] of Object.entries(timetable)) courses[docIdToCode(id)] = doc;
    const snap = { campus, version: meta.version, updated: meta.lastUpdated, courses, titles };
    // Before the old copy goes. Losing a record of changes must not hold up
    // the timetable itself.
    try {
      const before = head && await bucket.get(key);
      const changes = `mcp/changes-${campus}.json`;
      const log = before && recordChanges(await (await bucket.get(changes))?.json() ?? null, await before.json(), snap,
        { on: String(meta.lastUpdated ?? new Date().toISOString()), version: String(meta.version) });
      if (log) {
        await bucket.put(changes, JSON.stringify(log));
        written.push(changes);
      }
    } catch (e) {
      console.error(`changes ${campus}`, e);
    }
    const body = JSON.stringify(snap);
    await bucket.put(key, body, { customMetadata: { version: String(meta.version) } });
    written.push(key);
  }
  // Branches, prerequisites and cross-listed duplicates: shared by every campus.
  const [prereqMeta, branchMeta, dupDoc] = await Promise.all([
    getDoc('reference/prerequisites'),
    getDoc('reference/branches/data/_metadata'),
    getDoc('reference/duplicate_courses'),
  ]);
  const version = `${prereqMeta?.lastUpdated}|${branchMeta?.updated_at ?? branchMeta?.lastUpdated}|${dupDoc?.lastUpdated}`;
  const head = await bucket.head('mcp/reference.json');
  if (head?.customMetadata?.version !== version) {
    const [prereqs, branches] = await Promise.all([
      listDocs('reference/prerequisites/courses'),
      listDocs('reference/branches/data'),
    ]);
    delete branches._metadata;
    const body = JSON.stringify({
      prereqs: Object.fromEntries(Object.values(prereqs).filter((p) => p.course_code).map((p) => [p.course_code, p])),
      branches,
      duplicates: dupDoc?.codeMap ?? {},
    });
    await bucket.put('mcp/reference.json', body, { customMetadata: { version } });
    written.push('mcp/reference.json');
  }
  // History, seating, dates, minors and professors. Prefer real marker docs
  // when present so unchanged days avoid calling mcpData; fall back to `day`
  // until each marker exists. Reuses campusMetas instead of re-reading them.
  const day = new Date().toISOString().slice(0, 10);
  const minorsMeta = await getDoc('admin_metadata/minors');
  const extras = [['mcp/minors.json', { want: 'minors' }, minorsMeta?.lastUpdated ? `m:${minorsMeta.lastUpdated}` : day]];
  for (const campus of CAMPUSES) {
    const meta = campusMetas[campus];
    const [seats, profs, cal] = await Promise.all([
      getDoc(`admin_metadata/exam_seating_${campus}`),
      getDoc(`admin_metadata/professors_${campus}`),
      getDoc(`admin_metadata/calendar_${campus}`),
    ]);
    const calStamp = cal?.lastUpdated ?? day;
    extras.push([`mcp/extra-${campus}.json`, { want: 'campus', campus }, `${calStamp}|${meta?.version}|${seats?.lastUpdated}`]);
    extras.push([`mcp/professors-${campus}.json`, { want: 'professors', campus }, `${profs?.lastUpdated ?? day}`]);
  }
  const failed = [];
  for (const [key, body, v] of extras) {
    if ((await bucket.head(key))?.customMetadata?.version === v) continue;
    try {
      await bucket.put(key, JSON.stringify(await privateData(env, body)), { customMetadata: { version: v } });
      written.push(key);
    } catch (e) {
      console.error(key, e); // yesterday's copy stays
      failed.push(key);
    }
  }
  // Lightweight public health summary (versions & refresh time only, zero PII).
  try {
    await bucket.put('mcp/health.json', JSON.stringify({
      ok: failed.length === 0,
      failed,
      refreshedAt: new Date().toISOString(),
      written,
      campuses: Object.fromEntries(CAMPUSES.map((c) => [c, {
        version: campusMetas[c]?.version ?? null,
        updated: campusMetas[c]?.lastUpdated ?? null,
      }])),
    }), { httpMetadata: { contentType: 'application/json' } });
  } catch (e) {
    console.error('mcp/health.json', e);
  }
  return written;
}

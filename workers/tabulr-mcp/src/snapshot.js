// Campus snapshots for the MCP tools, built from Firestore's REST API and
// kept in R2 so tool calls never read Firestore. Everything read here is
// guest-readable under firestore.rules, so no credentials are needed.

export const CAMPUSES = ['hyderabad', 'pilani', 'goa'];
const BASE = 'https://firestore.googleapis.com/v1/projects/timetable-maker-3c8e0/databases/(default)/documents';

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
  const r = await fetch(`${BASE}/${path}`);
  if (r.status === 404) return null;
  if (!r.ok) throw new Error(`Firestore ${r.status} on ${path}`);
  return fields((await r.json()).fields);
}

/** Every doc of a collection, {docId: data}. */
async function listDocs(path) {
  const out = {};
  let pageToken = '';
  do {
    const r = await fetch(`${BASE}/${path}?pageSize=300${pageToken ? `&pageToken=${pageToken}` : ''}`);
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
export async function refresh(bucket) {
  const written = [];
  for (const campus of CAMPUSES) {
    const meta = await getDoc(`campuses/${campus}/metadata/current`);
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
    const body = JSON.stringify({ campus, version: meta.version, updated: meta.lastUpdated, courses, titles });
    await bucket.put(key, body, { customMetadata: { version: String(meta.version) } });
    written.push(key);
  }
  // Branches and prerequisites: shared by every campus.
  const prereqMeta = await getDoc('reference/prerequisites');
  const branchMeta = await getDoc('reference/branches/data/_metadata');
  const version = `${prereqMeta?.lastUpdated}|${branchMeta?.updated_at ?? branchMeta?.lastUpdated}`;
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
    });
    await bucket.put('mcp/reference.json', body, { customMetadata: { version } });
    written.push('mcp/reference.json');
  }
  return written;
}

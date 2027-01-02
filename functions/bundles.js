// Lists every student loads whole, each also kept as one document in `bundles/`.
// Opening one costs a read instead of one per row (776 for prerequisites).
//
// Whoever edits a list already has to move its marker, or students keep their
// saved copies. That move is what rebuilds the copy here, so a new editor or
// script needs nothing extra. Readers match `stamp` with the marker and read
// the rows themselves when it differs: slower, never wrong.
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

if (!admin.apps?.length) admin.initializeApp();

const REGION = "asia-south1";
const CAMPUSES = ["hyderabad", "pilani", "goa"];
const MAX_BYTES = 1_000_000; // Firestore allows 1 MiB a document

/**
 * `marker` is the document that moves when `rows` change, in its field `moves`.
 * `id`: the field the app expects a row's document id in.
 */
const LISTS = {
  prerequisites: { marker: "reference/prerequisites", rows: "reference/prerequisites/courses" },
  branches: { marker: "reference/branches/data/_metadata", rows: "reference/branches/data", id: "_docId" },
  minors: { marker: "admin_metadata/minors", rows: "minors", id: "_id", orderBy: "name" },
  ...Object.fromEntries(CAMPUSES.flatMap((c) => [
    [`professors_${c}`, { marker: `admin_metadata/professors_${c}`, rows: `reference/professors/${c}-entries`, orderBy: "name" }],
    [`exam_seating_${c}`, { marker: `admin_metadata/exam_seating_${c}`, rows: `campuses/${c}/exam_seating`, id: "_docId" }],
    // The course list came first and keeps its own place and field names.
    [`timetable_${c}`, {
      marker: `campuses/${c}/metadata/current`, moves: "version", rows: `campuses/${c}/timetable`,
      at: `campuses/${c}/catalog/timetable`, id: "__code", idOf: (id) => id.replace(/_/g, " "),
      names: { stamp: "version", json: "coursesJson" },
    }],
  ])),
};

/** Firestore's own types as JSON text, the way the app saves them. */
const plain = (v) => {
  if (Array.isArray(v)) return v.map(plain);
  if (typeof v?.toDate === "function") return v.toDate().toISOString();
  if (v && typeof v === "object") return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, plain(x)]));
  return v;
};

const same = (a, b) => (typeof a?.isEqual === "function" ? a.isEqual(b) : a === b);

/**
 * Rebuilds one list's copy. Returns what it did: `published`, `current` (the
 * copy already matches), `moved` (edited meanwhile, so that edit's own run
 * publishes), `no marker` or `too big`.
 */
async function publishBundle(store, name, { dryRun = false, force = false } = {}) {
  const { marker, moves = "lastUpdated", rows, id, idOf = (x) => x, orderBy, at = `bundles/${name}`,
    names = { stamp: "stamp", json: "json" } } = LISTS[name];
  const markerRef = store.doc(marker), bundleRef = store.doc(at);
  const stamp = (await markerRef.get()).data()?.[moves];
  if (stamp == null) return { state: "no marker" };
  if (!force && same((await bundleRef.get()).data()?.[names.stamp], stamp)) return { state: "current" };

  // After the marker: rows are written before or with it, so these are at
  // least as new as the stamp.
  const query = store.collection(rows);
  const docs = (await (orderBy ? query.orderBy(orderBy) : query).get()).docs;
  const json = JSON.stringify(docs.map((d) => ({ ...plain(d.data()), ...(id && { [id]: idOf(d.id) }) })));
  const size = { count: docs.length, bytes: Buffer.byteLength(json) };
  if (size.bytes > MAX_BYTES) return { state: "too big", ...size };
  if (dryRun) return { state: "would publish", ...size };

  // Checked and written together: a slow run must not put its older copy over
  // a newer one, which would leave everyone reading row by row until the next edit.
  const published = await store.runTransaction(async (tx) => {
    if (!same((await tx.get(markerRef)).data()?.[moves], stamp)) return false;
    tx.set(bundleRef, { [names.stamp]: stamp, count: docs.length, [names.json]: json });
    return true;
  });
  return { state: published ? "published" : "moved", ...size };
}

async function onMarker(name) {
  const result = await publishBundle(admin.firestore(), name);
  console[result.state === "too big" ? "error" : "log"](`bundle ${name}`, result);
}

const OPTIONS = { region: REGION, maxInstances: 5, timeoutSeconds: 120, memory: "256MiB" };
exports.bundlePrerequisites = onDocumentWritten(
  { document: LISTS.prerequisites.marker, ...OPTIONS }, () => onMarker("prerequisites"));
exports.bundleBranches = onDocumentWritten(
  { document: LISTS.branches.marker, ...OPTIONS }, () => onMarker("branches"));
// Uploads keep other things here too; only a list's marker shares its name.
exports.bundleLists = onDocumentWritten(
  { document: "admin_metadata/{name}", ...OPTIONS },
  async ({ params: { name } }) => { if (Object.hasOwn(LISTS, name)) await onMarker(name); });

// Until this ran, a new booklet was read course by course by every student
// until an admin next opened the app on that campus.
exports.bundleTimetable = onDocumentWritten(
  { document: "campuses/{campus}/metadata/current", ...OPTIONS },
  async ({ params: { campus } }) => { if (CAMPUSES.includes(campus)) await onMarker(`timetable_${campus}`); });

exports.publishBundle = publishBundle;
exports.LISTS = LISTS;

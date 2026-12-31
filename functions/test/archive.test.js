const { test } = require("node:test");
const assert = require("node:assert/strict");

// admin.js initialises firebase-admin at load time; swap in the stub.
const Module = require("node:module");
const originalResolve = Module._resolveFilename;
const STUB = require.resolve("./helpers/stub-firebase-admin.js");
Module._resolveFilename = function (request, ...args) {
  if (request === "firebase-admin") return STUB;
  return originalResolve.call(this, request, ...args);
};
const { archiveUser, validateArchiveTerm, nextTerm } = require("../admin.js")._test;
Module._resolveFilename = originalResolve;

/** One user's timetables and archives, held in two maps. */
function fakeUser(live, archives = {}) {
  const tx = {
    get: async (ref) => ref.read(),
    set: (ref, data) => { archives[ref.id] = data; },
    delete: (ref) => { delete live[ref.id]; },
  };
  return {
    live, archives,
    firestore: { runTransaction: (fn) => fn(tx) },
    collection: (name) => name === "timetables"
      ? { read: () => ({ docs: Object.entries(live).map(([id, t]) => ({ id, ref: { id }, data: () => ({ timetableData: t }) })) }) }
      : { doc: (id) => ({ id, read: () => ({ data: () => archives[id] }) }) },
  };
}
const sem1 = { academicYear: "2026-2027", semester: 1 };
const KEY = "2026-2027_sem1";
const ids = (a) => a.timetables.map((t) => t.id).sort();

test("archiving moves the term's timetables and leaves the next term's", async () => {
  const u = fakeUser({
    a: { id: "a", term: KEY }, b: { id: "b" }, c: { id: "c", term: "2026-2027_sem2" }, d: { id: "d", term: "2025-2026_sem2" },
  });
  assert.equal(await archiveUser(u, sem1), 3);
  assert.deepEqual(ids(u.archives[KEY]), ["a", "b", "d"]);
  assert.deepEqual(Object.keys(u.live), ["c"]);
});

test("a second run adds to the archive instead of replacing it", async () => {
  const u = fakeUser({ a: { id: "a", term: KEY } });
  await archiveUser(u, sem1);
  assert.equal(await archiveUser(u, sem1), 0); // nothing left: archive untouched
  assert.deepEqual(ids(u.archives[KEY]), ["a"]);
  u.live.late = { id: "late", term: KEY };
  await archiveUser(u, sem1);
  assert.deepEqual(ids(u.archives[KEY]), ["a", "late"]);
});

test("validation rejects malformed archive terms before reading any student data", () => {
  for (const year of [null, 2026, ["2026-2027"], "2026-2026", "2026-2028",
    "2026-2025", "0000-0001", "2026-27", "2026-2027 ", "9998-9999"]) {
    assert.throws(() => validateArchiveTerm(year, 2), {code: "invalid-argument"});
  }
  for (const sem of [null, "2", 0, 3]) {
    assert.throws(() => validateArchiveTerm("2026-2027", sem), {code: "invalid-argument"});
  }
});

test("archive term validation supports both rollovers", () => {
  for (const sem of [1, 2]) {
    assert.doesNotThrow(() => validateArchiveTerm("2026-2027", sem));
  }
  assert.equal(nextTerm("2026-2027", 1), "2026-2027_sem2");
  assert.equal(nextTerm("2026-2027", 2), "2027-2028_sem1");
});

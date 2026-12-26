const { test } = require("node:test");
const assert = require("node:assert/strict");

const Module = require("node:module");
const originalResolve = Module._resolveFilename;
const STUB = require.resolve("./helpers/stub-firebase-admin.js");
Module._resolveFilename = function (request, ...args) {
  if (request === "firebase-admin") return STUB;
  return originalResolve.call(this, request, ...args);
};
const { rebuildSchedules } = require("../admin.js")._test;
Module._resolveFilename = originalResolve;

/** Firestore in a map, refusing what the real one refuses. `beforeCommit` runs once. */
function fakeStore(docs) {
  const data = new Map();
  let clock = 0;
  const fail = (code) => { throw Object.assign(new Error(`code ${code}`), { code }); };
  const put = (path, value) => data.set(path, { value, at: ++clock });
  for (const [k, v] of Object.entries(docs)) put(k, v);
  const snap = (path) => ({
    id: path.split("/").pop(), ref: ref(path), exists: data.has(path),
    updateTime: data.get(path)?.at, data: () => structuredClone(data.get(path)?.value),
  });
  const ref = (path) => ({
    path, id: path.split("/").pop(),
    get: async () => snap(path), set: async (v) => put(path, v),
  });
  const store = {
    commits: 0, beforeCommit: null, put, remove: (path) => data.delete(path), read: (path) => data.get(path)?.value,
    doc: ref,
    collection: (path) => ({
      doc: (id) => ref(`${path}/${id}`),
      get: async () => {
        const list = [...data.keys()].filter((k) => k.startsWith(`${path}/`)).map(snap);
        return { docs: list, forEach: (f) => list.forEach(f) };
      },
    }),
    names: () => [...data].filter(([k]) => k.startsWith(PROFS)).map(([, d]) => d.value.name).sort(),
    batch: () => {
      const checks = [], writes = [];
      return {
        create: (r, v) => { checks.push(() => data.has(r.path) && fail(6)); writes.push(() => put(r.path, v)); },
        set: (r, v) => writes.push(() => put(r.path, v)),
        update: (r, v, { lastUpdateTime }) => {
          checks.push(() => { if (!data.has(r.path)) fail(5); if (data.get(r.path).at !== lastUpdateTime) fail(9); });
          writes.push(() => put(r.path, { ...data.get(r.path).value, ...v }));
        },
        commit: async () => {
          const hook = store.beforeCommit;
          store.beforeCommit = null;
          if (hook) await hook();
          checks.forEach((f) => f());
          writes.forEach((f) => f());
          store.commits++;
        },
      };
    },
  };
  return store;
}

const PROFS = "reference/professors/goa-entries/";
const VERSION = "campuses/goa/metadata/current";
const course = (instructor, hour) => ({ sections: [{ sectionId: "L1", instructor, room: "A1", schedule: [{ days: ["M"], hours: [hour] }] }] });
const seed = () => fakeStore({
  [VERSION]: { version: "1" },
  "campuses/goa/timetable/CS_F111": course("Asha Rao", 1),
  [`${PROFS}a`]: { id: "a", name: "Asha Rao", chamber: "Unavailable", schedule: [] },
});
const roster = [{ name: "Asha Rao", chamber: "X-1" }, { name: "Bilal Khan" }];
const hours = (s) => s.read(`${PROFS}a`).schedule.map((x) => x.hours[0]);

test("running it again changes nothing", async () => {
  const s = seed();
  assert.equal((await rebuildSchedules("goa", { roster, store: s })).professorsUpdated, 2);
  const commits = s.commits;
  assert.equal((await rebuildSchedules("goa", { roster, store: s })).professorsUpdated, 0);
  assert.equal(s.commits, commits);
});

test("two runs at once add a new professor once", async () => {
  const s = seed();
  await Promise.all([rebuildSchedules("goa", { roster, store: s }), rebuildSchedules("goa", { roster, store: s })]);
  assert.deepEqual(s.names(), ["Asha Rao", "Bilal Khan"]);
});

test("a chamber edited during a rebuild is kept", async () => {
  const s = seed();
  s.beforeCommit = () => s.put(`${PROFS}a`, { ...s.read(`${PROFS}a`), chamber: "D-207" });
  await rebuildSchedules("goa", { roster, store: s });
  assert.equal(s.read(`${PROFS}a`).chamber, "D-207");
  assert.deepEqual(hours(s), [1]);
});

test("a professor deleted during a rebuild stays one entry", async () => {
  const s = seed();
  s.beforeCommit = () => s.remove(`${PROFS}a`);
  await rebuildSchedules("goa", { roster, store: s });
  assert.deepEqual(s.names(), ["Asha Rao", "Bilal Khan"]);
});

test("a slow run can't put an old timetable back", async () => {
  const s = seed();
  s.beforeCommit = async () => {
    s.put("campuses/goa/timetable/CS_F111", course("Asha Rao", 5));
    s.put(VERSION, { version: "2" });
    await rebuildSchedules("goa", { roster, store: s });
  };
  await rebuildSchedules("goa", { roster, store: s });
  assert.deepEqual(hours(s), [5]);
  assert.ok(s.read("admin_metadata/professors_goa").lastUpdated);
});

const { test } = require("node:test");
const assert = require("node:assert/strict");

const Module = require("node:module");
const originalResolve = Module._resolveFilename;
const STUB = require.resolve("./helpers/stub-firebase-admin.js");
Module._resolveFilename = function (request, ...args) {
  if (request === "firebase-admin") return STUB;
  return originalResolve.call(this, request, ...args);
};
const { handle, handleData, loadStudent, loadShare, loadProfessors } = require("../mcp.js")._test;
Module._resolveFilename = originalResolve;

async function call({ method = "POST", auth = "Bearer s3cret", body = { email: "a@b.com" }, secret = "s3cret" } = {}) {
  const asked = [];
  const out = { status: 200 };
  const res = {
    status(c) { out.status = c; return this; },
    send(b) { out.body = b; return this; },
    json(b) { out.body = b; return this; },
  };
  await handle({ method, body, get: () => auth }, res, secret, async (e) => { asked.push(e); return e === "a@b.com"; });
  return { ...out, asked };
}

test("only the caller with the secret learns who is an admin", async () => {
  assert.deepEqual((await call()).body, { admin: true });
  assert.deepEqual((await call({ body: { email: "x@b.com" } })).body, { admin: false });
  for (const bad of [{ auth: "Bearer nope" }, { auth: undefined, method: "POST", secret: "other" }, { auth: "Bearer undefined", secret: undefined }, { auth: "Bearer ", secret: "" }]) {
    const r = await call(bad);
    assert.equal(r.status, 401);
    assert.deepEqual(r.asked, []);
  }
});

test("malformed requests never reach the admin list", async () => {
  for (const body of [undefined, {}, { email: 1 }, { email: "" }, { email: "a/b@c.com" }, { email: "no-at" }]) {
    const r = await call({ body: body ?? null });
    assert.equal(r.status, 400);
    assert.deepEqual(r.asked, []);
  }
  assert.equal((await call({ method: "GET" })).status, 405);
});

test("campus and student data go only to the caller with the secret", async () => {
  const ask = async (body, auth = "Bearer s3cret") => {
    const out = { status: 200, loaded: [] };
    const res = { status(c) { out.status = c; return this; }, send() { return this; }, json(b) { out.body = b; return this; } };
    const load = (kind) => async (x) => { out.loaded.push([kind, x]); return { kind }; };
    await handleData({ method: "POST", body, get: () => auth }, res, "s3cret", { campus: load("campus"), minors: load("minors"), student: load("student"), share: load("share") });
    return out;
  };
  assert.deepEqual((await ask({ want: "campus", campus: "goa" })).loaded, [["campus", "goa"]]);
  assert.deepEqual((await ask({ want: "student", email: "a@b.com" })).loaded, [["student", "a@b.com"]]);
  const refused = await ask({ want: "student", email: "a@b.com" }, "Bearer nope");
  assert.deepEqual([refused.status, refused.loaded], [401, []]);
  for (const body of [null, {}, { want: "campus", campus: "../users" }, { want: "student" }, { want: "share", code: "../users/x", email: "a@b.com" }, { want: "share", code: "abcd-1234" }, { want: "cgpa", email: "a@b.com" }]) {
    const r = await ask(body);
    assert.deepEqual([r.status, r.loaded], [400, []]);
  }
});

test("saved timetables are read only once the student has switched it on", async () => {
  const run = async (profile) => {
    const reads = [];
    const at = (path) => ({
      collection: (c) => at(`${path}/${c}`),
      doc: (d) => at(`${path}/${d}`),
      limit: () => at(path),
      get: async () => {
        reads.push(path);
        if (path.endsWith("/profile/data")) return { data: () => profile };
        if (path.endsWith("/timetables")) return { docs: [{ data: () => ({ timetableData: { name: "Plan A", campus: "goa", selectedSections: [{ courseCode: "CS F213", sectionId: "L1" }] } }) }] };
        return { data: () => ({ student_id: "2023A7PS0123G" }) };
      },
    });
    const out = await loadStudent("f20230001@goa.bits-pilani.ac.in", { collection: (c) => at(c) });
    return { out, reads };
  };
  for (const profile of [undefined, {}, { aiAccess: false }, { aiAccess: "true" }]) {
    const { out, reads } = await run(profile);
    assert.deepEqual(out, { on: false });
    assert.deepEqual(reads, ["users/f20230001G/profile/data"]);
  }
  const { out, reads } = await run({ aiAccess: true, primaryBranch: "A7", secondaryBranch: null });
  assert.deepEqual(out, {
    on: true, studentId: "2023A7PS0123G", branches: ["A7"],
    timetables: [{ name: "Plan A", campus: "goa", term: null, updated: null, picks: [["CS F213", "L1"]] }],
  });
  assert.ok(reads.every((p) => !/cgpa|grade|semesters/i.test(p)));
});

test("a shared link opens for BITS accounts only, without naming its owner", async () => {
  const doc = { name: "x", ownerName: "Someone", ownerId: "f1H", campus: "goa", sections: [{ courseCode: "CS F213", sectionId: "L1" }] };
  let paused = false;
  const db = { doc: () => ({ get: async () => ({ data: () => ({ shared_links_off: paused }) }) }), collection: () => ({ doc: (id) => ({ get: async () => ({ data: () => (id === "abcd-1234" ? doc : undefined) }) }) }) };
  const bits = "f20230001@goa.bits-pilani.ac.in";
  assert.deepEqual(await loadShare("abcd-1234", bits, db), { campus: "goa", picks: [["CS F213", "L1"]] });
  assert.deepEqual(await loadShare("abcd-1234", "someone@gmail.com", db), { picks: [] });
  assert.deepEqual(await loadShare("gone-1234", bits, db), { picks: [] });
  paused = true;
  assert.deepEqual(await loadShare("abcd-1234", bits, db), { picks: [] });
});

test("professors omit contact numbers", async () => {
  const profDb = {
    collection: () => ({
      doc: () => ({
        collection: () => ({
          orderBy: () => ({
            get: async () => ({
              docs: [{ data: () => ({ name: "Prof. X", chamber: "A-101", email: "x@hyderabad.bits-pilani.ac.in", contact: "9999999999", schedule: [{ course_code: "CS F212", section_id: "L1", days: ["M"], hours: [3] }] }) }],
            }),
          }),
        }),
      }),
    }),
  };
  const profs = await loadProfessors("hyderabad", profDb);
  assert.equal(profs[0].chamber, "A-101");
  assert.equal(profs[0].contact, undefined);
  assert.equal(profs[0].schedule[0].courseCode, "CS F212");
});

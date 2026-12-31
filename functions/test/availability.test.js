const { test } = require("node:test");
const assert = require("node:assert/strict");
const { availability, observations, catalogue, WINDOW } = require("../availability");

const term = "2026-2027_sem2",
  campus = "goa",
  version = "v1",
  code = "CS F211";
const course = { __code: code, sections: [{ sectionId: "L1" }, { sectionId: "T1" }] };
const bundle = { version, coursesJson: JSON.stringify([course]) };
const row = { id: code + " L1", status: "Open", seats: 4, capacity: 10 };
test("observations reject mismatches and contain only public fields", () => {
  const { courses } = catalogue(bundle, version);
  const parse = (s, at = 123) => observations([{ code, at, sections: [s] }], [code], courses, 120, 125);
  assert.deepEqual(parse({ ...row, number: 123, email: "private", url: "private" })[code].L1, {
    status: "Open",
    seats: 4,
    capacity: 10,
    at: 123,
  });
  for (const change of [
    { seats: 11 },
    { seats: -1 },
    { capacity: 2.5 },
    { id: code + " L2" },
    { status: "Registered" },
  ]) {
    assert.throws(() => parse({ ...row, ...change }));
  }
  assert.throws(() => parse(row, 126));
  assert.throws(() => parse(row, 119));
  assert.throws(() => catalogue(bundle, "v2"));
  const duplicate = catalogue({ ...bundle, coursesJson: JSON.stringify([course, course]) }, version);
  assert.deepEqual(duplicate.courses, {});
  assert.equal(duplicate.unmatched, 4);
});

test(
  "shared availability transactions and revocation",
  { skip: !process.env.FIRESTORE_EMULATOR_HOST },
  async (t) => {
    const admin = require("firebase-admin");
    const app = admin.initializeApp({ projectId: "tabulr-rules-test" }, "availability-test");
    const db = app.firestore();
    t.after(async () => {
      await db.terminate();
      await app.delete();
    });
    let now = Date.now();
    const account = (uid, domain = "goa") => ({
      uid,
      token: {
        email: uid + "@" + domain + ".bits-pilani.ac.in",
        email_verified: true,
        firebase: { sign_in_provider: "google.com" },
      },
    });
    const staff = account("manager"),
      operator = account("operator"),
      student = account("student");
    const handle = availability(
      db,
      {
        getUserByEmail: async (email) => ({
          uid: operator.uid,
          emailVerified: true,
          email,
          providerData: [{ providerId: "google.com" }],
        }),
      },
      () => now,
    );
    const call = (auth, action, fields = {}) =>
      handle({ auth, data: { action, campus, term, version, codes: [code], ...fields } });
    const manage = (action, fields) => call(staff, action, fields);
    const deny = (promise) => assert.rejects(promise, { code: "permission-denied" });
    await db.doc("reference/app_config").set({ current_term: term, registration_off: true });
    await db.doc("admin_emails/" + staff.token.email).set({});
    await db.doc("campuses/goa/metadata/current").set({ version });
    await db.doc("campuses/goa/catalog/timetable").set(bundle);
    await deny(call(student, "dashboard"));
    await deny(call(student, "grant"));
    await deny(call(student, "start"));
    await deny(call(student, "read"));
    await manage("grant", { hours: 1, email: operator.token.email });
    const dash = await call(operator, "dashboard");
    assert.equal(dash.roster, undefined);
    assert.deepEqual(dash.courses[code], ["L1", "T1"]);
    await deny(call(operator, "settings", { field: "enabled", value: true }));
    await deny(call(operator, "clear"));
    const session = (await call(operator, "start")).id;
    const publish = (seq, at, section = row) =>
      call(operator, "publish", { session, seq, snapshots: [{ code, at, sections: [section] }] });
    assert.equal((await publish(1, now)).changed, 1);
    assert.equal((await call(operator, "dashboard")).lastPublished, now);
    assert.equal((await publish(1, now)).duplicate, true);
    await manage("settings", { field: "enabled", value: true });
    await deny(call(student, "read"));
    await db.doc("reference/app_config").update({ registration_off: false });
    await deny(call(account("wrong", "pilani"), "read"));
    const first = await call(student, "read");
    assert.equal(first.rows[row.id].seats, 4);
    assert.equal(first.until, now + WINDOW);
    now += 30000;
    await publish(2, now, { id: row.id, status: "Closed" });
    assert.equal((await publish(3, now - 1000)).changed, 0);
    assert.deepEqual((await call(student, "read")).rows, first.rows);
    const another = await call(account("other"), "read");
    assert.deepEqual(another.rows[row.id], { status: "Closed", at: now });
    const pages = await Promise.all([
      call(student, "read", { codes: ["CS F212"] }),
      call(student, "read", { codes: ["CS F213"] }),
    ]);
    assert.equal(pages[1].until, first.until);
    const window = (await db.doc("availability_windows/student").get()).data();
    assert.equal(Object.keys(JSON.parse(window.snapshot)).length, 3);
    const limited = await call(student, "read", {
      codes: [code, ...Array.from({ length: 39 }, (_, i) => "CS F" + (300 + i))],
    });
    assert.equal(limited.limited, true);
    assert.deepEqual(limited.rows, first.rows);
    const full = (await db.doc("availability_windows/student").get()).data();
    assert.equal(Object.keys(JSON.parse(full.snapshot)).length, 40);
    await manage("settings", { field: "paused", value: true });
    await deny(publish(4, now));
    await manage("settings", { field: "paused", value: false });
    await manage("revoke", { uid: operator.uid });
    await deny(publish(4, now));
    await manage("grant", { hours: 1, email: operator.token.email });
    await assert.rejects(publish(4, now), { code: "failed-precondition" });
    now += WINDOW;
    assert.deepEqual((await call(student, "read")).rows[row.id], { at: now - WINDOW });
    await manage("clear");
    assert.deepEqual((await call(student, "read")).rows, {});
    await db.doc("campuses/goa/metadata/current").update({ version: "v2" });
    const pending = await manage("dashboard");
    assert.equal(pending.ready, false);
    assert.equal(pending.roster.length, 1);
    await assert.rejects(call(operator, "start"), { code: "failed-precondition" });
    now += 3600000;
    await deny(call(operator, "dashboard"));
  },
);

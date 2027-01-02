const { test } = require("node:test");
const assert = require("node:assert/strict");
const admin = require("firebase-admin");

// Against the real Firestore emulator: matching a Timestamp and refusing a slow
// run's write are exactly what a stand-in would get wrong.
const skip = !process.env.FIRESTORE_EMULATOR_HOST && "needs the Firestore emulator";
process.env.GCLOUD_PROJECT ??= "tabulr-rules-test";
const { publishBundle, LISTS } = require("../bundles.js");
const db = () => admin.firestore();
const MARKER = "admin_metadata/professors_goa", ROWS = "reference/professors/goa-entries";
const copy = async (name = "professors_goa") => (await db().doc(`bundles/${name}`).get()).data();

async function seed(stamp) {
  for (const c of ["bundles", ROWS, "minors", "reference/branches/data", "admin_metadata"]) {
    await Promise.all((await db().collection(c).listDocuments()).map((d) => d.delete()));
  }
  await db().doc(`${ROWS}/2`).set({ name: "Bilal Khan", updatedAt: new admin.firestore.Timestamp(1, 0) });
  await db().doc(`${ROWS}/1`).set({ name: "Asha Rao", schedule: [{ days: ["M"], hours: [1] }] });
  if (stamp) await db().doc(MARKER).set({ lastUpdated: stamp, totalProfessors: 2 });
}

test("publishes the rows in the app's order, then leaves a current copy alone", { skip }, async () => {
  const stamp = new admin.firestore.Timestamp(1798103715, 366612000);
  await seed(stamp);
  assert.equal((await publishBundle(db(), "professors_goa", { dryRun: true })).state, "would publish");
  assert.equal(await copy(), undefined);
  assert.equal((await publishBundle(db(), "professors_goa")).state, "published");
  const { stamp: saved, count, json } = await copy();
  assert.ok(saved.isEqual(stamp));
  assert.equal(count, 2);
  assert.deepEqual(JSON.parse(json), [
    { name: "Asha Rao", schedule: [{ days: ["M"], hours: [1] }] },
    { name: "Bilal Khan", updatedAt: "1970-01-01T00:00:01.000Z" },
  ]);
  assert.equal((await publishBundle(db(), "professors_goa")).state, "current");
});

test("an edit during a run leaves the copy to that edit's own run", { skip }, async () => {
  await seed("a");
  const real = db();
  let edited = false;
  const store = {
    doc: (p) => real.doc(p), runTransaction: (f) => real.runTransaction(f),
    collection: (p) => ({ orderBy: (f) => ({ get: async () => {
      const rows = await real.collection(p).orderBy(f).get();
      if (!edited) {
        edited = true;
        await real.doc(`${ROWS}/1`).set({ name: "Asha Rao", chamber: "D-207" });
        await real.doc(MARKER).set({ lastUpdated: "b" });
        assert.equal((await publishBundle(real, "professors_goa")).state, "published");
      }
      return rows;
    } }) }),
  };
  assert.equal((await publishBundle(store, "professors_goa")).state, "moved");
  const { stamp, json } = await copy();
  assert.equal(stamp, "b");
  assert.equal(JSON.parse(json)[0].chamber, "D-207");
});

test("branches and minors keep their ids, the marker row included", { skip }, async () => {
  await seed();
  await db().doc("minors/fin").set({ name: "Finance" });
  await db().doc("admin_metadata/minors").set({ lastUpdated: "m" });
  await db().doc("reference/branches/data/A7").set({ branch_code: "A7" });
  await db().doc("reference/branches/data/_metadata").set({ lastUpdated: "x", branches: ["A7"] });
  await publishBundle(db(), "minors");
  await publishBundle(db(), "branches");
  assert.deepEqual(JSON.parse((await copy("minors")).json), [{ name: "Finance", _id: "fin" }]);
  assert.deepEqual(JSON.parse((await copy("branches")).json).map((b) => b._docId).sort(), ["A7", "_metadata"]);
});

test("a new booklet's course list is published where the app looks, under its own names", { skip }, async () => {
  const at = "campuses/goa/catalog/timetable", live = "campuses/goa/metadata/current";
  for (const d of await db().collection("campuses/goa/timetable").listDocuments()) await d.delete();
  await db().doc(at).set({ version: "1", count: 9, coursesJson: "[]" }); // last term's
  await db().doc("campuses/goa/timetable/CS_F211").set({ sections: [{ sectionId: "L1" }] });
  await db().doc(live).set({ version: "2", lastUpdated: "x" });
  assert.equal((await publishBundle(db(), "timetable_goa")).state, "published");
  assert.deepEqual((await db().doc(at).get()).data(), { version: "2", count: 1, coursesJson: '[{"sections":[{"sectionId":"L1"}],"__code":"CS F211"}]' });
  // A change that leaves the version alone is not a new list.
  await db().doc(live).update({ lastUpdated: "y" });
  assert.equal((await publishBundle(db(), "timetable_goa")).state, "current");
});

test("a list with no marker, or too big for one document, is left to the rows", { skip }, async () => {
  await seed();
  assert.equal((await publishBundle(db(), "professors_goa")).state, "no marker");
  await seed("a");
  for (const i of [3, 4]) await db().doc(`${ROWS}/${i}`).set({ name: `P${i}`, note: "x".repeat(600_000) });
  assert.equal((await publishBundle(db(), "professors_goa")).state, "too big");
  assert.equal(await copy(), undefined);
});

test("each list has a place the app reads", () => {
  assert.equal(Object.keys(LISTS).length, 12);
});

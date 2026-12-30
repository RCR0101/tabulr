const { test } = require("node:test");
const assert = require("node:assert/strict");

const Module = require("node:module");
const originalResolve = Module._resolveFilename;
const STUB = require.resolve("./helpers/stub-firebase-admin.js");
Module._resolveFilename = function (request, ...args) {
  if (request === "firebase-admin") return STUB;
  return originalResolve.call(this, request, ...args);
};
const stub = require(STUB);
const db = stub.firestore();
const firestore = stub.firestore;
stub.firestore = () => db;
const { calendarFeed, _test } = require("../calendar.js");
const { parseSeatingDate, liveSections, docIdFor } = _test;
stub.firestore = firestore;
Module._resolveFilename = originalResolve;

test("revoked and malformed calendar links cannot load a plan or be cached", async () => {
  const token = "a".repeat(24);
  for (const feed of [undefined, { owner: "student", timetableId: "a/b/c" }]) {
    const reads = [];
    db.doc = path => {
      reads.push(path);
      return { get: async () => ({ data: () => feed }) };
    };
    const headers = {};
    const res = {
      set(k, v) { headers[k] = v; },
      status(code) { this.code = code; return this; },
      send() {},
    };
    await calendarFeed({ path: `/cal/${token}.ics`, query: {} }, res);
    assert.equal(res.code, 404);
    assert.equal(headers["Cache-Control"], "private, no-store");
    assert.deepEqual(reads, [`calendar_feeds/${token}`]);
  }
});

test("seating sheet dates parse to calendar dates", () => {
  assert.equal(parseSeatingDate("09 October 26 - 09:30 AM"), "2026-10-09");
  assert.equal(parseSeatingDate("7 May 2027"), "2027-05-07");
  assert.equal(parseSeatingDate("TBA"), null);
});

test("the feed shows a section as it is now, and keeps one that vanished", () => {
  const saved = [
    { courseCode: "CS F211", sectionId: "L1", section: { sectionId: "L1", room: "F102" } },
    { courseCode: "CS F211", sectionId: "L9", section: { sectionId: "L9", room: "G101" } },
  ];
  const courses = { "CS F211": { sections: [{ sectionId: "L1", room: "D311" }] } };
  const out = liveSections(saved, courses);
  assert.equal(out[0].section.room, "D311");
  assert.equal(out[1].section.room, "G101");
});

test("course doc ids match the uploader's", () => {
  assert.equal(docIdFor("CS F211"), "CS_F211");
  assert.equal(docIdFor("BITS F101-2"), "BITS_F101-2");
});

test("a campus pause withholds room assignments before loading the seating list", async () => {
  db.doc = path => {
    assert.equal(path, "reference/app_config");
    return { get: async () => ({ data: () => ({ seating_goa_off: true }) }) };
  };
  assert.deepEqual(await _test.publishedSeating("goa"), {});
});

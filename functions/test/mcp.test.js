const { test } = require("node:test");
const assert = require("node:assert/strict");

const Module = require("node:module");
const originalResolve = Module._resolveFilename;
const STUB = require.resolve("./helpers/stub-firebase-admin.js");
Module._resolveFilename = function (request, ...args) {
  if (request === "firebase-admin") return STUB;
  return originalResolve.call(this, request, ...args);
};
const { handle } = require("../mcp.js")._test;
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

const crypto = require("crypto");
const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const { isAdminEmail } = require("./admin");

const REGION = "asia-south1";
// Shared with the tabulr-mcp Worker, its only caller. The admin list is not
// readable by clients, so nobody else may ask who is on it.
const MCP_CHECK_SECRET = defineSecret("MCP_CHECK_SECRET");

const digest = (s) => crypto.createHash("sha256").update(String(s)).digest();

function authorized(header, secret) {
  if (!secret) return false;
  return crypto.timingSafeEqual(digest(header || ""), digest(`Bearer ${secret}`));
}

/** {email} -> {admin}: lets admins use the MCP server while it is switched off. */
async function handle(req, res, secret, lookup) {
  if (req.method !== "POST") return res.status(405).send("Use POST");
  if (!authorized(req.get("authorization"), secret)) return res.status(401).send("Unauthorized");
  const email = req.body?.email;
  if (typeof email !== "string" || !/^[^\s/@]+@[^\s/@]+$/.test(email)) return res.status(400).send("Bad email");
  return res.json({ admin: await lookup(email) });
}

exports.mcpIsAdmin = onRequest(
  { region: REGION, secrets: [MCP_CHECK_SECRET], maxInstances: 3 },
  (req, res) => handle(req, res, MCP_CHECK_SECRET.value(), isAdminEmail)
);

exports._test = { handle };

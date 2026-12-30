const crypto = require("crypto");
const { onRequest } = require("firebase-functions/v2/https");
const { defineSecret } = require("firebase-functions/params");
const admin = require("firebase-admin");
const { isAdminEmail } = require("./admin");
const { seating, academicEvents } = require("./calendar")._data;
const { deriveUserDocId } = require("./identity");

const REGION = "asia-south1";
// Shared with the tabulr-mcp Worker, its only caller: the admin list is not
// readable by clients, and a student's data is readable only by them.
const MCP_CHECK_SECRET = defineSecret("MCP_CHECK_SECRET");

const digest = (s) => crypto.createHash("sha256").update(String(s)).digest();

function authorized(header, secret) {
  if (!secret) return false;
  return crypto.timingSafeEqual(digest(header || ""), digest(`Bearer ${secret}`));
}

const isEmail = (v) => typeof v === "string" && /^[^\s/@]+@[^\s/@]+$/.test(v);

/** Whether the caller may go on; answers the request itself if not. */
function admitted(req, res, secret) {
  if (req.method !== "POST") res.status(405).send("Use POST");
  else if (!authorized(req.get("authorization"), secret)) res.status(401).send("Unauthorized");
  else return true;
  return false;
}

/** {email} -> {admin}: lets admins use the MCP server while it is switched off. */
async function handle(req, res, secret, lookup) {
  if (!admitted(req, res, secret)) return;
  const email = req.body?.email;
  if (!isEmail(email)) return res.status(400).send("Bad email");
  return res.json({ admin: await lookup(email) });
}

/**
 * What the MCP tools need that only signed-in users may read:
 *   {want: "campus", campus}              course history, academic calendar, exam seating
 *   {want: "minors"}                      the minor catalogue
 *   {want: "professors", campus}          professor chambers, emails and schedules
 *   {want: "student", email}              one student's saved timetables, if they allow it
 *   {want: "share", code, email}          a timetable someone shared by link
 */
async function handleData(req, res, secret, load) {
  if (!admitted(req, res, secret)) return;
  const { want, campus, email, code } = req.body || {};
  const validCampus = ["hyderabad", "pilani", "goa"].includes(campus);
  if (want === "campus" && validCampus) return res.json(await load.campus(campus));
  if (want === "minors") return res.json(await load.minors());
  if (want === "professors" && validCampus) return res.json(await load.professors(campus));
  if (want === "student" && isEmail(email)) return res.json(await load.student(email));
  if (want === "share" && isEmail(email) && /^[a-z0-9-]{8,64}$/.test(code)) return res.json(await load.share(code, email));
  return res.status(400).send("Bad request");
}

async function loadCampus(campus) {
  const [history, calendar, seats] = await Promise.all([
    admin.firestore().doc(`campuses/${campus}/catalog/course_history`).get(), academicEvents(campus), seating(campus),
  ]);
  return { history: JSON.parse(history.data()?.entriesJson || "[]"), calendar, seating: seats };
}

async function loadMinors() {
  const snap = await admin.firestore().collection("minors").get();
  return snap.docs.map((d) => {
    const { name, minCourses, minUnits, groups, campuses, status, needsReview } = d.data();
    return { name, minCourses, minUnits, groups, campuses, verified: status ? status === "verified" : !needsReview };
  });
}

/**
 * Signed-in-only professor directory (firestore.rules: reference/professors).
 * Omits `contact` phone numbers to avoid leaking personal contact info to AI chats.
 */
async function loadProfessors(campus, db = admin.firestore()) {
  const snap = await db.collection("reference").doc("professors").collection(`${campus}-entries`).orderBy("name").get();
  return snap.docs.map((d) => {
    const { name, chamber, email, schedule } = d.data() || {};
    return {
      name: String(name || "").slice(0, 120),
      chamber: String(chamber || "Unavailable").slice(0, 60),
      ...(email ? { email: String(email).slice(0, 120) } : {}),
      schedule: (Array.isArray(schedule) ? schedule : []).map((e) => ({
        courseCode: e.course_code || e.courseCode || "",
        courseTitle: e.course_title || e.courseTitle || "",
        sectionId: e.section_id || e.sectionId || "",
        room: e.room || "",
        days: Array.isArray(e.days) ? e.days : [],
        hours: Array.isArray(e.hours) ? e.hours : [],
      })),
    };
  });
}

/** users/<id>, as AuthService.docIdFor derives it. */
async function userDocId(email) {
  const bits = deriveUserDocId(email);
  if (bits) return bits;
  try {
    return `ext_${(await admin.auth().getUserByEmail(email)).uid}`;
  } catch (_) {
    return null; // never signed in to Tabulr
  }
}

/**
 * Only with `aiAccess`, the student's own switch under Connect AI, which the
 * rules let nobody else write. Grades live in other documents and are never
 * read here.
 */
async function loadStudent(email, db = admin.firestore()) {
  const id = await userDocId(email);
  if (!id) return { on: false };
  const user = db.collection("users").doc(id);
  const profile = (await user.collection("profile").doc("data").get()).data() || {};
  if (profile.aiAccess !== true) return { on: false };
  const [saved, seat] = await Promise.all([
    user.collection("timetables").limit(50).get(),
    user.collection("exam_seating_prefs").doc("data").get(),
  ]);
  return {
    on: true,
    studentId: profile.studentId || seat.data()?.student_id || null,
    branches: [profile.primaryBranch, profile.secondaryBranch].filter(Boolean),
    timetables: saved.docs.map((d) => d.data().timetableData).filter(Boolean).map((t) => ({
      name: String(t.name || "Untitled"), campus: t.campus || "hyderabad", term: t.term || null, updated: t.updatedAt || null,
      picks: picksOf(t.selectedSections),
    })),
  };
}

exports.mcpIsAdmin = onRequest(
  { region: REGION, secrets: [MCP_CHECK_SECRET], maxInstances: 3 },
  (req, res) => handle(req, res, MCP_CHECK_SECRET.value(), isAdminEmail)
);

/** [course, section] pairs. A project added without a section has none to check. */
const picksOf = (sections) => (sections || [])
  .filter((s) => s.sectionId !== "TBA")
  .map((s) => [s.courseCode, s.sectionId]);

/** Only BITS accounts reach this server, so shares open for them alone here. The owner isn't named. */
async function loadShare(code, email, db = admin.firestore()) {
  if (!deriveUserDocId(email)) return { picks: [] };
  if ((await db.doc("reference/app_config").get()).data()?.shared_links_off === true) return { picks: [] };
  const t = (await db.collection("shared_timetables").doc(code).get()).data();
  if (!t) return { picks: [] };
  return {
    campus: t.campus || "hyderabad",
    ...(t.term ? { term: t.term } : {}),
    picks: picksOf(t.sections),
  };
}

exports.mcpData = onRequest(
  { region: REGION, secrets: [MCP_CHECK_SECRET], maxInstances: 5 },
  (req, res) => handleData(req, res, MCP_CHECK_SECRET.value(), {
    campus: loadCampus, minors: loadMinors, professors: loadProfessors, student: loadStudent, share: loadShare,
  })
);

exports._test = { handle, handleData, loadStudent, loadShare, loadProfessors };

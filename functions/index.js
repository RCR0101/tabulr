const { onCall, HttpsError } = require("firebase-functions/v2/https");
const { deriveUserDocId } = require("./identity");
const admin = require("firebase-admin");

admin.initializeApp();
const db = admin.firestore();
const FieldValue = admin.firestore.FieldValue;
const Timestamp = admin.firestore.Timestamp;

const REGION = "asia-south1";
const REP_COLLECTION = "reputation";
const ANN_COLLECTION = "announcements";

// ─── Shared helpers ───

const SCORE_FLOOR = -20;
const SUSPENSION_DAYS = 7;
const MAX_EVENTS = 50;

const VALID_EVENTS = {
  source_attached:          { points: 2 },
  post_removed_inaccuracy:  { points: -15 },
  post_disputed:            { points: -4 },
  correction_accepted:      { points: [-12, -8] },
  correct_flag:             { points: [14, 8] },
  post_community_verified:  { points: 10 },
  confirmed_verified_post:  { points: 1 },
  denied_incorrect_post:    { points: 2 },
  confirmed_incorrect_post: { points: -3 },
};

function isValidEvent(type, points) {
  const rule = VALID_EVENTS[type];
  if (!rule) return false;
  if (Array.isArray(rule.points)) return rule.points.includes(points);
  return rule.points === points;
}

// Award values come from VALID_EVENTS so a call site cannot silently disagree
// with the table isValidEvent checks against — a mismatch used to make
// addRepEvent drop the event with no error. `scalarPoints` is for the fixed
// awards; the two variable ones (correction_accepted, correct_flag) pick from
// their table array by index.
function scalarPoints(type) {
  const rule = VALID_EVENTS[type];
  if (!rule || Array.isArray(rule.points)) {
    throw new Error(`scalarPoints called for non-scalar event: ${type}`);
  }
  return rule.points;
}


// ─── Input validation ───
//
// These callables run on the Admin SDK, so firestore.rules does not apply and
// the bounds it puts on client writes have to be restated here. Several of
// these fields land on the announcement doc every reader downloads.

const LIMITS = {
  reason: 500,
  counterSourceUrl: 500,
  confidence: 40,
  note: 1000,
  correctionText: 2000,
  correctionSource: 500,
};

/** Required string field: must be a non-empty string within its bound. */
function requireString(value, field, max) {
  if (typeof value !== "string") {
    throw new HttpsError("invalid-argument", `${field} must be a string`);
  }
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    throw new HttpsError("invalid-argument", `${field} must not be empty`);
  }
  if (trimmed.length > max) {
    throw new HttpsError(
      "invalid-argument",
      `${field} must be at most ${max} characters`
    );
  }
  return trimmed;
}

/** Optional string field: null/undefined passes through, anything else is bounded. */
function optionalString(value, field, max) {
  if (value == null) return null;
  return requireString(value, field, max);
}

// collection().doc() accepts an odd-segment path, so an unchecked id like
// "a/b/c" steers the write into a nested subcollection.
const DOC_ID_RE = /^[A-Za-z0-9_-]{1,64}$/;

function requireAnnouncementId(value) {
  if (typeof value !== "string" || !DOC_ID_RE.test(value)) {
    throw new HttpsError("invalid-argument", "Invalid announcementId");
  }
  return value;
}

function campusFromEmail(email) {
  const d = String(email || "").split("@")[1]?.toLowerCase() || "";
  if (d === "hyderabad.bits-pilani.ac.in") return "hyderabad";
  if (d === "pilani.bits-pilani.ac.in") return "pilani";
  if (d === "goa.bits-pilani.ac.in") return "goa";
  return null;
}

function requireCampusAuth(request) {
  if (!request.auth) {
    throw new HttpsError("unauthenticated", "Must be signed in");
  }
  const token = request.auth.token || {};
  if (token.email_verified !== true || token.firebase?.sign_in_provider !== "google.com") {
    throw new HttpsError("permission-denied", "Verified Google sign-in required");
  }
  const email = token.email || "";
  const campus = campusFromEmail(email);
  if (!campus) {
    throw new HttpsError("permission-denied", "Hyderabad, Pilani or Goa BITS accounts only");
  }
  const docId = deriveUserDocId(email);
  if (!docId) {
    throw new HttpsError("permission-denied", "Unrecognized email");
  }
  return { docId, campus };
}

// Called inside the reaction transaction, after requireCampusAuth has
// checked the Google account. Reports and author deletions remain available.
async function requireParticipation(tx, campus, email, database = db) {
  const config = await tx.get(database.doc("reference/app_config"));
  if (config.data()?.[`updates_${campus}_off`] !== true) return;
  if (!email.includes("/") && (await tx.get(database.doc(`admin_emails/${email.toLowerCase()}`))).exists) return;
  throw new HttpsError("failed-precondition", "Posting and reactions are paused for your campus.");
}

function assertSameCampus(annData, callerCampus) {
  if ((annData.campus || "hyderabad") !== callerCampus) {
    throw new HttpsError("permission-denied", "Announcement belongs to another campus");
  }
}

// Event types that may be awarded at most once per announcement (per user).
// Prevents self-farming of repeatable client events like source_attached.
//
// The verification payouts are included because verificationState can move
// back and forth: a high-weight user toggling confirm<->deny oscillates the
// state and would otherwise re-award every transition. Deduping covers the
// penalty (confirmed_incorrect_post) too, so nobody is punished twice for the
// same post either.
const DEDUP_EVENTS = new Set([
  "source_attached",
  "post_removed_inaccuracy",
  "post_community_verified",
  "confirmed_verified_post",
  "denied_incorrect_post",
  "confirmed_incorrect_post",
]);

async function addRepEvent({ uid, type, points, description, announcementId }) {
  if (!isValidEvent(type, points)) return;

  const ref = db.collection(REP_COLLECTION).doc(uid);
  await db.runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.exists ? snap.data() : {};

    // Idempotency: dedupable events are awarded once per announcement. The
    // `awarded` map is never trimmed (unlike `events`), so this can't be
    // bypassed by flooding the events list.
    const awarded = data.awarded || {};
    const dedupKey =
      DEDUP_EVENTS.has(type) && announcementId
        ? `${type}_${announcementId}`
        : null;
    if (dedupKey && awarded[dedupKey]) return; // already awarded — no-op

    const suspendedUntil = data.suspendedUntil
      ? data.suspendedUntil.toDate()
      : null;
    if (suspendedUntil && new Date() < suspendedUntil) return;

    let newScore = (data.score || 0) + points;
    let newSuspendedUntil = suspendedUntil;
    if (newScore <= SCORE_FLOOR) {
      newScore = 0;
      newSuspendedUntil = new Date(
        Date.now() + SUSPENSION_DAYS * 24 * 60 * 60 * 1000
      );
    }

    const event = {
      type,
      points,
      timestamp: Timestamp.now(),
      announcementId: announcementId || null,
      description,
    };
    const events = [event, ...(data.events || [])];
    if (events.length > MAX_EVENTS) events.length = MAX_EVENTS;

    tx.set(ref, {
      score: newScore,
      lastActive: Timestamp.now(),
      suspendedUntil: newSuspendedUntil
        ? Timestamp.fromDate(newSuspendedUntil)
        : null,
      events,
      // Preserve prior awards and record this one when dedupable.
      awarded: dedupKey ? { ...awarded, [dedupKey]: true } : awarded,
    });
  });
}

async function getReputation(uid) {
  const doc = await db.collection(REP_COLLECTION).doc(uid).get();
  if (!doc.exists) return { score: 0, isSuspended: false, flagWeight: 1 };
  const data = doc.data();
  const score = data.score || 0;
  const suspendedUntil = data.suspendedUntil
    ? data.suspendedUntil.toDate()
    : null;
  const isSuspended = suspendedUntil && new Date() < suspendedUntil;

  let flagWeight = 1;
  if (score >= 100) flagWeight = 3;
  else if (score >= 50) flagWeight = 2;

  return { score, isSuspended, flagWeight };
}

function getDisputeQuorum(source) {
  if (!source || !source.type) return 3;
  const highTypes = ["officialLink", "emailScreenshot", "lmsLink"];
  const medTypes = ["photo", "crossReference"];
  if (highTypes.includes(source.type)) return 8;
  if (medTypes.includes(source.type)) return 6;
  if (source.type === "secondhand") return 4;
  return 3;
}

function computeVerificationState(cw, dw) {
  const total = cw + dw;
  if (total === 0) return "unverified";
  if (dw > 0 && dw >= cw * 2) return "likely_incorrect";
  if (dw > 0 && total > 0 && dw >= total * 0.25) return "contested";
  if (cw >= 3 && (total === 0 || dw < total * 0.25)) return "community_verified";
  return "partially_verified";
}

// ─── Reputation functions ───

const CLIENT_ALLOWED_EVENTS = new Set(["source_attached"]);

exports.addReputationEvent = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId } = requireCampusAuth(request);

  const { targetUid, type, points } = request.data;
  if (!targetUid || !type || points == null) {
    throw new HttpsError("invalid-argument", "Missing required fields");
  }
  // Stored verbatim in the reputation event log.
  const description = requireString(request.data.description, "description", 200);
  // Optional for client events that are not tied to an announcement.
  const announcementId = request.data.announcementId == null
    ? null
    : requireAnnouncementId(request.data.announcementId);
  if (!CLIENT_ALLOWED_EVENTS.has(type)) {
    throw new HttpsError("permission-denied", "Event type not allowed from client");
  }
  if (targetUid !== callerDocId) {
    throw new HttpsError("permission-denied", "Can only modify own reputation");
  }
  if (!isValidEvent(type, points)) {
    throw new HttpsError(
      "invalid-argument",
      `Invalid event type/points: ${type}/${points}`
    );
  }

  // source_attached is a positive, repeatable client event — gate it so a user
  // can only earn it once, for an announcement they actually authored. Combined
  // with the per-announcement dedup in addRepEvent, this blocks self-farming.
  if (type === "source_attached") {
    if (!announcementId) {
      throw new HttpsError("invalid-argument", "announcementId required");
    }
    const annSnap = await db.collection(ANN_COLLECTION).doc(announcementId).get();
    if (!annSnap.exists || annSnap.data().authorUid !== callerDocId) {
      throw new HttpsError(
        "permission-denied",
        "Announcement not found or not authored by caller"
      );
    }
  }

  await addRepEvent({ uid: targetUid, type, points, description, announcementId });
  return { success: true };
});

exports.touchReputationActivity = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId } = requireCampusAuth(request);

  const { targetUid } = request.data;
  if (!targetUid) {
    throw new HttpsError("invalid-argument", "Missing targetUid");
  }
  if (targetUid !== callerDocId) {
    throw new HttpsError("permission-denied", "Can only touch own activity");
  }

  await db
    .collection(REP_COLLECTION)
    .doc(targetUid)
    .set({ lastActive: FieldValue.serverTimestamp() }, { merge: true });
  return { success: true };
});

// ─── Announcement: Delete ───

async function deleteAnnouncementForCaller({
  callerDocId,
  callerCampus,
  announcementId,
  database = db,
  addReputation = addRepEvent,
}) {
  const annRef = database.collection(ANN_COLLECTION).doc(announcementId);
  const annSnap = await annRef.get();
  if (!annSnap.exists) {
    // A previous recursive delete may have removed the parent before all
    // descendants. Retrying against the path cleans any orphaned children.
    await database.recursiveDelete(annRef);
    return { success: true, deleted: false };
  }

  const data = annSnap.data();
  if (callerCampus) assertSameCampus(data, callerCampus);
  if (data.authorUid !== callerDocId) {
    throw new HttpsError(
      "permission-denied",
      "Can only delete an announcement you authored"
    );
  }

  const state = data.disputeState || "undisputed";
  if (state === "disputed" || state === "correction_accepted") {
    await addReputation({
      uid: callerDocId,
      type: "post_removed_inaccuracy",
      points: scalarPoints("post_removed_inaccuracy"),
      description: "Post removed while in " + state + " state",
      announcementId,
    });
  }

  // Firestore does not cascade subcollections. Admin recursiveDelete removes
  // votes, flags and verifications without asking the client to bypass rules.
  await database.recursiveDelete(annRef);
  return { success: true, deleted: true };
}

exports.deleteAnnouncement = onCall(
  { region: REGION, maxInstances: 10, enforceAppCheck: false },
  async (request) => {
    const { docId: callerDocId, campus: callerCampus } = requireCampusAuth(request);
    const announcementId = requireAnnouncementId(request.data.announcementId);
    return deleteAnnouncementForCaller({ callerDocId, callerCampus, announcementId });
  }
);

// ─── Announcement: Vote ───

exports.toggleVote = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId, campus: callerCampus } = requireCampusAuth(request);

  const announcementId = requireAnnouncementId(request.data.announcementId);
  const { voteValue } = request.data;
  if (voteValue !== 1 && voteValue !== -1) {
    throw new HttpsError("invalid-argument", "Invalid voteValue");
  }

  const annRef = db.collection(ANN_COLLECTION).doc(announcementId);
  const voteRef = annRef.collection("votes").doc(callerDocId);

  await db.runTransaction(async (tx) => {
    await requireParticipation(tx, callerCampus, request.auth.token.email);
    const [voteSnap, annSnap] = await Promise.all([
      tx.get(voteRef),
      tx.get(annRef),
    ]);
    if (!annSnap.exists) return;
    assertSameCampus(annSnap.data(), callerCampus);

    const existingVote = voteSnap.exists
      ? (voteSnap.data().vote ?? null)
      : null;

    let upDelta = 0;
    let downDelta = 0;

    if (existingVote === null) {
      if (voteValue === 1) upDelta = 1;
      else downDelta = 1;
      tx.set(voteRef, { vote: voteValue, uid: callerDocId });
    } else if (existingVote === voteValue) {
      if (voteValue === 1) upDelta = -1;
      else downDelta = -1;
      tx.delete(voteRef);
    } else {
      if (voteValue === 1) {
        upDelta = 1;
        downDelta = -1;
      } else {
        upDelta = -1;
        downDelta = 1;
      }
      tx.set(voteRef, { vote: voteValue, uid: callerDocId });
    }

    tx.update(annRef, {
      upvotes: FieldValue.increment(upDelta),
      downvotes: FieldValue.increment(downDelta),
    });
  });

  return { success: true };
});

// ─── Announcement: Flag ───

exports.submitFlag = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId, campus: callerCampus } = requireCampusAuth(request);

  // reason/counterSourceUrl become topFlagReason/topFlagCounterSource on the
  // announcement itself, which every reader of that course's feed downloads.
  const announcementId = requireAnnouncementId(request.data.announcementId);
  const reason = requireString(request.data.reason, "reason", LIMITS.reason);
  const counterSourceUrl = optionalString(
    request.data.counterSourceUrl, "counterSourceUrl", LIMITS.counterSourceUrl);
  const confidence = optionalString(
    request.data.confidence, "confidence", LIMITS.confidence);

  const rep = await getReputation(callerDocId);
  if (rep.isSuspended) {
    throw new HttpsError("permission-denied", "Account suspended");
  }

  const annRef = db.collection(ANN_COLLECTION).doc(announcementId);
  const flagRef = annRef.collection("flags").doc(callerDocId);

  let becameDisputed = false;

  await db.runTransaction(async (tx) => {
    const [existingFlag, annSnap] = await Promise.all([
      tx.get(flagRef),
      tx.get(annRef),
    ]);
    if (existingFlag.exists) return;
    if (!annSnap.exists) return;

    const annData = annSnap.data();
    assertSameCampus(annData, callerCampus);
    const weight = rep.flagWeight;

    tx.set(flagRef, {
      uid: callerDocId,
      reason,
      counterSourceUrl: counterSourceUrl || null,
      confidence: confidence || "fairly_sure",
      weight,
      timestamp: FieldValue.serverTimestamp(),
    });

    const currentFlagWeight = annData.totalFlagWeight || 0;
    const newFlagWeight = currentFlagWeight + weight;
    const quorum = getDisputeQuorum(annData.source);

    const updates = {
      totalFlagWeight: FieldValue.increment(weight),
    };

    if (
      !annData.topFlagReason ||
      weight > (currentFlagWeight / 2)
    ) {
      updates.topFlagReason = reason;
      if (counterSourceUrl) {
        updates.topFlagCounterSource = counterSourceUrl;
      }
    }

    if (
      newFlagWeight >= quorum &&
      (annData.disputeState || "undisputed") === "undisputed"
    ) {
      updates.disputeState = "disputed";
      becameDisputed = true;
    }

    tx.update(annRef, updates);
  });

  if (becameDisputed) {
    const annSnap = await annRef.get();
    const authorUid = annSnap.data()?.authorUid;
    if (authorUid) {
      await addRepEvent({
        uid: authorUid,
        type: "post_disputed",
        points: scalarPoints("post_disputed"),
        description: "Post flagged as incorrect by community",
        announcementId,
      });
    }
  }

  await db
    .collection(REP_COLLECTION)
    .doc(callerDocId)
    .set({ lastActive: FieldValue.serverTimestamp() }, { merge: true });

  return { success: true };
});

// ─── Announcement: Verify ───

exports.submitVerification = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId, campus: callerCampus } = requireCampusAuth(request);

  const announcementId = requireAnnouncementId(request.data.announcementId);
  const { type } = request.data;
  if (type !== "confirm" && type !== "deny") {
    throw new HttpsError("invalid-argument", "Invalid type");
  }
  const note = optionalString(request.data.note, "note", LIMITS.note);

  const rep = await getReputation(callerDocId);
  if (rep.isSuspended) {
    throw new HttpsError("permission-denied", "Account suspended");
  }

  const isConfirm = type === "confirm";
  const annRef = db.collection(ANN_COLLECTION).doc(announcementId);
  const verifRef = annRef.collection("verifications").doc(callerDocId);

  // The label, the payout claims and the dispute flip are decided inside the
  // transaction, from the weights it writes. Recomputed afterwards from a
  // fresh read, two concurrent votes could each see the other's weights and
  // store a label that disagreed with them, or both claim the same payout.
  const outcome = await db.runTransaction(async (tx) => {
    await requireParticipation(tx, callerCampus, request.auth.token.email);
    const [existing, annSnap] = await Promise.all([
      tx.get(verifRef),
      tx.get(annRef),
    ]);
    if (!annSnap.exists) return null;
    const annData = annSnap.data();
    assertSameCampus(annData, callerCampus);

    const weight = rep.flagWeight;
    let dConfirm = 0;
    let dDeny = 0;
    const updates = {};

    if (existing.exists) {
      const oldType = existing.data().type;
      const oldWeight = existing.data().weight || 1;
      const wasConfirm = oldType === "confirm";
      if (wasConfirm === isConfirm) return null;

      dConfirm = isConfirm ? weight : -oldWeight;
      dDeny = isConfirm ? -oldWeight : weight;
      updates.confirmCount = FieldValue.increment(isConfirm ? 1 : -1);
      updates.denyCount = FieldValue.increment(isConfirm ? -1 : 1);
    } else if (isConfirm) {
      dConfirm = weight;
      updates.confirmCount = FieldValue.increment(1);
    } else {
      dDeny = weight;
      updates.denyCount = FieldValue.increment(1);
    }
    if (dConfirm) updates.confirmWeight = FieldValue.increment(dConfirm);
    if (dDeny) updates.denyWeight = FieldValue.increment(dDeny);

    const cw = (annData.confirmWeight || 0) + dConfirm;
    const dw = (annData.denyWeight || 0) + dDeny;
    const oldState = annData.verificationState || "unverified";
    const newState = computeVerificationState(cw, dw);
    // Each terminal state pays out at most once per announcement.
    const payouts = annData.payouts || {};
    const payVerified = newState === "community_verified" &&
      oldState !== "community_verified" && !!annData.authorUid &&
      !payouts.community_verified;
    const payIncorrect = newState === "likely_incorrect" &&
      oldState !== "likely_incorrect" && !payouts.likely_incorrect;
    if (newState !== oldState) updates.verificationState = newState;
    if (payVerified) updates["payouts.community_verified"] = true;
    if (payIncorrect) updates["payouts.likely_incorrect"] = true;

    // Deny votes count toward the dispute quorum.
    if (!isConfirm &&
        (annData.disputeState || "undisputed") === "undisputed" &&
        (annData.totalFlagWeight || 0) + Math.round(dw * 0.5) >=
          getDisputeQuorum(annData.source)) {
      updates.disputeState = "disputed";
    }

    tx.update(annRef, updates);
    tx.set(verifRef, {
      uid: callerDocId,
      type,
      note: note || null,
      weight,
      timestamp: FieldValue.serverTimestamp(),
    });
    return { authorUid: annData.authorUid, payVerified, payIncorrect };
  });

  if (outcome?.payVerified) {
    await addRepEvent({
      uid: outcome.authorUid,
      type: "post_community_verified",
      points: scalarPoints("post_community_verified"),
      description: "Post reached community verified status",
      announcementId,
    });
    const verifs = await annRef.collection("verifications").get();
    for (const v of verifs.docs) {
      if (v.data().type === "confirm") {
        await addRepEvent({
          uid: v.id,
          type: "confirmed_verified_post",
          points: scalarPoints("confirmed_verified_post"),
          description: "Confirmed a post that reached community verified",
          announcementId,
        });
      }
    }
  }

  if (outcome?.payIncorrect) {
    const verifs = await annRef.collection("verifications").get();
    for (const v of verifs.docs) {
      if (v.data().type === "deny") {
        await addRepEvent({
          uid: v.id,
          type: "denied_incorrect_post",
          points: scalarPoints("denied_incorrect_post"),
          description: "Denied a post later found likely incorrect",
          announcementId,
        });
      } else if (v.data().type === "confirm") {
        await addRepEvent({
          uid: v.id,
          type: "confirmed_incorrect_post",
          points: scalarPoints("confirmed_incorrect_post"),
          description: "Confirmed a post later found likely incorrect",
          announcementId,
        });
      }
    }
  }

  await db
    .collection(REP_COLLECTION)
    .doc(callerDocId)
    .set({ lastActive: FieldValue.serverTimestamp() }, { merge: true });

  return { success: true };
});

// ─── Announcement: Accept Correction ───

exports.acceptCorrection = onCall({ region: REGION, maxInstances: 10, enforceAppCheck: false }, async (request) => {
  const { docId: callerDocId, campus: callerCampus } = requireCampusAuth(request);

  // Both land on the public announcement document (see the update below).
  const announcementId = requireAnnouncementId(request.data.announcementId);
  const correctionText = requireString(
    request.data.correctionText, "correctionText", LIMITS.correctionText);
  const correctionSource = optionalString(
    request.data.correctionSource, "correctionSource", LIMITS.correctionSource);

  const annRef = db.collection(ANN_COLLECTION).doc(announcementId);

  // Only a disputed post can accept a correction, and only once: the state
  // check and the flip share a transaction. Without it, repeat calls (or calls
  // on a post nobody disputed) paid the first flagger again each time, so two
  // accounts could farm reputation; the UI's gate doesn't bind the callable.
  const annData = await db.runTransaction(async (tx) => {
    const snap = await tx.get(annRef);
    if (!snap.exists) {
      throw new HttpsError("not-found", "Announcement not found");
    }
    const data = snap.data();
    assertSameCampus(data, callerCampus);
    if (data.authorUid !== callerDocId) {
      throw new HttpsError("permission-denied", "Only the author can accept corrections");
    }
    if ((data.disputeState || "undisputed") !== "disputed") {
      throw new HttpsError("failed-precondition", "This post has no open dispute");
    }
    tx.update(annRef, {
      disputeState: "correction_accepted",
      correctionText,
      correctionSource: correctionSource || null,
    });
    return data;
  });

  const conf = annData.confidence || "fairly_sure";
  // [certain, fairly_sure]
  const penalty = VALID_EVENTS.correction_accepted.points[conf === "certain" ? 0 : 1];

  await addRepEvent({
    uid: callerDocId,
    type: "correction_accepted",
    points: penalty,
    description: "Accepted correction on own post",
    announcementId,
  });

  // Only the earliest flag is needed. Reading the whole subcollection also
  // ordered by document id (the flagger's uid), so "first correct flag" was
  // really "alphabetically-first uid" — ordering by timestamp fixes the cost
  // and the attribution.
  const flagsSnap = await annRef
    .collection("flags")
    .orderBy("timestamp")
    .limit(1)
    .get();
  if (flagsSnap.docs.length > 0) {
    const firstFlag = flagsSnap.docs[0];
    const flaggerUid = firstFlag.id;
    const hasCounterSource = !!firstFlag.data().counterSourceUrl;
    await addRepEvent({
      uid: flaggerUid,
      type: "correct_flag",
      // [withCounterSource, without]
      points: VALID_EVENTS.correct_flag.points[hasCounterSource ? 0 : 1],
      description: hasCounterSource
        ? "First correct flag with counter-source"
        : "First correct flag on incorrect post",
      announcementId,
    });
  }

  return { success: true };
});

// ─── Admin functions (Node.js — checkAdmin, professors) ───
// uploadTimetable and uploadExamSeating are in functions-python/
// Exposed for functions/test/validation.test.js only; not a callable.
exports._test = {
  requireParticipation,
  requireString,
  optionalString,
  requireAnnouncementId,
  deleteAnnouncementForCaller,
};

const adminFunctions = require("./admin");
exports.checkAdminStatus = adminFunctions.checkAdminStatus;
exports.getAdmins = adminFunctions.getAdmins;
exports.rebuildProfessorSchedules = adminFunctions.rebuildProfessorSchedules;
exports.onTimetableChanged = adminFunctions.onTimetableChanged;

const { bundlePrerequisites, bundleBranches, bundleLists, bundleTimetable } = require("./bundles");
Object.assign(exports, { bundlePrerequisites, bundleBranches, bundleLists, bundleTimetable });

const calendarFunctions = require("./calendar");
exports.exportIcs = calendarFunctions.exportIcs;
exports.calendarFeed = calendarFunctions.calendarFeed;
exports.archiveTimetables = adminFunctions.archiveTimetables;

exports.mcpIsAdmin = require("./mcp").mcpIsAdmin;
exports.mcpData = require("./mcp").mcpData;

exports.registrationAvailability = onCall(
  { region: REGION, maxInstances: 30 },
  request => require("./availability").availability(db, admin.auth())(request)
);

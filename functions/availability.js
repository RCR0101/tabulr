// Private registration data. Only the callables below read or write these
// collections. The browser reader is a source of observations, not authority.
const { HttpsError } = require("firebase-functions/v2/https");
const { randomUUID } = require("node:crypto");
const { deriveUserDocId } = require("./identity");
const WINDOW = 900000;
const MAX = 40;
const CAMPUSES = ["hyderabad", "pilani", "goa"];
const CODE = /^[A-Z]{2,8} [A-Z]\d{3}(?:[A-Z]|-\d)?$/;
const SECTION = /^[A-Z]+\d+[A-Z]?$/;
const STATES = ["Open", "Closed", "Wait List"];
function check(ok, message = "Invalid availability request.", code = "invalid-argument") {
  if (!ok) throw new HttpsError(code, message);
}
function allow(ok) {
  check(ok, "This account does not have access.", "permission-denied");
}
function current(ok) {
  check(ok, "The assignment, term or timetable changed. Reload availability.", "failed-precondition");
}
function codesOf(codes) {
  check(
    Array.isArray(codes) &&
      codes.length &&
      codes.length <= MAX &&
      codes.every((c) => typeof c === "string" && CODE.test(c)) &&
      new Set(codes).size === codes.length,
  );
  return codes;
}
function catalogue(bundle, version) {
  current(bundle && bundle.version === version);
  const courses = {},
    seen = new Set();
  let unmatched = 0;
  for (const course of JSON.parse(bundle.coursesJson)) {
    const code = course.__code;
    const ids = course.sections.map((s) => s.sectionId);
    if (!CODE.test(code) || seen.has(code)) {
      unmatched += ids.length + (courses[code]?.length || 0);
      if (seen.has(code)) delete courses[code];
      continue;
    }
    seen.add(code);
    const valid = ids.filter((id) => SECTION.test(id) && ids.indexOf(id) === ids.lastIndexOf(id));
    unmatched += ids.length - valid.length;
    if (valid.length) courses[code] = valid;
  }
  return { courses, unmatched };
}

// Reconstruct the public fields explicitly. Never copy a caller's object.
function observations(batch, assigned, courses, start, now) {
  check(Array.isArray(batch) && batch.length && batch.length <= MAX);
  const rows = {};
  for (const snap of batch) {
    check(snap && assigned.includes(snap.code) && !rows[snap.code]);
    const { code, at, sections } = snap;
    current(courses[code]);
    check(
      Number.isSafeInteger(at) && at >= start && at <= now && now - at < WINDOW,
      "Observation expired or device clock incorrect.",
    );
    check(Array.isArray(sections) && sections.length && sections.length <= courses[code].length);
    rows[code] = {};
    for (const s of sections) {
      check(typeof s?.id === "string" && s.id.startsWith(code + " "));
      const id = s.id.slice(code.length + 1);
      check(courses[code].includes(id) && !rows[code][id] && STATES.includes(s.status));
      const row = { at, status: s.status };
      if (s.seats != null || s.capacity != null) {
        check(
          Number.isSafeInteger(s.seats) &&
            Number.isSafeInteger(s.capacity) &&
            s.seats >= 0 &&
            s.seats <= s.capacity &&
            s.capacity <= 100000,
        );
        row.seats = s.seats;
        row.capacity = s.capacity;
      }
      rows[code][id] = row;
    }
  }
  return rows;
}

function availability(db, auth, clock = Date.now) {
  return async function handle(request) {
    const { uid, token } = request.auth || {};
    allow(
      uid &&
        token?.email_verified === true &&
        token.firebase?.sign_in_provider === "google.com" &&
        typeof token.email === "string" &&
        !token.email.includes("/"),
    );
    const email = token.email.toLowerCase();
    const data = request.data || {};
    const { action, campus } = data;
    check(CAMPUSES.includes(campus));
    const config = db.doc("reference/app_config");
    const root = db.doc("registration_availability/" + campus);
    const grants = db.collection("availability_updaters");
    const adminRef = db.doc("admin_emails/" + email);
    let target;
    if (action === "grant") {
      allow((await adminRef.get()).exists);
      check(typeof data.email === "string" && data.email.length <= 254);
      target = await auth.getUserByEmail(data.email.trim().toLowerCase()).catch(() => null);
      check(
        target?.emailVerified &&
          !target.disabled &&
          target.providerData.some((p) => p.providerId === "google.com"),
        "Choose a verified Google account that has signed in to Tabulr.",
      );
    }

    return db.runTransaction(async (tx) => {
      const now = clock();
      const get = async (ref) => (await tx.get(ref)).data();
      const isAdmin = (await tx.get(adminRef)).exists;
      const cfg = (await get(config)) || {};
      const term = cfg.current_term;
      const enabled = cfg["availability_" + campus + "_enabled"] === true;
      const paused = cfg["publishing_" + campus + "_paused"] === true;
      const epoch = cfg["availability_" + campus + "_epoch"] || 0;
      const grant = isAdmin || action === "read" ? null : await get(grants.doc(uid));
      const active = (g) => g && g.campus === campus && g.term === term && g.until > now;
      if (action === "read") {
        allow(
          isAdmin ||
            (email.endsWith("@" + campus + ".bits-pilani.ac.in") &&
              enabled &&
              !cfg.registration_off &&
              !cfg.maintenance),
        );
      } else {
        allow(
          isAdmin ||
            (["dashboard", "start", "publish", "heartbeat"].includes(action) &&
              active(grant) &&
              grant.email === email),
        );
      }
      const audit = (extra) =>
        tx.set(db.collection("availability_audit").doc(), {
          uid,
          campus,
          term: term || "",
          at: now,
          action,
          ...extra,
        });
      if (action === "revoke") {
        check(typeof data.uid === "string" && /^[^/]{1,128}$/.test(data.uid));
        const ref = grants.doc(data.uid);
        current((await get(ref))?.campus === campus);
        tx.delete(ref);
        audit({ target: data.uid });
        return { ok: true };
      }
      if (action === "settings" || action === "clear") {
        const patch = { erp_enabled: false };
        if (action === "clear") {
          patch["availability_" + campus + "_epoch"] = epoch + 1;
          // The generation invalidates all readers, cached results and
          // course documents in one write, regardless of campus size.
          // New observations replace the invalidated rows for each course.
        } else {
          check(["enabled", "paused"].includes(data.field) && typeof data.value === "boolean");
          patch[
            data.field === "enabled"
              ? "availability_" + campus + "_enabled"
              : "publishing_" + campus + "_paused"
          ] = data.value;
        }
        tx.set(config, patch, { merge: true });
        audit({ patch });
        return { ok: true };
      }
      const termReady = typeof term === "string" && /^20\d\d-20\d\d_sem[12]$/.test(term);
      const meta = await get(db.doc("campuses/" + campus + "/metadata/current"));
      const version = meta?.version;
      if (action !== "dashboard" || !isAdmin) current(termReady && !!version);
      const scope = JSON.stringify([campus, term, version, epoch]);
      const courseRef = (code) => root.collection("courses").doc(code);
      const coursesFor = async (codes) => (codes.length ? tx.getAll(...codes.map(courseRef)) : []);
      if (action === "read") {
        current(data.term === term);
        // Fail closed on a batch-specific timetable until its section
        // identities have been reconciled with the common catalogue.
        const variant = meta.curricula?.[String(data.batch)];
        current(!variant?.updatedAt || (variant.term && variant.term !== term));
        const codes = codesOf(data.codes);
        const ref = db.doc("availability_windows/" + uid);
        const cached = await get(ref);
        const same = cached?.scope === scope && cached.until > now;
        const frozen = same ? JSON.parse(cached.snapshot) : {};
        const requested = codes.filter((c) => !Object.hasOwn(frozen, c));
        // Keep the previously fetched sections visible even if a new
        // backup pushes the plan over this window's course budget.
        const added = requested.slice(0, MAX - Object.keys(frozen).length);
        const limited = requested.length > added.length;
        const until = same ? cached.until : now + WINDOW;
        if (added.length) {
          const owner = deriveUserDocId(email);
          // Saved plans can have local, unsynced edits. All requests,
          // including arbitrary edits and backups, share one bounded budget.
          if (owner && data.plan) {
            check(typeof data.plan === "string" && /^[^/]{1,180}$/.test(data.plan));
            const saved = await get(db.doc("users/" + owner + "/timetables/" + data.plan));
            const tt = saved?.timetableData || saved;
            if (tt) current((!tt.campus || tt.campus === campus) && (!tt.term || tt.term === term));
          }
          for (const doc of await coursesFor(added)) {
            const value = doc.data();
            frozen[doc.id] = value?.scope === scope ? value.rows : {};
          }
          tx.set(ref, { scope, until, expiresAt: new Date(until), snapshot: JSON.stringify(frozen) });
        }
        const rows = {};
        for (const code of codes) {
          for (const [id, row] of Object.entries(frozen[code] || {})) {
            rows[code + " " + id] = now - row.at >= WINDOW ? { at: row.at } : row;
          }
        }
        return { now, until, rows, version, limited };
      }

      const bundle = await get(db.doc("campuses/" + campus + "/catalog/timetable"));
      // Keep emergency controls and revocation usable between uploads.
      const ready = termReady && !!version && bundle?.version === version && !!bundle?.coursesJson;
      if (!ready) current(action === "dashboard" && isAdmin);
      const { courses, unmatched } = ready ? catalogue(bundle, version) : { courses: {}, unmatched: 0 };
      const session = root.collection("sessions").doc(uid);
      if (action === "dashboard") {
        const base = { isAdmin, term: term || "", version: version || "", ready, enabled, paused, now };
        if (!isAdmin) {
          return {
            ...base,
            until: grant.until,
            lastPublished: grant.lastPublished ?? null,
            courses: Object.fromEntries(grant.codes.filter((c) => courses[c]).map((c) => [c, courses[c]])),
          };
        }
        const roster = (await tx.get(grants.where("campus", "==", campus))).docs.map((d) => ({
          uid: d.id,
          ...d.data(),
        }));
        const docs = await tx.get(root.collection("courses"));
        const preview = {};
        for (const d of docs.docs) {
          const value = d.data();
          if (ready && value.scope === scope && courses[d.id]) preview[d.id] = value.rows;
        }
        return { ...base, courses, unmatched, roster, preview };
      }
      current(data.term === term && data.version === version);
      if (action === "grant" || action === "start") {
        const codes = codesOf(data.codes);
        check(
          codes.every((c) => Object.hasOwn(courses, c)),
          "Select current courses.",
        );
        if (action === "grant") {
          check([1, 4, 12, 24].includes(data.hours));
          const others = await tx.get(grants.where("campus", "==", campus));
          check(
            !others.docs.some(
              (d) => d.id !== target.uid && active(d.data()) && d.data().codes.some((c) => codes.includes(c)),
            ),
            "A course is already assigned to another updater.",
          );
          const until = now + data.hours * 3600000;
          tx.set(grants.doc(target.uid), {
            campus,
            term,
            codes,
            email: target.email.toLowerCase(),
            until,
            revision: randomUUID(),
            by: uid,
          });
          audit({ target: target.uid, codes, until });
          return { ok: true };
        }
        allow(!paused && !cfg.maintenance && (isAdmin || codes.every((c) => grant.codes.includes(c))));
        const id = randomUUID();
        const until = Math.min(now + 3600000, grant?.until || Infinity);
        tx.set(session, { id, scope, from: now, until, codes, revision: grant?.revision || null, seq: 0 });
        audit({ codes, until });
        return { id, now, until };
      }
      check(action === "publish" || action === "heartbeat");
      allow(!paused && !cfg.maintenance);
      const lease = await get(session);
      current(
        lease &&
          lease.id === data.session &&
          lease.scope === scope &&
          lease.until > now &&
          lease.revision === (grant?.revision || null),
      );
      if (action === "heartbeat") {
        if (grant) tx.update(grants.doc(uid), { lastSeen: now });
        return { ok: true };
      }
      check(Number.isSafeInteger(data.seq) && data.seq > 0);
      if (data.seq === lease.seq) return { ok: true, duplicate: true };
      current(data.seq === lease.seq + 1);
      const incoming = observations(data.snapshots, lease.codes, courses, lease.from, now);
      const codes = Object.keys(incoming);
      let changed = 0;
      for (const doc of await coursesFor(codes)) {
        const previous = doc.data();
        const rows = previous?.scope === scope ? previous.rows : {};
        let dirty = false;
        for (const [id, row] of Object.entries(incoming[doc.id])) {
          const old = rows[id];
          if (old && old.at > row.at) continue;
          if (
            old &&
            old.at === row.at &&
            (old.status !== row.status || old.seats != null || row.seats == null)
          )
            continue;
          rows[id] = row;
          changed++;
          dirty = true;
        }
        if (dirty) tx.set(doc.ref, { scope, rows, receivedAt: now, uid });
      }
      tx.update(session, { seq: data.seq });
      if (changed) {
        if (grant) tx.update(grants.doc(uid), { lastPublished: now, lastSeen: now });
        audit({ codes, changed, seq: data.seq, session: lease.id });
      }
      return { ok: true, changed };
    });
  };
}
module.exports = { availability, observations, catalogue, WINDOW };

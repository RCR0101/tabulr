/**
 * Security-rules tests, run against the real Firestore emulator.
 *
 * Each block names the hole it is pinning shut, so a future edit that reopens
 * one fails here with an explanation rather than a bare assertion.
 *
 *   npm --prefix test/rules test
 */
import {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} from '@firebase/rules-unit-testing';
import {
  doc, getDoc, setDoc, updateDoc, deleteDoc, collection, collectionGroup, getDocs, query, where, limit, serverTimestamp,
} from 'firebase/firestore';
import { ref, uploadString, getBytes } from 'firebase/storage';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
const env = await initializeTestEnvironment({
  projectId: 'tabulr-rules-test',
  firestore: {
    rules: readFileSync(join(here, '..', '..', 'firestore.rules'), 'utf8'),
  },
  ...(process.env.FIREBASE_STORAGE_EMULATOR_HOST && { storage: {
    rules: readFileSync(join(here, '..', '..', 'storage.rules'), 'utf8'),
  } }),
});

/** A signed-in Google user. Mirrors the claims Firebase issues for Google sign-in. */
function user(email, extra = {}) {
  return env.authenticatedContext(email.split('@')[0], {
    email,
    email_verified: true,
    firebase: { sign_in_provider: 'google.com' },
    ...extra,
  }).firestore();
}

const HYD = 'f20220123@hyderabad.bits-pilani.ac.in';   // -> f20220123H
const DXB = 'f20220456@dubai.bits-pilani.ac.in';       // -> f20220456D
const OTHER = 'f20229999@hyderabad.bits-pilani.ac.in'; // -> f20229999H

let failures = 0;
async function test(name, fn) {
  try {
    await fn();
    console.log(`  ok   ${name}`);
  } catch (e) {
    failures++;
    console.log(`  FAIL ${name}\n       ${(e.message || e).split('\n')[0]}`);
  }
}
function group(name) {
  console.log(`\n${name}\n`);
}

/** Seed data bypassing rules. */
async function seed(fn) {
  await env.withSecurityRulesDisabled(async (ctx) => fn(ctx.firestore()));
}

await env.clearFirestore();

// ───────────────────────────────────────────────────────────────────────────
group('userDocId(): non-BITS domains must not derive a real doc id');

await seed(async (db) => {
  await setDoc(doc(db, 'bug_reports/report-dxb'), {
    authorUid: 'f20220456D',
    authorEmail: DXB,
    status: 'pending',
    category: 'bug',
    subCategory: 'ui',
    description: 'private report body',
  });
  await setDoc(doc(db, 'bug_reports/report-dxb/messages/m1'), {
    authorUid: 'f20220456D',
    isAdmin: false,
    body: 'private thread message',
  });
});

await test('the Dubai author can read their own report', async () => {
  await assertSucceeds(getDoc(doc(user(DXB), 'bug_reports/report-dxb')));
});

await test('gmail account with a matching local part CANNOT read that report', async () => {
  // The attack: f20220456@gmail.com used to derive "f20220456D" because
  // userDocId() fell through to 'D' for every unrecognised domain.
  const attacker = user('f20220456@gmail.com');
  await assertFails(getDoc(doc(attacker, 'bug_reports/report-dxb')));
});

await test('gmail lookalike CANNOT read the private admin thread', async () => {
  const attacker = user('f20220456@gmail.com');
  await assertFails(getDoc(doc(attacker, 'bug_reports/report-dxb/messages/m1')));
});

await test('gmail lookalike CANNOT post into the thread', async () => {
  const attacker = user('f20220456@gmail.com');
  await assertFails(
    setDoc(doc(attacker, 'bug_reports/report-dxb/messages/m2'), {
      authorUid: 'f20220456D',
      isAdmin: false,
      body: 'injected',
      // serverTimestamp(), not new Date(): the rule requires
      // `createdAt == request.time`, so a client clock value fails on the
      // timestamp check before ever reaching isReporter() — which would make
      // this pass against vulnerable rules and prove nothing.
      createdAt: serverTimestamp(),
    }),
  );
});

await test('the real Dubai author CAN post into their own thread', async () => {
  // Control for the test above: same payload, right identity, must succeed.
  await assertSucceeds(
    setDoc(doc(user(DXB), 'bug_reports/report-dxb/messages/m3'), {
      authorUid: 'f20220456D',
      isAdmin: false,
      body: 'legitimate reply',
      createdAt: serverTimestamp(),
    }),
  );
});

await test('gmail lookalike CANNOT touch the report', async () => {
  const attacker = user('f20220456@gmail.com');
  await assertFails(
    updateDoc(doc(attacker, 'bug_reports/report-dxb'), { lastUserReplyAt: new Date() }),
  );
});

await test('a different BITS student cannot read the report either', async () => {
  await assertFails(getDoc(doc(user(HYD), 'bug_reports/report-dxb')));
});

// ───────────────────────────────────────────────────────────────────────────
group('student plans');
await test('only the owner can read and write planning records', async () => {
  const path = 'users/f20220123H/student_plans/example';
  const data = { revision: 1, rows: ['+CS F111 L1'] };
  await assertSucceeds(setDoc(doc(user(HYD), path), data));
  await assertSucceeds(getDoc(doc(user(HYD), path)));
  await assertFails(getDoc(doc(user(OTHER), path)));
  await assertFails(setDoc(doc(user(OTHER), path), data));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), path)));
});

group('availability');
await test('limited, expiring, non-enumerable busy hours with owner-only revocation', async () => {
  const path = 'availability/a-2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff';
  const mine = doc(user(HYD), path);
  const friend = doc(user(OTHER), path);
  const row = { ownerId: HYD.split('@')[0], days: [0,1,2,3,4,4095],
    expiresAt: new Date(Date.now()+86400000) };
  for (const bad of [{ownerId: 'invalid'}, {days: [1]}, {room: 'private'},
    {days: [0,1,2,3,4,4096]}, {expiresAt: new Date(0)},
    {expiresAt: new Date(Date.now()+31*86400000)}]) {
    await assertFails(setDoc(mine, {...row, ...bad}));
  }
  await assertSucceeds(setDoc(mine,row));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),path)));
  await assertSucceeds(getDoc(friend));
  await assertFails(getDocs(collection(user(HYD),'availability')));
  await assertFails(deleteDoc(friend));
  await assertFails(updateDoc(mine, {days: row.days}));
  await seed(db => updateDoc(doc(db,path), {expiresAt:new Date(0)}));
  await assertFails(getDoc(friend));
  await assertSucceeds(deleteDoc(mine));
});

group('shared_timetables: capability URLs must not be enumerable');

await seed(async (db) => {
  await setDoc(doc(db, 'shared_timetables/2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff'), {
    name: 'My Sem', ownerName: 'Someone', ownerId: 'f20229999H',
    campus: 'hyderabad', sections: [],
  });
});

await test('a BITS user can fetch a share by its id (the real flow)', async () => {
  await assertSucceeds(
    getDoc(doc(user(HYD), 'shared_timetables/2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff')),
  );
});

await test('a BITS user CANNOT list the collection and harvest every share', async () => {
  await assertFails(getDocs(collection(user(HYD), 'shared_timetables')));
});

await test('owner can create their own share', async () => {
  await assertSucceeds(
    setDoc(doc(user(HYD), 'shared_timetables/new-share-1'), { ownerId: 'f20220123H', name: 'x' }),
  );
});

await test('only the owner can query their links and a revoked URL stays dead', async () => {
  const mine = user(HYD);
  const other = user(OTHER);
  const id = 'shared_timetables/revoke-test';
  const data = { ownerId: 'f20220123', name: 'Test' };
  await assertSucceeds(setDoc(doc(mine, id), data));
  for (const owner of ['f20220123', 'f20220123H']) {
    await assertSucceeds(getDocs(query(collection(mine, 'shared_timetables'), where('ownerId', '==', owner))));
    await assertFails(getDocs(query(collection(other, 'shared_timetables'), where('ownerId', '==', owner))));
  }
  for (const [db, allowed] of [[mine, assertSucceeds], [other, assertFails]]) {
    await allowed(getDocs(query(collection(db, 'availability'), where('ownerId', '==', data.ownerId))));
  }
  await assertFails(getDocs(collection(mine, 'availability')));
  await assertFails(setDoc(doc(other, id), { revoked: true }));
  await assertSucceeds(setDoc(doc(mine, id), { revoked: true }));
  await assertFails(setDoc(doc(mine, id), data));
  await assertFails(deleteDoc(doc(mine, id)));
});

await test('cannot create a share owned by someone else', async () => {
  await assertFails(
    setDoc(doc(user(HYD), 'shared_timetables/new-share-2'), { ownerId: 'f20229999H', name: 'x' }),
  );
});

await test("cannot delete someone else's share", async () => {
  await assertFails(
    deleteDoc(doc(user(HYD), 'shared_timetables/2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff')),
  );
});

// ───────────────────────────────────────────────────────────────────────────
group('reputation: each student reads only their own');

await seed(async (db) => {
  await setDoc(doc(db, 'reputation/f20229999H'), { score: 42, events: [] });
});

await test('own score and event log only', async () => {
  await assertSucceeds(getDoc(doc(user(OTHER), 'reputation/f20229999H')));
  await assertFails(getDoc(doc(user(HYD), 'reputation/f20229999H')));
});

await test('CANNOT list every user reputation', async () => {
  await assertFails(getDocs(collection(user(HYD), 'reputation')));
});

group('votes, flags and verifications: own only');

await seed(async (db) => {
  for (const kind of ['votes', 'flags', 'verifications']) {
    for (const uid of ['f20220123H', 'f20229999H']) {
      await setDoc(doc(db, `announcements/a1/${kind}/${uid}`), { uid, reason: 'x' });
    }
  }
});

for (const kind of ['votes', 'flags', 'verifications']) {
  await test(`${kind}: a student finds their own, and nobody else's`, async () => {
    const mine = await getDocs(query(collectionGroup(user(HYD), kind), where('uid', '==', 'f20220123H')));
    if (mine.size !== 1) throw new Error(`found ${mine.size}`);
    await assertFails(getDocs(query(collectionGroup(user(HYD), kind), where('uid', '==', 'f20229999H'))));
    await assertFails(getDocs(collectionGroup(user(HYD), kind)));
    await assertFails(getDocs(collection(user(HYD), `announcements/a1/${kind}`)));
    await assertFails(getDoc(doc(user(HYD), `announcements/a1/${kind}/f20229999H`)));
  });
}

group('announcements: deletion is callable-only');

await test('the campus feed requires a bounded query', async () => {
  const posts = collection(user(HYD), 'announcements');
  const campus = where('campus', '==', 'hyderabad');
  await assertSucceeds(getDocs(query(posts, campus, limit(200))));
  await assertFails(getDocs(query(posts, campus)));
  await assertFails(getDocs(query(posts, campus, limit(201))));
  await assertFails(getDocs(query(posts, where('campus', '==', 'goa'), limit(1))));
});

await seed(async (db) => {
  await setDoc(doc(db, 'announcements/delete-me'), {
    authorUid: 'f20220123H',
    title: 'Test',
  });
});

await test('even the author cannot bypass callable cleanup with deleteDoc', async () => {
  await assertFails(deleteDoc(doc(user(HYD), 'announcements/delete-me')));
});

// ───────────────────────────────────────────────────────────────────────────
group('acad_drives_reports: students flag files, only admins read');

const report = (over = {}) => ({
  fileId: 'f1', fileName: 'Compre.pdf', courseCode: 'CS F211', reason: 'wrong_course',
  note: 'This is a MATH F211 paper', reportedBy: HYD, status: 'open', ...over,
});

await test('a student can report a file', async () => {
  await assertSucceeds(setDoc(doc(user(HYD), 'acad_drives_reports/r1'), report()));
});

await test('cannot report under a forged email', async () => {
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_reports/r2'), report({ reportedBy: OTHER })));
});

await test('cannot invent a reason, mark it fixed, or add fields', async () => {
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_reports/r3'), report({ reason: 'spam' })));
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_reports/r4'), report({ status: 'fixed' })));
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_reports/r5'), report({ uid: 'x' })));
});

await test('a guest CANNOT report', async () => {
  await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), 'acad_drives_reports/r6'), report()));
});

await test('a student CANNOT read reports, even their own', async () => {
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_reports/r1')));
});

// ───────────────────────────────────────────────────────────────────────────
group('acad_drives_submissions: contributor emails are not public');

await seed(async (db) => {
  await setDoc(doc(db, 'acad_drives_submissions/s1'), {
    driveLink: 'https://drive.google.com/x', title: 't',
    contributorName: 'n', submittedBy: HYD, status: 'pending',
  });
});

await test('an anonymous visitor CANNOT list submissions', async () => {
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(),
    'acad_drives_submissions')));
});

await test('a signed-in student CANNOT read submissions', async () => {
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_submissions/s1')));
});

await test('a student can still submit one', async () => {
  await assertSucceeds(
    setDoc(doc(user(HYD), 'acad_drives_submissions/s2'), {
      driveLink: 'https://drive.google.com/y', title: 'notes',
      contributorName: 'me', submittedBy: HYD, status: 'pending',
    }),
  );
});

await test('cannot submit under a forged email', async () => {
  await assertFails(
    setDoc(doc(user(HYD), 'acad_drives_submissions/s3'), {
      driveLink: 'https://drive.google.com/z', title: 'notes',
      contributorName: 'me', submittedBy: OTHER, status: 'pending',
    }),
  );
});

await test('a submission may carry a course and type hint', async () => {
  await assertSucceeds(
    setDoc(doc(user(HYD), 'acad_drives_submissions/s4'), {
      driveLink: 'https://drive.google.com/w', title: 'pyqs',
      contributorName: 'me', submittedBy: HYD, status: 'pending',
      courseCode: 'CS F211', resourceType: 'pyq',
    }),
  );
});

await test('a student CANNOT approve their own submission', async () => {
  await assertFails(updateDoc(doc(user(HYD), 'acad_drives_submissions/s1'), { status: 'approved' }));
});

const ADMIN = 'admin@hyderabad.bits-pilani.ac.in';
await seed(async (db) => {
  await setDoc(doc(db, `admin_emails/${ADMIN}`), {});
  await setDoc(doc(db, 'acad_drives_sources/Some Drive'), { name: 'Some Drive', driveLink: 'https://drive.google.com/s' });
});

await test('an admin can approve a submission', async () => {
  await assertSucceeds(updateDoc(doc(user(ADMIN), 'acad_drives_submissions/s1'),
    { status: 'approved', reviewedBy: ADMIN, reviewedAt: serverTimestamp() }));
});

await test('an admin CANNOT rewrite the submitted link while reviewing', async () => {
  await assertFails(updateDoc(doc(user(ADMIN), 'acad_drives_submissions/s1'),
    { status: 'rejected', driveLink: 'https://evil.example' }));
});

await test('drive sources are invisible to students', async () => {
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_sources/Some Drive')));
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_sources/x'), { name: 'x' }));
});

await test('an admin can add a drive source', async () => {
  await assertSucceeds(setDoc(doc(user(ADMIN), 'acad_drives_sources/New'), { name: 'New', driveLink: 'https://drive.google.com/n' }));
});

await seed(async (db) => {
  await setDoc(doc(db, 'upstream_notices/lms_hyd_707'), { title: 'Timetable changes - 6', status: 'new' });
});

await test('upstream notices are admin-only', async () => {
  await assertFails(getDoc(doc(user(HYD), 'upstream_notices/lms_hyd_707')));
  await assertSucceeds(getDoc(doc(user(ADMIN), 'upstream_notices/lms_hyd_707')));
});

await test('an admin can only move a notice\'s status', async () => {
  await assertSucceeds(updateDoc(doc(user(ADMIN), 'upstream_notices/lms_hyd_707'),
    { status: 'done', handledBy: ADMIN, handledAt: serverTimestamp() }));
  await assertFails(updateDoc(doc(user(ADMIN), 'upstream_notices/lms_hyd_707'), { title: 'x' }));
  await assertFails(setDoc(doc(user(ADMIN), 'upstream_notices/forged'), { status: 'new' }));
});

await test('a student can report a chamber, under their own email only', async () => {
  const base = { campus: 'hyderabad', professorId: 'p1', professorName: 'A B',
    chamber: 'D-207', status: 'pending' };
  await assertSucceeds(setDoc(doc(user(HYD), 'chamber_suggestions/c1'), { ...base, submittedBy: HYD }));
  await assertFails(setDoc(doc(user(HYD), 'chamber_suggestions/c2'), { ...base, submittedBy: OTHER }));
  await assertFails(setDoc(doc(user(HYD), 'chamber_suggestions/c3'),
    { ...base, submittedBy: HYD, chamber: 'x'.repeat(41) }));
  await assertFails(getDoc(doc(user(HYD), 'chamber_suggestions/c1')));
});

await test('only an admin settles a chamber report', async () => {
  await assertFails(updateDoc(doc(user(HYD), 'chamber_suggestions/c1'), { status: 'accepted' }));
  await assertSucceeds(updateDoc(doc(user(ADMIN), 'chamber_suggestions/c1'),
    { status: 'accepted', reviewedBy: ADMIN, reviewedAt: serverTimestamp() }));
});

await seed(async (db) => {
  await setDoc(doc(db, 'admin_metadata/professors_hyderabad'), { lastUpdated: 'x', totalProfessors: 3 });
});

await test('an admin can bump the professors cache marker, and nothing else there', async () => {
  await assertSucceeds(updateDoc(doc(user(ADMIN), 'admin_metadata/professors_hyderabad'), { lastUpdated: 'y' }));
  await assertFails(updateDoc(doc(user(ADMIN), 'admin_metadata/professors_hyderabad'), { totalProfessors: 0 }));
  await assertFails(updateDoc(doc(user(HYD), 'admin_metadata/professors_hyderabad'), { lastUpdated: 'z' }));
});

await test('an admin can create a missing professors marker, holding only the stamp', async () => {
  await assertSucceeds(setDoc(doc(user(ADMIN), 'admin_metadata/professors_goa'), { lastUpdated: 'y' }));
  await assertFails(setDoc(doc(user(ADMIN), 'admin_metadata/professors_pilani'), { lastUpdated: 'y', x: 1 }));
  // Seating and calendar edits bump their own markers the same way; nothing else does.
  await assertSucceeds(setDoc(doc(user(ADMIN), 'admin_metadata/exam_seating_goa'), { lastUpdated: 'y' }));
  await assertFails(setDoc(doc(user(ADMIN), 'admin_metadata/courses_goa'), { lastUpdated: 'y' }));
});

await test('only an admin can hide a bug report', async () => {
  await assertFails(updateDoc(doc(user(DXB), 'bug_reports/report-dxb'), { hidden: true }));
  await assertSucceeds(updateDoc(doc(user(ADMIN), 'bug_reports/report-dxb'), { hidden: true }));
  await assertFails(updateDoc(doc(user(ADMIN), 'bug_reports/report-dxb'), { hidden: 'yes' }));
});

const FEED = 'abcdefghijklmnopqrst';
await test('a student can make a calendar link for themselves only', async () => {
  await assertSucceeds(setDoc(doc(user(HYD), `calendar_feeds/${FEED}`),
    { owner: 'f20220123H', timetableId: 'tt1', options: {}, createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(user(HYD), 'calendar_feeds/zyxwvutsrqponmlkjihg'),
    { owner: 'f20229999H', timetableId: 'tt1' }));
  await assertFails(setDoc(doc(user(HYD), 'calendar_feeds/nestednestednested12'),
    { owner: 'f20220123H', timetableId: 'tt1/nested/doc' }));
  await assertFails(setDoc(doc(user(HYD), 'calendar_feeds/short'),
    { owner: 'f20220123H', timetableId: 'tt1' }));
});

await test("nobody else can read or revoke someone's calendar link", async () => {
  await assertSucceeds(getDoc(doc(user(HYD), `calendar_feeds/${FEED}`)));
  await assertFails(getDoc(doc(user(OTHER), `calendar_feeds/${FEED}`)));
  await assertFails(getDocs(collection(user(OTHER), 'calendar_feeds')));
  await assertFails(deleteDoc(doc(user(OTHER), `calendar_feeds/${FEED}`)));
  await assertFails(updateDoc(doc(user(HYD), `calendar_feeds/${FEED}`), { owner: 'f20229999H' }));
  await assertSucceeds(deleteDoc(doc(user(HYD), `calendar_feeds/${FEED}`)));
});

group('nothing extra rides along, and rosters stay private');

const post = (more = {}) => ({
  title: 'Quiz 1', description: '', courseCode: 'CS F211', sectionId: 'L1', campus: 'hyderabad',
  eventDate: new Date(), startTime: null, endTime: null, authorUid: 'f20220123H', authorName: 'A',
  upvotes: 0, downvotes: 0, createdAt: serverTimestamp(), source: { type: 'other', url: null, referenceId: null },
  confidence: 'sure', disputeState: 'undisputed', totalFlagWeight: 0, topFlagReason: null,
  topFlagCounterSource: null, correctionText: null, correctionSource: null, verificationState: 'unverified',
  confirmWeight: 0, denyWeight: 0, confirmCount: 0, denyCount: 0, ...more,
});

await test('an announcement is accepted as the app writes it, and with nothing more', async () => {
  const put = (id, more) => setDoc(doc(user(HYD), `announcements/${id}`), post(more));
  await assertSucceeds(put('ok'));
  await assertFails(put('big', { blob: 'x'.repeat(1000) }));
  await assertFails(put('forged', { correctionText: 'Moved to F102' }));
  await assertFails(put('src', { source: { type: 'other', url: null, referenceId: null, blob: 'x' } }));
});

await test('shares and bug reports refuse unknown fields', async () => {
  await assertSucceeds(setDoc(doc(user(HYD), 'shared_timetables/full'), {
    name: 'x', ownerName: 'A', ownerId: 'f20220123H', campus: 'hyderabad', sections: [], creditBasis: 'units',
    term: '2026-2027_sem1', createdAt: serverTimestamp() }));
  await assertFails(setDoc(doc(user(HYD), 'shared_timetables/extra'), { ownerId: 'f20220123H', name: 'x', blob: 'x' }));
  const report = { authorUid: 'f20220123H', authorEmail: HYD, category: 'a', subCategory: 'b', description: 'c',
    status: 'pending', createdAt: serverTimestamp(), updatedAt: serverTimestamp() };
  await assertSucceeds(setDoc(doc(user(HYD), 'bug_reports/ok'), report));
  await assertFails(setDoc(doc(user(HYD), 'bug_reports/extra'), { ...report, blob: 'x' }));
});

await seed(async (db) => {
  await setDoc(doc(db, 'admin_metadata/professors_data_hyderabad'), { profs: [] });
  await setDoc(doc(db, 'admin_metadata/professors_pending_hyderabad'), { profs: [] });
  await setDoc(doc(db, 'campuses/hyderabad/catalog/timetable'), { version: 'v1' });
});

await test('guests read the markers and the timetable bundle, not the rosters', async () => {
  const guest = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(guest, 'admin_metadata/professors_hyderabad')));
  await assertSucceeds(getDoc(doc(guest, 'campuses/hyderabad/catalog/timetable')));
  await assertFails(getDoc(doc(guest, 'admin_metadata/professors_data_hyderabad')));
  await assertFails(getDoc(doc(user(HYD), 'admin_metadata/professors_pending_hyderabad')));
});

// ───────────────────────────────────────────────────────────────────────────
group('isBitsEmail: unverified / non-Google identities are rejected');

await test('an unverified email is rejected', async () => {
  const unverified = env.authenticatedContext('f20220123', {
    email: HYD,
    email_verified: false,
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(
    setDoc(doc(unverified, 'shared_timetables/forged'), { ownerId: 'f20220123H', name: 'x' }),
  );
});

await test('a password-provider identity is rejected even if verified', async () => {
  const pw = env.authenticatedContext('f20220123', {
    email: HYD,
    email_verified: true,
    firebase: { sign_in_provider: 'password' },
  }).firestore();
  await assertFails(
    setDoc(doc(pw, 'shared_timetables/forged2'), { ownerId: 'f20220123H', name: 'x' }),
  );
});

// ───────────────────────────────────────────────────────────────────────────
group('users/{id}: owner isolation still holds');

await seed(async (db) => {
  await setDoc(doc(db, 'users/f20229999H/cgpa_semesters/1-1'), { encryptedData: 'x' });
});

await test('owner reads their own CGPA', async () => {
  await assertSucceeds(getDoc(doc(user(OTHER), 'users/f20229999H/cgpa_semesters/1-1')));
});

await test("another student cannot read it", async () => {
  await assertFails(getDoc(doc(user(HYD), 'users/f20229999H/cgpa_semesters/1-1')));
});

await test('a gmail lookalike cannot reach a Dubai student\'s data', async () => {
  await seed(async (db) => {
    await setDoc(doc(db, 'users/f20220456D/cgpa_semesters/1-1'), { encryptedData: 'y' });
  });
  await assertFails(
    getDoc(doc(user('f20220456@gmail.com'), 'users/f20220456D/cgpa_semesters/1-1')),
  );
});

// ───────────────────────────────────────────────────────────────────────────
await test("nobody can plant a vote, flag or verification under a student's id", async () => {
  for (const kind of ['votes', 'flags', 'verifications']) {
    const fake = { uid: 'f20220123H', vote: 1 };
    for (const at of [`${kind}/v`, `x/a1/${kind}/v`, `x/a1/y/b/${kind}/v`]) {
      await assertFails(setDoc(doc(user('mallory@gmail.com'), `users/ext_mallory/${at}`), fake));
      await assertFails(setDoc(doc(user(OTHER), `users/f20229999H/${at}`), fake));
    }
  }
  // A document may still be called that.
  await assertSucceeds(setDoc(doc(user(OTHER), 'users/f20229999H/timetables/votes'), { x: 1 }));
  await assertSucceeds(setDoc(doc(user(OTHER), 'users/f20229999H'), { x: 1 }));
});

group('users/ext_<uid>: a personal Google account owns only its own data');

// user() makes the uid the email's local part, so this account is ext_jane.
const GMAIL = 'jane@gmail.com';

await test('a gmail account saves and reads its own timetable', async () => {
  const ref = doc(user(GMAIL), 'users/ext_jane/timetables/t1');
  await assertSucceeds(setDoc(ref, { timetableData: { name: 'Mine' } }));
  await assertSucceeds(getDoc(ref));
});

await test("it cannot reach another account's ext_ doc", async () => {
  await assertFails(getDoc(doc(user(GMAIL), 'users/ext_bob/timetables/t1')));
});

await test("another gmail account cannot read it", async () => {
  await assertFails(getDoc(doc(user('bob@gmail.com'), 'users/ext_jane/timetables/t1')));
});

await test('a BITS account cannot claim an ext_ doc either', async () => {
  // HYD's uid is f20220123; its data lives at f20220123H only.
  await assertFails(setDoc(doc(user(HYD), 'users/ext_f20220123/timetables/t1'), { x: 1 }));
});

await test('a non-Google sign-in gets no ext_ doc', async () => {
  await assertFails(setDoc(
    doc(user(GMAIL, { firebase: { sign_in_provider: 'password' } }), 'users/ext_jane/timetables/t2'),
    { x: 1 },
  ));
});

await test('a gmail account shares its own timetables and opens links', async () => {
  const mine = doc(user(GMAIL), 'shared_timetables/abc');
  await assertSucceeds(setDoc(mine, { ownerId: 'ext_jane', name: 'x' }));
  await assertSucceeds(updateDoc(mine, { name: 'y' }));
  await assertSucceeds(getDoc(doc(user(HYD), 'shared_timetables/abc')));
  // Its document still names a BITS id.
  await assertFails(getDoc(doc(user(GMAIL), 'shared_timetables/2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff')));
  await assertSucceeds(getDoc(doc(user(GMAIL), 'shared_timetables/no-such-share')));
  await assertFails(setDoc(doc(user(GMAIL), 'shared_timetables/forged3'), { ownerId: 'f20220123H', name: 'x' }));
  await assertFails(setDoc(doc(user(GMAIL), 'shared_timetables/forged4'), { ownerId: 'ext_bob', name: 'x' }));
  await assertFails(deleteDoc(doc(user(GMAIL), 'shared_timetables/2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff')));
  await assertFails(getDocs(collection(user(GMAIL), 'shared_timetables')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'shared_timetables/abc')));
  await assertSucceeds(deleteDoc(mine));
});

await test('a share names its owner by account code, and replaces a BITS id with it', async () => {
  const uid = 'Ab3'.repeat(9) + 'Z'; // 28 characters, as Firebase issues
  const owner = env.authenticatedContext(uid, {
    email: HYD, email_verified: true, firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  const share = 'shared_timetables/coded';
  await assertSucceeds(setDoc(doc(owner, share), { ownerId: 'f20220123H', name: 'old' }));
  await assertFails(getDoc(doc(user(GMAIL), share)));
  await assertSucceeds(setDoc(doc(owner, share), { ownerId: uid, name: 'new' }));
  await assertSucceeds(getDoc(doc(user(GMAIL), share)));
  await assertFails(updateDoc(doc(owner, share), { blob: 'x' }));
  await assertFails(updateDoc(doc(user(OTHER), share), { name: 'mine now' }));
  await assertFails(deleteDoc(doc(user(GMAIL), share)));
  await assertFails(setDoc(doc(user(OTHER), 'shared_timetables/forged5'), { ownerId: uid, name: 'x' }));
  await assertSucceeds(deleteDoc(doc(owner, share)));
});

await test('a share holds what the app sends, and no more', async () => {
  const at = (id) => doc(user(HYD), `shared_timetables/${id}`);
  const section = (i) => ({ courseCode: `CS F${100 + i}`, sectionId: 'L1', comCode: 1000 + i, section: {
    sectionId: 'L1', type: 'SectionType.L', instructor: 'A LONG NAME, ANOTHER LONG NAME', room: 'F102',
    schedule: [{ days: ['DayOfWeek.M', 'DayOfWeek.W'], hours: [2, 3] }] } });
  const share = { name: 'My Sem', ownerName: 'Someone', ownerId: 'f20220123H', campus: 'hyderabad',
    sections: Array.from({ length: 40 }, (_, i) => section(i)), creditBasis: 'hours', term: '2026-2027_sem2',
    createdAt: serverTimestamp() };
  await assertSucceeds(setDoc(at('full'), share));
  await assertSucceeds(setDoc(at('full'), share)); // opening the share box again sends it again
  const { creditBasis, term, ...older } = share; // app versions before those fields
  await assertSucceeds(setDoc(at('older'), { ...older, ownerName: 'Anonymous', sections: [] }));
  for (const bad of [
    { name: 'x'.repeat(501) }, { name: 5 }, { ownerName: 'x'.repeat(301) }, { ownerName: ['x'] },
    { campus: 'x'.repeat(21) }, { term: { x: 1 } }, { creditBasis: 'x'.repeat(1000) }, { createdAt: 'x' },
    { sections: 'x' }, { sections: Array(101).fill(section(1)) },
  ]) {
    await assertFails(setDoc(at('bad'), { ...share, ...bad }));
    await assertFails(updateDoc(at('full'), bad));
  }
});

await test('a gmail account files a problem, reads it and replies', async () => {
  const mine = doc(user(GMAIL), 'bug_reports/jane');
  const report = { authorUid: 'ext_jane', authorEmail: GMAIL, category: 'a', subCategory: 'b', description: 'c',
    status: 'pending', createdAt: serverTimestamp(), updatedAt: serverTimestamp() };
  const say = (who, id, authorUid) => setDoc(doc(user(who), `bug_reports/jane/messages/${id}`),
    { authorUid, body: 'hi', isAdmin: false, createdAt: serverTimestamp() });
  await assertSucceeds(setDoc(mine, report));
  await assertSucceeds(getDocs(query(collection(user(GMAIL), 'bug_reports'), where('authorUid', '==', 'ext_jane'))));
  await assertSucceeds(say(GMAIL, 'm1', 'ext_jane'));
  await assertSucceeds(updateDoc(mine, { lastUserReplyAt: serverTimestamp() }));
  await assertFails(updateDoc(mine, { status: 'fixed' }));
  // The server's clock only: a date of one's own would pin a report to the top.
  const later = new Date('2099-01-01');
  await assertFails(updateDoc(mine, { lastUserReplyAt: later }));
  for (const bad of [{ createdAt: later }, { updatedAt: later }, { createdAt: 'x' }]) {
    await assertFails(setDoc(doc(user(GMAIL), 'bug_reports/dated'), { ...report, ...bad }));
  }
  await assertFails(setDoc(doc(user(GMAIL), 'bug_reports/jane/messages/extra'),
    { authorUid: 'ext_jane', body: 'hi', isAdmin: false, createdAt: serverTimestamp(), blob: 'x' }));
  await assertFails(getDoc(doc(user('bob@gmail.com'), 'bug_reports/jane')));
  await assertFails(say('bob@gmail.com', 'm2', 'ext_bob'));
  await assertFails(getDocs(collection(user(GMAIL), 'bug_reports')));
  await assertFails(setDoc(doc(user(GMAIL), 'bug_reports/forged'), { ...report, authorUid: 'f20220123H' }));
});

await test('a gmail account makes, finds and turns off its own calendar link', async () => {
  const link = doc(user(GMAIL), 'calendar_feeds/gmailgmailgmailgmail');
  await assertSucceeds(setDoc(link, { owner: 'ext_jane', timetableId: 't1' }));
  await assertSucceeds(getDocs(query(collection(user(GMAIL), 'calendar_feeds'), where('owner', '==', 'ext_jane'))));
  await assertFails(getDocs(query(collection(user(GMAIL), 'calendar_feeds'), where('owner', '==', 'ext_bob'))));
  await assertFails(getDoc(doc(user(HYD), 'calendar_feeds/gmailgmailgmailgmail')));
  await assertFails(setDoc(doc(user(GMAIL), 'calendar_feeds/othersothersothers12'), { owner: 'ext_bob', timetableId: 't1' }));
  await assertSucceeds(deleteDoc(link));
});

// ───────────────────────────────────────────────────────────────────────────
group('public reads still work without the kill-switch lookup');

await seed(async (db) => {
  await setDoc(doc(db, 'campuses/hyderabad/timetable/CS_F111'), { sections: [] });
  await setDoc(doc(db, 'reference/prerequisites/courses/CS_F211'), { groups: [] });
  await setDoc(doc(db, 'minors/finance'), { name: 'Finance' });
});

await test('a guest reads the campus catalogue', async () => {
  const guest = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(guest, 'campuses/hyderabad/timetable/CS_F111')));
});

await test('a guest reads reference data', async () => {
  const guest = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(guest, 'reference/prerequisites/courses/CS_F211')));
});

// Guests get timetables and electives only; anything else would be
// scrapable with the API key from the web bundle.
const SIGNED_IN_ONLY = [
  'minors/finance',
  'acad_drives_files/f1',
  'campuses/hyderabad/exam_seating/current',
  'campuses/hyderabad/academicCalendar/current',
  'campuses/hyderabad/catalog/course_history',
];
for (const path of SIGNED_IN_ONLY) {
  await test(`a guest CANNOT read ${path}`, async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), path)));
  });
  await test(`an anonymous account CANNOT read ${path}`, async () => {
    const anon = env.authenticatedContext('anon1', { firebase: { sign_in_provider: 'anonymous' } }).firestore();
    await assertFails(getDoc(doc(anon, path)));
  });
  await test(`a signed-in user reads ${path}`, async () => {
    await assertSucceeds(getDoc(doc(user(HYD), path)));
  });
}

await test('a guest reads what building a timetable needs', async () => {
  const guest = env.unauthenticatedContext().firestore();
  for (const path of ['campuses/hyderabad',
    'campuses/hyderabad/catalog/courses_master', 'reference/duplicate_courses/data/x']) {
    await assertSucceeds(getDoc(doc(guest, path)));
  }
});

await test('a list kept as one document opens to whoever may read its rows, and nobody writes it', async () => {
  const open = ['prerequisites', 'branches'];
  const signedIn = ['minors', 'professors_hyderabad', 'professors_pilani', 'exam_seating_goa'];
  const closed = ['internal', 'professors_data_hyderabad', 'professors_pending_hyderabad', 'exam_seating_dubai', 'courses_goa'];
  await seed(async db => {
    for (const name of [...open, ...signedIn, ...closed]) await setDoc(doc(db, `bundles/${name}`), { stamp: 'a', json: '[]' });
  });
  const guest = env.unauthenticatedContext().firestore();
  const anon = env.authenticatedContext('anon1', { firebase: { sign_in_provider: 'anonymous' } }).firestore();
  for (const db of [guest, anon]) {
    for (const name of open) await assertSucceeds(getDoc(doc(db, `bundles/${name}`)));
    for (const name of [...signedIn, ...closed]) await assertFails(getDoc(doc(db, `bundles/${name}`)));
  }
  for (const db of [user(HYD), user(GMAIL), user(ADMIN)]) {
    for (const name of [...open, ...signedIn]) {
      await assertSucceeds(getDoc(doc(db, `bundles/${name}`)));
      await assertFails(setDoc(doc(db, `bundles/${name}`), { stamp: 'b', json: '[]' }));
      await assertFails(deleteDoc(doc(db, `bundles/${name}`)));
    }
    for (const name of closed) await assertFails(getDoc(doc(db, `bundles/${name}`)));
    await assertFails(getDocs(query(collection(db, 'bundles'), limit(1))));
  }
  // Not published yet: the app must hear "nothing there", not "refused".
  await seed(async db => deleteDoc(doc(db, 'bundles/prerequisites')));
  await assertSucceeds(getDoc(doc(guest, 'bundles/prerequisites')));
  // Seating switched off for one campus closes its copy as well.
  await seed(async db => setDoc(doc(db, 'reference/app_config'), { seating_goa_off: true }, { merge: true }));
  await assertFails(getDoc(doc(user(HYD), 'bundles/exam_seating_goa')));
  await assertSucceeds(getDoc(doc(user(HYD), 'bundles/exam_seating_hyderabad')));
  await seed(async db => setDoc(doc(db, 'reference/app_config'), { seating_goa_off: false }, { merge: true }));
});

await test('new campus, reference and admin data stays private by default', async () => {
  const internal = [
    'campuses/hyderabad/catalog/internal',
    'campuses/hyderabad/courses_master/CS_F111',
    'campuses/hyderabad/metadata/staging',
    'campuses/hyderabad/timetable/course/private/note',
    'campuses/hyderabad/admin/uploads',
    'campuses/staging/timetable/course',
    'reference/app_config/notes/review',
    'reference/branches/data/CS/internal/a',
    'reference/prerequisites/courses/test/private/a',
    'reference/professors/pending/person',
    'admin_metadata/internal',
  ];
  await seed(async db => {
    for (const path of internal) await setDoc(doc(db, path), {private: true});
  });
  for (const db of [env.unauthenticatedContext().firestore(), user(HYD), user(GMAIL)]) {
    for (const path of internal) await assertFails(getDoc(doc(db, path)));
    for (const path of ['campuses', 'admin_metadata', 'campuses/hyderabad/catalog', 'campuses/hyderabad/courses_master',
      'campuses/hyderabad/metadata', 'campuses/hyderabad/academicCalendar']) {
      await assertFails(getDocs(query(collection(db, path), limit(1))));
    }
    await assertSucceeds(getDocs(collection(db, 'campuses/hyderabad/timetable')));
    await assertSucceeds(getDocs(collection(db, 'reference/branches/data')));
    await assertSucceeds(getDocs(collection(db, 'reference/prerequisites/courses')));
  }
  await seed(async db => {
    await setDoc(doc(db, 'campuses/goa/metadata/current'), {curricula: {'2026': {updatedAt: 'v1'}}});
    await setDoc(doc(db, 'campuses/goa/catalog/timetable_2025'), {private: true});
  });
  await assertFails(getDoc(doc(user(HYD), 'campuses/goa/catalog/timetable_2025')));
  await assertSucceeds(getDoc(doc(user(HYD), 'campuses/goa/catalog/timetable_2026')));
  await assertSucceeds(getDocs(collection(user(HYD), 'campuses/pilani/exam_seating')));
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), 'campuses/goa/catalog/timetable_2026')));
});

await test('a published course master replaces public access to raw admin records', async () => {
  const view = 'campuses/pilani/catalog/courses_master';
  const source = 'campuses/pilani/courses_master';
  await seed(async db => {
    await setDoc(doc(db, view), {entriesJson: '[]'});
    await setDoc(doc(db, source + '/CS_F111'), {internal: true});
  });
  for (const db of [env.unauthenticatedContext().firestore(), user(HYD), user(GMAIL)]) {
    await assertSucceeds(getDoc(doc(db, view)));
    await assertFails(getDoc(doc(db, source + '/CS_F111')));
    await assertFails(getDocs(collection(db, source)));
  }
  await assertSucceeds(getDocs(collection(user(ADMIN), source)));
});

await test('a signed-in user CANNOT list acad drive files in bulk', async () => {
  await assertFails(getDocs(collection(user(HYD), 'acad_drives_files')));
  await assertFails(getDocs(query(collection(user(HYD), 'acad_drives_files'), limit(1))));
});

await test('a file taken down for holding marks is unreadable, address included', async () => {
  await seed((db) => setDoc(doc(db, 'acad_drives_files/marks'), { storagePath: 'x/marks.xlsx', duplicateOf: 'private' }));
  await seed((db) => setDoc(doc(db, 'acad_drives_files/copy'), { storagePath: 'x/a.pdf', duplicateOf: 'f1' }));
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_files/marks')));
  await assertSucceeds(getDoc(doc(user(HYD), 'acad_drives_files/copy')));
});

await test('nobody reads the old drive index or tags collections', async () => {
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_index/i1')));
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_tags/t1')));
});

await test('a guest CANNOT list acad drive files in bulk', async () => {
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(), 'acad_drives_files')));
});

await test('a non-admin still cannot write campus data', async () => {
  await assertFails(
    setDoc(doc(user(HYD), 'campuses/hyderabad/timetable/CS_F111'), { sections: [] }),
  );
});

// ───────────────────────────────────────────────────────────────────────────
group('professor directory is not anonymously scrapable');

await seed(async (db) => {
  await setDoc(doc(db, 'reference/professors/hyderabad-entries/p1'), {
    name: 'Prof X', chamber: 'D-201', schedule: [],
  });
});

await test('an anonymous visitor CANNOT list the professor directory', async () => {
  await assertFails(getDocs(collection(env.unauthenticatedContext().firestore(),
    'reference/professors/hyderabad-entries')));
});

await test('an anonymous visitor CANNOT read a professor doc', async () => {
  await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(),
    'reference/professors/hyderabad-entries/p1')));
});

await test('nor can an anonymous account', async () => {
  const anon = env.authenticatedContext('anon2', { firebase: { sign_in_provider: 'anonymous' } }).firestore();
  await assertFails(getDoc(doc(anon, 'reference/professors/hyderabad-entries/p1')));
});

await test('a signed-in user still sees the directory (the real flow)', async () => {
  await assertSucceeds(getDocs(collection(user(HYD),
    'reference/professors/hyderabad-entries')));
});

await test('a guest can read the reference/app_config DOCUMENT itself', async () => {
  // MaintenanceGate reads this document before sign-in.
  await seed(async (db) => {
    await setDoc(doc(db, 'reference/app_config'), { maintenance: false });
  });
  await assertSucceeds(
    getDoc(doc(env.unauthenticatedContext().firestore(), 'reference/app_config')));
});

await test('only admins can change the Registration and ERP switches', async () => {
  const path = 'reference/app_config';
  for (const db of [env.unauthenticatedContext().firestore(), user(HYD), user(GMAIL)]) {
    await assertFails(updateDoc(doc(db, path), { registration_off: true }));
    await assertFails(updateDoc(doc(db, path), { erp_enabled: true }));
  }
  const admin = doc(user(ADMIN), path);
  await assertSucceeds(updateDoc(admin, { registration_off: true }));
  await assertSucceeds(updateDoc(admin, { erp_enabled: true }));
  const config = (await getDoc(doc(user(HYD), path))).data();
  if (!config.registration_off || !config.erp_enabled) throw new Error('switches were lost');
});

await test('publishing and opening hosted links pause independently, revocation stays available', async () => {
  const config = doc(user(ADMIN), 'reference/app_config');
  const mine = user(HYD), other = user(OTHER);
  const path = 'shared_timetables/student-control';
  const busy = 'availability/a-2f8a1c04-aaaa-4bbb-8ccc-ddddeeeeffff';
  const share = { ownerId: 'f20220123', name: 'x' };
  const mask = { ownerId: 'f20220123', days: [0,1,2,3,4,5], expiresAt: new Date(Date.now()+86400000) };
  await assertSucceeds(setDoc(doc(mine, path), share));
  await assertSucceeds(setDoc(doc(mine, busy), mask));
  try {
    await assertFails(updateDoc(doc(mine, 'reference/app_config'), { sharing_off: true }));
    await assertSucceeds(updateDoc(config, { sharing_off: true }));
    await assertFails(setDoc(doc(mine, path + '-new'), share));
    await assertFails(updateDoc(doc(mine, path), { name: 'new' }));
    await assertFails(setDoc(doc(mine, busy.replace('2f8a', '1f8a')), mask));
    for (const p of [path, busy]) await assertSucceeds(getDoc(doc(other, p)));
    await assertSucceeds(updateDoc(config, { sharing_off: false, shared_links_off: true }));
    for (const p of [path, busy]) await assertFails(getDoc(doc(other, p)));
    await assertFails(setDoc(doc(mine, path + '-new'), share));
    for (const col of ['shared_timetables', 'availability']) {
      await assertSucceeds(getDocs(query(collection(mine, col), where('ownerId', '==', share.ownerId))));
    }
    await assertSucceeds(setDoc(doc(mine, path), { revoked: true }));
    await assertSucceeds(deleteDoc(doc(mine, busy)));
  } finally {
    await updateDoc(config, { sharing_off: false, shared_links_off: false });
  }
});

await test('campus controls and submissions preserve other campuses, admin access and reporting', async () => {
  const config = doc(user(ADMIN), 'reference/app_config');
  const mine = user(HYD);
  const fields = { seating_goa_off: true, updates_hyderabad_off: true,
    chamber_suggestions_off: true, drive_submissions_off: true };
  const submit = () => setDoc(doc(mine, 'acad_drives_submissions/paused'), {
    driveLink: 'https://drive.google.com/y', title: 'notes', contributorName: 'me', submittedBy: HYD, status: 'pending' });
  const suggest = () => setDoc(doc(mine, 'chamber_suggestions/paused'), { campus: 'hyderabad',
    professorId: 'p1', professorName: 'A B', chamber: 'D-207', submittedBy: HYD, status: 'pending' });
  await assertFails(updateDoc(doc(mine, 'reference/app_config'), fields));
  try {
    await assertSucceeds(updateDoc(config, fields));
    await assertFails(getDocs(collection(mine, 'campuses/goa/exam_seating')));
    await assertFails(getDoc(doc(mine, 'campuses/goa/exam_seating/current')));
    await assertSucceeds(getDocs(collection(user(ADMIN), 'campuses/goa/exam_seating')));
    await assertSucceeds(getDocs(collection(mine, 'campuses/hyderabad/exam_seating')));
    await assertFails(setDoc(doc(mine, 'announcements/paused'), post()));
    await assertSucceeds(getDoc(doc(mine, 'announcements/ok')));
    await assertFails(submit());
    await assertFails(suggest());
  } finally {
    await updateDoc(config, Object.fromEntries(Object.keys(fields).map(key => [key, false])));
  }
  await assertSucceeds(submit());
  await assertSucceeds(suggest());
  await assertSucceeds(setDoc(doc(mine, 'announcements/paused'), post()));
});

await test('other reference data stays open for guests', async () => {
  // Guests build timetables without signing in, so prerequisites, branches and
  // app_config must not be caught by the professors rule.
  const guest = env.unauthenticatedContext().firestore();
  await assertSucceeds(getDoc(doc(guest, 'reference/prerequisites/courses/CS_F211')));
});

// ───────────────────────────────────────────────────────────────────────────
group('cache freshness markers are readable by the clients that poll them');

// Every service that caches locally polls a metadata document to decide whether
// its cache is stale. LocalCacheService.readIfFresh swallows a failed read and
// reports "stale", so a marker the rules do not cover does not raise — it
// silently disables the cache and turns every load into a full collection scan.
// PrerequisitesRepository pointed at a top-level `metadata/prerequisites`,
// which no rule matches, and did exactly that.
for (const path of [
  'reference/prerequisites',            // PrerequisitesRepository
  'reference/branches/data/_metadata',  // BranchStructureService
  'admin_metadata/professors_hyderabad',// ProfessorService
  'admin_metadata/exam_seating',        // ExamSeatingService
  'campuses/hyderabad/metadata/current',// CoursesMaster / CourseDataService
]) {
  await test(`a guest can read ${path}`, async () => {
    await assertSucceeds(
      getDoc(doc(env.unauthenticatedContext().firestore(), path)));
  });
}

await test('a non-admin still cannot bump the prerequisites marker', async () => {
  await assertFails(
    setDoc(doc(user(HYD), 'reference/prerequisites'),
        { lastUpdated: 'x' }, { merge: true }));
});

// ───────────────────────────────────────────────────────────────────────────
group('acad_drives_overrides: only admins correct a file');

const override = (over = {}) => ({
  resource_type: 'pyq', exam: 'midsem', acad_year: 2023, semester: 1,
  course_codes: ['CS F211'], tags: ['Makeup'], updatedBy: ADMIN, ...over,
});

await test('an admin can tag a file, clear what is unknown, and undo it', async () => {
  const ref = doc(user(ADMIN), 'acad_drives_overrides/f1');
  await assertSucceeds(setDoc(ref, override()));
  await assertSucceeds(setDoc(ref, override({ exam: null, acad_year: null, semester: null, tags: [] })));
  await assertSucceeds(setDoc(ref, override({ semester: 'summer' })));
  await assertSucceeds(getDoc(ref));
  await assertSucceeds(deleteDoc(ref));
});

await test('an admin CANNOT save a type the app does not know, no course, or extra fields', async () => {
  const ref = doc(user(ADMIN), 'acad_drives_overrides/f2');
  await assertFails(setDoc(ref, override({ resource_type: 'memes' })));
  await assertFails(setDoc(ref, override({ course_codes: [] })));
  await assertFails(setDoc(ref, override({ storagePath: 'x' })));
});

await test('a student CANNOT tag or read corrections', async () => {
  await assertFails(setDoc(doc(user(HYD), 'acad_drives_overrides/f3'), override()));
  await assertFails(getDoc(doc(user(HYD), 'acad_drives_overrides/f1')));
});

// ───────────────────────────────────────────────────────────────────────────
group('admin_emails stays invisible');

await test('nobody can read the admin allowlist', async () => {
  await assertFails(getDoc(doc(user(HYD), 'admin_emails/someone@bits.ac.in')));
});

if (process.env.FIREBASE_STORAGE_EMULATOR_HOST) {
  group('storage: admins upload booklets, and nobody reads anything');
  const bucket = (email, extra = {}) => env.authenticatedContext('u', {
    email, email_verified: true, firebase: { sign_in_provider: 'google.com' }, ...extra,
  }).storage();
  const put = (storage, path = 'admin_uploads/t.pdf') => uploadString(ref(storage, path), 'x').then(() => {});

  await test('only an admin signed in with Google uploads, and only there', async () => {
    await assertSucceeds(put(bucket(ADMIN)));
    await assertFails(put(bucket(ADMIN), 'elsewhere.pdf'));
    await assertFails(put(bucket(ADMIN, { email_verified: false })));
    await assertFails(put(bucket(ADMIN, { firebase: { sign_in_provider: 'password' } })));
    await assertFails(put(bucket(HYD)));
    await assertFails(put(env.unauthenticatedContext().storage()));
  });
  await test('not even an admin reads one back', async () => {
    await assertFails(getBytes(ref(bucket(ADMIN), 'admin_uploads/t.pdf')));
    await assertFails(getBytes(ref(bucket(HYD), 'admin_uploads/t.pdf')));
  });
} else {
  console.log('\nstorage rules NOT tested: run the emulator with --only firestore,storage');
}

await test('availability observations, assignments, refresh windows and audit are callable-only', async () => {
  for (const email of [HYD, ADMIN]) {
    const db = user(email);
    for (const path of ['availability_updaters/user', 'availability_windows/user',
      'registration_availability/goa/courses/CS F211', 'registration_availability/goa/sessions/user', 'availability_audit/event']) {
      await assertFails(getDoc(doc(db, path)));
      await assertFails(setDoc(doc(db, path), { status: 'Open' }));
    }
  }
});

await env.cleanup();
console.log(failures === 0 ? '\nall passed\n' : `\n${failures} failed\n`);
process.exit(failures === 0 ? 0 : 1);

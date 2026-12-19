import { initializeApp, cert } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import fs from 'fs';
import path from 'path';
import { fileURLToPath } from 'url';
import dotenv from 'dotenv';

const __filename = fileURLToPath(import.meta.url);
const __dirname = path.dirname(__filename);

dotenv.config({ path: path.join(__dirname, '..', '.env') });

const serviceAccount = {
  type: "service_account",
  project_id: process.env.FIREBASE_PROJECT_ID,
  private_key_id: process.env.FIREBASE_PRIVATE_KEY_ID,
  private_key: process.env.FIREBASE_PRIVATE_KEY?.replace(/\\n/g, '\n'),
  client_email: process.env.FIREBASE_CLIENT_EMAIL,
  client_id: process.env.FIREBASE_CLIENT_ID,
  auth_uri: process.env.FIREBASE_AUTH_URI,
  token_uri: process.env.FIREBASE_TOKEN_URI,
  auth_provider_x509_cert_url: process.env.FIREBASE_AUTH_PROVIDER_X509_CERT_URL,
  client_x509_cert_url: process.env.FIREBASE_CLIENT_X509_CERT_URL
};

initializeApp({ credential: cert(serviceAccount) });
const db = getFirestore();

const CAMPUSES = ['pilani', 'goa', 'hyderabad'];
const COMMIT = process.argv.includes('--commit');
const DELETE_MISSING = process.argv.includes('--delete-missing');
const docIdFor = (code) => code.replace(/[^a-zA-Z0-9]/g, '_');

// Firestore's hard document limit is 1MiB; leave headroom.
const MAX_BUNDLE_BYTES = 900 * 1024;

function sanitize(s) {
  return (s || '').replace(/[\n\r]/g, ' ').replace(/\s+/g, ' ').trim();
}

/**
 * Writes the single-document catalogue bundle the app reads on cold start.
 *
 * Without this the client would have to read every courses_master document
 * (~2.8k per campus) on each load. Built from the same in-memory `courses`
 * array we just uploaded, so it costs no extra reads.
 */
async function writeCatalogBundle(campusId, courses) {
  const entries = courses
    .map((c) => ({
      // Keys must match CourseMasterEntry.fromMap in the Dart client.
      course_code: c.course_code,
      title: c.title,
      credits: typeof c.credits === 'number' ? c.credits : Number(c.credits) || 0,
      type: c.type || 'Normal',
      ...(c.credit_hours ? { credit_hours: c.credit_hours } : {}),
    }))
    .sort((a, b) => a.course_code.localeCompare(b.course_code));

  const entriesJson = JSON.stringify(entries);
  const bytes = Buffer.byteLength(entriesJson, 'utf8');
  if (bytes > MAX_BUNDLE_BYTES) {
    throw new Error(
      `${campusId}: bundle is ${(bytes / 1024).toFixed(1)}KB, over the ` +
      `${MAX_BUNDLE_BYTES / 1024}KB single-document budget — needs chunking`
    );
  }

  const stamp = new Date();
  await db.doc(`campuses/${campusId}/catalog/courses_master`).set({
    version: stamp.toISOString(),
    count: entries.length,
    entriesJson,
  });

  // Clients cache the catalogue locally and only re-read when the campus
  // metadata says it's newer. Without this bump they'd serve the stale bundle
  // until their 72h TTL expired.
  await db.doc(`campuses/${campusId}/metadata/current`).set(
    { lastUpdated: stamp.toISOString(), version: String(stamp.getTime()) },
    { merge: true }
  );

  console.log(
    `  Bundle written: ${entries.length} entries, ${(bytes / 1024).toFixed(1)} KB` +
    ` (+ metadata bumped so clients refresh)`
  );
}

/**
 * Brings one campus in line with the course list. Compared with the live
 * catalogue first, so a dry run shows exactly what would change, and so what
 * the list doesn't know survives: credit hours, which only the timetable
 * booklets print, and courses the timetable upload added by itself.
 */
async function uploadForCampus(campusId, courses) {
  const bundle = await db.doc(`campuses/${campusId}/catalog/courses_master`).get();
  const live = new Map(JSON.parse(bundle.data()?.entriesJson || '[]').map((e) => [e.course_code, e]));
  // The list repeats some codes; the last one wins, as it did doc by doc.
  const unique = [...new Map(courses.map((c) => [c.course_code, c])).values()];
  const next = unique.map((c) => {
    const was = live.get(c.course_code);
    const hours = was?.credit_hours || 0;
    // A 2026 course counts in hours only; a unit count would put it back in units.
    return { ...c, credits: hours && !was.credits ? 0 : c.credits, ...(hours ? { credit_hours: hours } : {}) };
  });
  const listed = new Set(next.map((c) => c.course_code));
  const added = next.filter((c) => !live.has(c.course_code));
  const changed = next.filter((c) => {
    const was = live.get(c.course_code);
    return was && (was.title !== c.title || was.credits !== c.credits || (was.type || 'Normal') !== c.type);
  });
  const missing = [...live.values()].filter((e) => !listed.has(e.course_code));
  console.log(`\n${campusId}: ${added.length} to add, ${changed.length} to change, ${missing.length} live but not in the list (${DELETE_MISSING ? 'DELETED' : 'kept'})`);
  for (const c of added.slice(0, 20)) console.log(`  + ${c.course_code} ${c.title}`);
  for (const c of changed.slice(0, 20)) console.log(`  ~ ${c.course_code} ${live.get(c.course_code).title} (${live.get(c.course_code).credits}) -> ${c.title} (${c.credits})`);
  if (missing.length) console.log(`  not in the list: ${missing.slice(0, 20).map((e) => e.course_code).join(', ')}${missing.length > 20 ? ', …' : ''}`);
  if (!COMMIT) return;

  const masterRef = db.collection(`campuses/${campusId}/courses_master`);
  const ops = [
    ...[...added, ...changed].map((c) => (batch) => batch.set(masterRef.doc(docIdFor(c.course_code)), { ...c, updated_at: new Date().toISOString() }, { merge: true })),
    ...(DELETE_MISSING ? missing.map((e) => (batch) => batch.delete(masterRef.doc(docIdFor(e.course_code)))) : []),
  ];
  for (let i = 0; i < ops.length; i += 450) {
    const batch = db.batch();
    ops.slice(i, i + 450).forEach((op) => op(batch));
    await batch.commit();
  }
  await writeCatalogBundle(campusId, [...next, ...(DELETE_MISSING ? [] : missing)]);
}

async function uploadCoursesMaster() {
  console.log('Starting courses_master upload...');

  const dataPath = process.argv.slice(2).find((a) => !a.startsWith('--')) ?? path.join(__dirname, '..', '..', 'courses_final.json');
  if (!fs.existsSync(dataPath)) throw new Error('courses_final.json not found at ' + dataPath);

  const rawData = JSON.parse(fs.readFileSync(dataPath, 'utf8'));

  // Flatten: top-level key is department prefix, nested entries have code suffix
  const courses = [];
  for (const [prefix, entries] of Object.entries(rawData)) {
    for (const entry of entries) {
      const courseCode = `${prefix} ${entry.code}`;
      const type = entry.type === 'ATC' ? 'ATC' : 'Normal';
      courses.push({
        course_code: sanitize(courseCode),
        title: sanitize(entry.title),
        credits: entry.units || 0,
        type,
      });
    }
  }

  console.log(`Parsed ${courses.length} courses from courses_final.json`);

  for (const campus of CAMPUSES) {
    await uploadForCampus(campus, courses);
  }

  console.log(COMMIT ? '\nUpload complete' : '\nDry run. Re-run with --commit to write.');
}

async function main() {
  try {
    await uploadCoursesMaster();
    process.exit(0);
  } catch (error) {
    console.error('Error:', error);
    process.exit(1);
  }
}

process.on('SIGINT', () => { console.log('\nInterrupted'); process.exit(1); });
main().catch(console.error);

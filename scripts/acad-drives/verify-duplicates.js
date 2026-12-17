#!/usr/bin/env node
// Checks reference/duplicate_courses against official sources and prints a
// verdict for every pair. Read-only.
//
//   node -r dotenv/config verify-duplicates.js > verdicts.txt
//
// Evidence, strongest first:
// - CMS course names from the SWD/LMS rips: "ECEEEEINSTR F242 CONTROL SYSTEMS"
//   is one course cross-listed as ECE, EEE and INSTR F242.
// - Bulletin titles (bulletin-titles.json) for current codes.
// - courses_master titles, last: they hold known errors (PHA F212 is listed as
//   Microbiology; the Bulletin and the CMS say Dispensing Pharmacy).
const admin = require('firebase-admin');
const fs = require('fs');
const path = require('path');
const { abbreviates } = require('./match');

const NUMERALS = /^(I|II|III|IV|V|[0-9])$/;
const STOP = new Set(['AND', 'OF', 'THE', 'IN', 'TO', 'FOR', 'A', 'WITH']);
const words = (t) => t.toUpperCase().replace(/&/g, ' AND ').replace(/[^A-Z0-9 ]/g, ' ').split(/\s+/).filter((w) => w && !STOP.has(w));

/** Same course name, allowing BITS abbreviations ("DATA STRUCTURES & ALGO"). */
function sameTitle(a, b) {
  const A = words(a), B = words(b);
  if (A.filter((w) => NUMERALS.test(w)).join() !== B.filter((w) => NUMERALS.test(w)).join()) return false;
  if (A.join(' ') === B.join(' ')) return true;
  // A truncated title ("Functions and Working of Stock") starts the full one.
  const [sa, la] = A.length <= B.length ? [A, B] : [B, A];
  if (sa.length >= 2 && sa.every((w, i) => la[i] === w || (i === sa.length - 1 && la[i].startsWith(w)))) return true;
  const [short, long] = A.join(' ').length <= B.join(' ').length ? [a, b] : [b, a];
  if (abbreviates && abbreviates(short, long)) return true;
  // Word by word, each a prefix of the other ("ENGG" / "ENGINEERING").
  const S = words(short), L = words(long);
  return S.length === L.length && S.every((w, i) => L[i].startsWith(w.replace(/G+$/, '')) || w.startsWith(L[i]));
}

/** "ECEEEEINSTR" → ["ECE", "EEE", "INSTR"], using only departments that have
 * a course with this number, so the split is never a guess. */
function splitDepartments(glued, number, codes) {
  const depts = [...new Set([...codes].map((c) => c.split(' ')[0]))].filter((d) => codes.has(`${d} ${number}`));
  const go = (rest) => {
    if (!rest) return [];
    for (const d of depts.sort((x, y) => y.length - x.length)) {
      if (rest.startsWith(d)) { const tail = go(rest.slice(d.length)); if (tail) return [d, ...tail]; }
    }
    return null;
  };
  return go(glued);
}

async function main() {
  admin.initializeApp({ credential: admin.credential.cert(require(process.env.SERVICE_ACCOUNT_PATH || './serviceAccountKey.json')) });
  const db = admin.firestore();
  const map = (await db.doc('reference/duplicate_courses').get()).data().codeMap;

  const master = {};
  for (const campus of ['hyderabad', 'pilani', 'goa']) {
    for (const d of (await db.collection(`campuses/${campus}/courses_master`).get()).docs) {
      const { course_code: c, title } = d.data();
      if (c && title) master[c.trim()] ??= title.trim();
    }
  }
  const bulletin = {};
  // Some rows ran together when the Bulletin was parsed ("TIC Projects 3 BITS F412 …"): skip those.
  for (const [title, code] of JSON.parse(fs.readFileSync(path.join(__dirname, 'bulletin-titles.json'), 'utf8'))) {
    if (!/\b[A-Z]{2,5} [FCG]\d{3}\b|\s\d\s/.test(title)) bulletin[code] = title;
  }
  const known = new Set([...Object.keys(master), ...Object.keys(bulletin), ...Object.keys(map)]);

  // CMS names: the course folder of each rip, "<DEPTS> <NUMBER> <TITLE>".
  const cms = {}; // code -> title
  const crossListed = []; // sets of codes sharing one CMS course
  const seen = new Set();
  const files = await db.collection('acad_drives_files').select('driveName', 'path').get();
  for (const doc of files.docs) {
    const { driveName = '', path: p = '' } = doc.data();
    if (!/\b(CMS|LMS)\b/i.test(`${driveName} ${p}`)) continue;
    for (const seg of p.split('/')) {
      const m = seg.match(/^([A-Z]{2,})\s+([FCG]\d{3})\s+(.+?)(?:\s+(?:FIRST|SECOND)\s+SEMESTER.*)?$/);
      // CMS course names are in capitals; "MF F344 Seating arrangement" is a folder.
      if (!m || seen.has(seg) || m[3] !== m[3].toUpperCase()) continue;
      seen.add(seg);
      const depts = splitDepartments(m[1], m[2], known);
      if (!depts) break;
      const codes = depts.map((d) => `${d} ${m[2]}`);
      for (const c of codes) cms[c] ??= m[3].trim();
      if (codes.length > 1) crossListed.push(codes);
      break;
    }
  }
  const together = (a, b) => crossListed.some((s) => s.includes(a) && s.includes(b));
  const official = (c) => cms[c] || bulletin[c];

  const verdicts = { cross_listed: [], renumbered: [], conflict: [], unverified: [] };
  const pairs = new Set();
  for (const [a, bs] of Object.entries(map)) for (const b of bs) pairs.add([a, b].sort().join('|'));
  for (const k of [...pairs].sort()) {
    const [a, b] = k.split('|');
    const ta = official(a), tb = official(b);
    const line = `${a} "${ta || master[a] || '?'}"  ~  ${b} "${tb || master[b] || '?'}"`;
    if (together(a, b)) verdicts.cross_listed.push(line);
    else if (ta && tb) (sameTitle(ta, tb) ? verdicts.renumbered : verdicts.conflict).push(`${line}  [official titles]`);
    else if ((ta || master[a]) && (tb || master[b]) && !sameTitle(ta || master[a], tb || master[b])) verdicts.conflict.push(`${line}  [course list only]`);
    else if (ta || tb) verdicts.renumbered.push(`${line}  [one official title]`);
    else verdicts.unverified.push(line);
  }
  const missing = [];
  for (const set of crossListed) {
    for (let i = 0; i < set.length; i++) for (let j = i + 1; j < set.length; j++) {
      const [a, b] = [set[i], set[j]];
      if (!(map[a] || []).includes(b) && !(map[b] || []).includes(a)) missing.push(`${a} ~ ${b}  "${cms[a]}"`);
    }
  }

  console.log(`${pairs.size} pairs; ${Object.keys(cms).length} codes with a CMS name; ${crossListed.length} CMS cross-listings\n`);
  for (const [name, list] of Object.entries(verdicts)) {
    console.log(`== ${name} (${list.length})`);
    if (name !== 'cross_listed' && name !== 'renumbered') list.forEach((l) => console.log(`  ${l}`));
  }
  console.log(`\n== cross-listed in the CMS but missing from the map (${[...new Set(missing)].length})`);
  [...new Set(missing)].forEach((l) => console.log(`  ${l}`));
  const wrongTitles = Object.keys(master).filter((c) => official(c) && !sameTitle(official(c), master[c]));
  console.log(`\n== course-list titles that disagree with the CMS/Bulletin (${wrongTitles.length})`);
  wrongTitles.forEach((c) => console.log(`  ${c}: list "${master[c]}", official "${official(c)}"`));
  process.exit(0);
}

if (require.main === module) main().catch((e) => { console.error(e); process.exit(1); });
module.exports = { sameTitle, splitDepartments };

// Files whose course deserves a second look, from the records alone: no downloads,
// no model, nothing written to the database. Pure.

// Same name and size is the same file. Checksums are weaker here: blank forms and
// templates are shared by many courses under different names.
const twinKey = (f) => (f.size > 2000 && f.name ? `${f.name.toLowerCase()}|${f.size}` : null);

/** [{ id, why, now, says, via, drive, path }]. `place(f)` is the matcher's result for a file.
 *  copy   the same file sits in a folder that names another course
 *  guess  a short form in the file's own name, too weak to file it by */
function review(files, matcher, place) {
  const placed = files.map((f) => ({ f, r: place(f) }));
  const named = new Map(); // twinKey -> codes named by the folders of its copies
  for (const { f, r } of placed) {
    const key = twinKey(f);
    if (!key || (r.tier !== 'code' && r.tier !== 'pin')) continue;
    named.set(key, [...(named.get(key) || []), ...r.codes]);
  }
  const rows = [];
  for (const { f, r } of placed) {
    if (f.duplicateOf || r.tier === 'code' || r.tier === 'pin') continue;
    const now = (f.course_codes || []).filter((c) => c !== 'unclassified');
    const add = (why, says, via) => {
      rows.push({ id: f.id, why, now: now[0] || 'unclassified', says: says[0], via, drive: f.driveName, path: f.path });
    };
    const copies = matcher._distinct(named.get(twinKey(f)) || []);
    if (copies.length === 1) {
      // A copy that agrees settles it, guess or not.
      if (!copies.some((c) => now.some((o) => matcher.same(o, c)))) add('copy', copies, 'same file in a folder with this code');
    } else if (r.guess && !r.tier) add('guess', r.guess.codes, r.guess.via);
  }
  return rows.sort((a, b) => a.why.localeCompare(b.why) || a.drive.localeCompare(b.drive) || a.path.localeCompare(b.path));
}

module.exports = { review };

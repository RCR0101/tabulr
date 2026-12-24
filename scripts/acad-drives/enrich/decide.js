// Turns what was read into what should change. Pure.
const { KIND_TYPES } = require('./model');

const ENRICH_VERSION = 3;
// Papers, and the unsorted pile a paper may be hiding in. Files with no course are read whatever their type.
const READ_TYPES = ['pyq', 'solutions', 'other'];

/** Whether a file still needs reading: new, unreadable last time, or an
 * older run took its header's word without asking the model what it is. */
function needsRead(meta) {
  return !meta || meta.v < 2 || meta.source === 'none' || (meta.v < ENRICH_VERSION && !meta.kind);
}

/** The values a file should have. m is the model's merged answer, or null. */
function propose(f, { header, m, settled, collection }) {
  const printed = header.acad_year && !header.from_date ? header : null;
  const read = m?.acad_year ? m : null;
  // A date can't show a delayed exam (a Sem 2 compre held in June 2020), so it only fills a gap.
  const dated = f.acad_year && f.semester ? null : read || (header.acad_year ? header : null);
  const t = printed || (read && !read.from_date ? read : dated);
  // A file the model says is something else moves to that type.
  let type = m?.kind && READ_TYPES.includes(f.resource_type) ? KIND_TYPES[m.kind] : f.resource_type;
  // Nothing in an unsorted file's path says exam, so the page has to.
  if (f.resource_type === 'other' && m?.is_paper && !header.exam && !m.exam) type = 'other';
  return {
    is_paper: m?.is_paper ?? (header.exam ? true : null),
    exam: header.exam ?? m?.exam ?? f.exam ?? null,
    acad_year: collection ? null : t?.acad_year ?? f.acad_year ?? null,
    semester: collection ? null : t ? t.semester ?? null : f.semester ?? null,
    source: settled ? 'header' : m ? 'model' : header.exam || header.acad_year ? 'header' : 'none',
    type,
  };
}

/** The fields to write for a proposal; null means remove the field. */
function changes(f, p, collection) {
  const out = {};
  const set = (k, v) => { if (v != null && v !== f[k]) out[k] = v; };
  set('resource_type', p.type);
  if (p.type === 'pyq' || p.type === 'solutions') {
    set('exam', p.exam); set('acad_year', p.acad_year); set('semester', p.semester);
    if (collection) for (const k of ['acad_year', 'semester']) if (f[k] != null) out[k] = null;
  }
  return out;
}

module.exports = { ENRICH_VERSION, READ_TYPES, needsRead, propose, changes };

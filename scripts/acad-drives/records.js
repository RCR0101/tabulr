// Every record in acad_drives_files, without reading all 122,000 each time.
//
// A copy is kept in R2, where both Workers refuse it. A load takes that copy
// and asks Firestore only for what was written since. So every write to a
// record must go through stamped(): one that doesn't is invisible here until
// the next full read. Two counts catch a deleted record and a file hidden
// without a stamp, and a full read every 35 days catches the rest.
//
// The copy is only a cache. If two machines overwrite each other's, the next
// load just asks for more changes.
const zlib = require('zlib');
const { Timestamp, FieldValue } = require('firebase-admin').firestore;

const KEY = 'tabulr_private/files.ndjson.gz';
const COLLECTION = 'acad_drives_files';
const FULL_EVERY = 35 * 864e5;

/** The fields of a write to a record, marked so the next load sees it. */
const stamped = (fields) => ({ ...fields, updatedAt: FieldValue.serverTimestamp() });

// A Timestamp turns into { _seconds, _nanoseconds } in JSON by itself.
const revive = (v) => {
  if (!v || typeof v !== 'object') return v;
  if (typeof v._seconds === 'number' && typeof v._nanoseconds === 'number') return new Timestamp(v._seconds, v._nanoseconds);
  for (const k of Object.keys(v)) v[k] = revive(v[k]);
  return v;
};

function pack({ rows, asOf, fullAt }) {
  const lines = [JSON.stringify({ v: 1, asOf, fullAt, count: rows.size })];
  for (const [id, data] of rows) lines.push(JSON.stringify([id, data]));
  return zlib.gzipSync(lines.join('\n'));
}

function unpack(body) {
  const [head, ...lines] = zlib.gunzipSync(body).toString('utf8').split('\n');
  const { v, asOf, fullAt, count } = revive(JSON.parse(head));
  const rows = new Map(lines.map((l) => { const [id, data] = JSON.parse(l); return [id, revive(data)]; }));
  if (v !== 1 || rows.size !== count) throw new Error(`holds ${rows.size} records, says ${count}`);
  return { rows, asOf, fullAt };
}

class FileRecords {
  /** `r2` is { get(key) -> Buffer or null, put(key, Buffer) }. */
  constructor(db, r2, { full = false, log = console.log } = {}) {
    Object.assign(this, { db, r2, full, log, rows: null, asOf: null, fullAt: 0 });
  }

  /**
   * All records as they are now, shaped like a query's result. Ask again before
   * publishing anything: a file may have been hidden since the last time.
   * Only `save` (a run with --apply) writes the copy back.
   */
  async load({ save = false } = {}) {
    if (!this.rows && !this.full) await this._restore();
    let changed = this.rows && Date.now() - this.fullAt < FULL_EVERY ? await this._catchUp() : null;
    if (changed == null) { await this._readAll(); changed = this.rows.size; }
    if (save && changed) await this.r2.put(KEY, pack(this));
    const col = this.db.collection(COLLECTION);
    const docs = [...this.rows].map(([id, data]) => ({ id, get ref() { return col.doc(id); }, data: () => data }));
    return { size: docs.length, docs };
  }

  /** A record this run deleted, which would otherwise cost a full read. */
  forget(id) { this.rows?.delete(id); }

  async _restore() {
    try {
      const body = await this.r2.get(KEY);
      if (body) Object.assign(this, unpack(body));
    } catch (e) { this.log(`⚠️  Saved file records unusable: ${e.message}`); }
  }

  /** How many records changed, or null when the copy can't be brought up to date. */
  async _catchUp() {
    const col = this.db.collection(COLLECTION);
    // A minute over, in case a write was still landing at the last load.
    const since = Timestamp.fromMillis(this.asOf.toMillis() - 60_000);
    // One moment for all three, or a write in between looks like a lost record.
    const [news, all, hidden] = await this.db.runTransaction((tx) => Promise.all([
      tx.get(col.where('updatedAt', '>=', since)),
      tx.get(col.count()),
      tx.get(col.where('duplicateOf', '==', 'private').count()),
    ]), { readOnly: true });
    let added = false, changed = 0;
    for (const d of news.docs) {
      const data = d.data(), old = this.rows.get(d.id);
      if (old?.updatedAt?.isEqual(data.updatedAt)) continue;
      added ||= !old;
      changed++;
      this.rows.set(d.id, data);
    }
    const isHidden = [...this.rows.values()].filter((d) => d.duplicateOf === 'private').length;
    if (this.rows.size !== all.data().count || isHidden !== hidden.data().count) {
      this.log(`Saved file records are off (${this.rows.size} of ${all.data().count}, ${isHidden} of ${hidden.data().count} hidden): reading all of them`);
      return null;
    }
    // In id order, as a query gives them, or every course file would look changed.
    if (added) this.rows = new Map([...this.rows].sort(([a], [b]) => (a < b ? -1 : 1)));
    this.asOf = news.readTime;
    this.log(`File records: ${this.rows.size} saved, ${changed} changed since`);
    return changed;
  }

  async _readAll() {
    const snap = await this.db.collection(COLLECTION).get();
    this.rows = new Map(snap.docs.map((d) => [d.id, d.data()]));
    this.asOf = snap.readTime;
    this.fullAt = Date.now();
    this.full = false;
    this.log(`File records: read all ${this.rows.size}`);
  }
}

module.exports = { FileRecords, stamped, KEY };

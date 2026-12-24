// Decides which course a drive file belongs to, from its drive name and path.
// Pure (no Firestore, no network), so the crawl, `rescore` and the offline
// evaluation all run exactly the same rules.
//
// The most trusted signal anywhere in the path wins:
//   pin     an admin pinned this folder (the deepest pinned prefix)
//   code    a course code in a folder or file name ("CS F211", "csf211", "BIOF 213")
//   phrase  a course name: master title, Firestore alias, nicknames.json entry,
//           title initials, or a name the corpus pairs with a code ("CS F211 -
//           Data Structures and Algorithms" teaches that name for CS F211)
//           Short forms mean what the drive's branch means: "CN" in an ECE drive
//           is COMMUNICATION NETWORKS, and "F244 MnI" in a Maths one MATH F244
//   context a short form ("PE", "VnC", "Micro bio") that abbreviates exactly one
//           course among those the path allows: the CDCs of a semester folder
//           ("3-2", "2nd year"), or every DEL/HUEL under a "DELs"/"HUELs" folder
//   drive   the drive's pinned courseCode, else a code or phrase in the drive name;
//           for a one-course drive this beats a phrase in a file name
// Within a tier the shallowest folder that names exactly one course wins.
// learn() drops any phrase that names the wrong course in folders carrying a
// code. There is no fuzzy matching: it was right 45–60% of the time.
// Short forms in a file's own name ("DSA-L24.pdf") are right only 7 times in 10, so
// they come back as `guess`, for review, and never file anything.
// Names mean the 2026 batch's new codes ("M2" is MATH U102) where the path or drive
// says it is theirs; see renumbered.json. Printed codes and pins are never changed.
// `node acad-drive-master.js eval-matcher` measures any change to these rules.

const crypto = require('crypto');
const RENUMBERED = require('./renumbered.json'); // batch -> { old code: new code }
const OLD_CODE = Object.fromEntries(Object.values(RENUMBERED).flatMap(m => Object.entries(m).map(([a, b]) => [b, a])));

// Old and new codes ("BIO C321"), any spacing or case: dept, series letter,
// number. "+" and "." too: OPAC file names are URL-encoded ("CHE+C431+-+TEST").
const CODE_RE = /(?<![A-Z])([A-Z]{2,5})[\s_.+-]*([A-Z])[\s_.+-]*(\d{3,4})(?!\d)/g;

// CMS exports run cross-listed codes together: "ECEEEEINSTR F243", "CS F376377",
// "BIO F37677". Counts only if the letters split into departments with that course.
const GLUED_RE = /(?<![A-Z])([A-Z]{2,20})[\s_.+-]*([A-Z])[\s_.+-]*(\d{3})(\d{2,3})?(?!\d)/g;

// "PHY LAB F110", but not "Phy & Chem LAB F110", which holds two labs.
const LAB_RE = /(?<![A-Z]|&\s*)([A-Z]{2,5})\s+LAB\s+([FG])\s?(\d{3})(?!\d)/g;

// Connectives, dropped on both sides so "Data Structures and Algorithms"
// meets "DATA STRUCTURES & ALGO" and "Discrete Structures in CS" meets "...FOR...".
const STOP = new Set(['A', 'AN', 'AND', 'THE', 'OF', 'IN', 'FOR', 'TO', 'ON', 'WITH', 'BY']);

// Words that say what a file is or when it is from, never which course.
const NOISE = new Set(`
  ALL FROM SEM SEMESTER YEAR YR BATCH FIRST SECOND THIRD FOURTH EVEN ODD SUMMER TERM
  MIDSEM MIDTERM MID ENDSEM END COMPRE COMPREHENSIVE QUIZ QUIZZE QZ TEST EXAM
  PYQ QP QUESTION PAPER SOLUTION SOLN SOL ANSWER ANS KEY MSE ESE
  SLIDE PPT LECTURE LEC NOTE HANDWRITTEN HANDOUT BOOK TEXTBOOK TB RB REFERENCE REF
  LAB LABSHEET TUTORIAL TUT ASSIGNMENT HW HOMEWORK PRACTICE SHEET WORKSHEET
  RESOURCE MATERIAL STUFF MISC OTHER EXTRA IMPORTANT FINAL OLD NEW COPY
  DRIVE ACAD ACADEMIC FOLDER FILE PDF DOC DOCX ZIP
  CMS LMS MOODLE RIP EVAL EVALUATION GRADING GRADE STAT
  COURSE CDC ELECTIVE DEL HUEL OPEL MINOR MAJOR
  PRE POST PART UNIT CHAPTER CH MODULE WEEK
`.trim().split(/\s+/));

// Title initials that are everyday words: "WhatsApp Image", "Rich Dad, Poor Dad", "Top 12".
const EVERYDAY = new Set(`
  ACE ADS AID AIM APE APP APT CAMP CONE DAD DOB ERA FACT GIT ICE LAP MAD MISS ORE PAD PAN
  PILOT RAM RASP SPAM SPAT TAP TEA TED TIC TIE TOP
`.trim().split(/\s+/));

const ROMAN = ['', 'I', 'II', 'III', 'IV', 'V'];
// Abbreviations that break prefix matching ("ENGG" does not start "ENGINEERING").
const SPELL_OUT = { ENGG: 'ENGINEERING', MGMT: 'MANAGEMENT', MGT: 'MANAGEMENT' };
const MAX_PHRASE = 10;
const MIN_BAD = 3;          // a phrase must mislead in this many folders to be dropped
const MIN_PRECISION = 0.5;  // ...and be wrong at least as often as right

// Upper-cased words, camelCase and "DSAmidsem" split, plurals folded, so a
// master title and a folder name meet in the same form.
function words(text) {
  return text
    .replace(/\d(st|nd|rd|th)[\s_]*(ed|edn|edition)(?![a-z])/gi, ' ') // "2nd Ed" is not Electronic Devices
    .replace(/([a-z]{2,})([A-Z])/g, '$1 $2') // "LogicIn": yes; "DiSCo", "PoE": no
    .replace(/([A-Z]{2,})([a-z]{3,})/g, '$1 $2')
    .replace(/(\d)([A-Z][a-z]{2,})/g, '$1 $2') // "M3DiffEquations"
    .toUpperCase()
    .split(/[^A-Z0-9]+/)
    .filter(w => w && !STOP.has(w))
    .map(w => SPELL_OUT[w] || w)
    .map(w => (w.length > 3 && w.endsWith('S') && !w.endsWith('SS') ? w.slice(0, -1) : w));
}

// Master titles are cut to fit a column ("DISCR STRUC FOR COMP SCI"), and
// students abbreviate too, so a word matches another it starts, from 3 letters.
// Only inside multi-word phrases: one-word prefixes ("COMP") match anything.
function prefixes(word) {
  const out = [];
  for (let p = 3; p < word.length; p++) out.push(word.slice(0, p));
  return out;
}

// "3-2", "2 - 1", but not the "24-25" of a session or the "2-2" inside "2-21".
const SEM_RE = /(?<![\d-])([1-4])\s*-\s*([12])(?![\d-])/g;
const YEAR_RE = /\b([1-4])(?:ST|ND|RD|TH)\s*YEAR\b|\bYEAR\s*([1-4])\b/g;
// "F244 MnI" in a Maths drive is MATH F244.
// First word only: "POE F211" there is not MATH F211.
const BARE_RE = /^\W*([FG])\s?(\d{3})(?!\d|\s?[FG]\d)/g;
// "CN 25-26", "M3[2025-26Sem1]": when a folder is from, not what it is.
const SESSION_RE = /\[[^\]]*\]|\([^)]*\)|\b(20)?\d\d\s*-\s*(20)?\d\d\b|\b20\d\d\b/g;

// Words that say whose drive or folder it is: branch codes, then departments.
// Phoenix is the electrical branches' association.
const ELECTRICAL = [['A3', 'AA', 'A8'], ['EEE', 'ECE', 'INSTR']];
const BRANCH_WORDS = {
  MECH: [['A4'], ['ME']], MECHANICAL: [['A4'], ['ME']], CIVIL: [['A2'], ['CE']], PHARMA: [['A5'], ['PHA']],
  EEE: [['A3'], ['EEE']], ECE: [['AA'], ['ECE']], ENI: [['A8'], ['INSTR']], INSTR: [['A8'], ['INSTR']],
  PHOENIX: ELECTRICAL, PHENIX: ELECTRICAL, CS: [['A7'], ['CS']], CSE: [['A7'], ['CS']],
  CHEMICAL: [['A1'], ['CHE']], BIO: [['B1'], ['BIO']], BIOLOGY: [['B1'], ['BIO']], CHEM: [['B2'], ['CHEM']], CHEMISTRY: [['B2'], ['CHEM']],
  ECO: [['B3'], ['ECON']], ECON: [['B3'], ['ECON']], ECONOMIC: [['B3'], ['ECON']],
  MATH: [['B4'], ['MATH']], PHYSIC: [['B5'], ['PHY']], PHY: [['B5'], ['PHY']],
};

// "2026-27", "26-27", "26 batch", "batch of 2026". Never a bare "2026": in January that is still 2025-26.
const BATCH_RE = /(?<![A-Z\d])(?:20)?(\d\d)\s*-\s*(?:20)?(\d\d)(?!\d)|(?<!\d)(?:20)?(\d\d)\s*BATCH|BATCH\s*(?:OF\s*)?(?:20)?(\d\d)(?!\d)/g;
// Sources too weak to file something by its own name.
const WEAK = new Set(['nickname', 'initials', 'alias']);

const POOL_RE = /\b(DEL|HUEL)S?\b/g;

// Whether `short` abbreviates `title`: split into one piece per title word, each
// piece a subsequence of its word that starts with the word's first letter
// ("VIBRN" of VIBRATIONS, "MICROBIO" of MICROBIOLOGY). Connectives may be
// skipped, and AND may be written "N" ("VnC"). A trailing numeral must match
// the title's ("IOC 2" / INORGANIC CHEMISTRY II).
function abbreviates(short, title) {
  let s = short.toUpperCase().replace(/&/g, ' AND ').split(/[^A-Z0-9]+/)
    .filter(w => w && !NOISE.has(w) && !NOISE.has(w.replace(/S$/, '')));
  let t = title.toUpperCase().replace(/&/g, ' AND ').split(/[^A-Z0-9]+/).filter(Boolean);
  const num = w => Math.max(ROMAN.indexOf(w), /^\d$/.test(w) ? +w : 0);
  const glued = /^([A-Z]+)(\d)$/.exec(s[s.length - 1] || '');
  if (glued) s = [...s.slice(0, -1), glued[1], glued[2]];
  const sn = s.length > 1 ? num(s[s.length - 1]) : 0;
  const tn = t.length > 1 ? num(t[t.length - 1]) : 0;
  if (sn !== tn) return false;
  if (sn) { s = s.slice(0, -1); t = t.slice(0, -1); }
  if (t[0] === 'INTRO' || t[0] === 'INTRODUCTION') t = t.slice(t[1] === 'TO' ? 2 : 1);
  const a = s.join('');
  if (a.length < 2 || /\d/.test(a) || !t.length) return false;
  // Two letters scattered through one word ("OA" in OPTIMIZATION) is chance.
  if (t.length === 1 && a.length < 3 && !t[0].startsWith(a)) return false;
  const sub = (p, w) => { let k = 0; for (const ch of w) if (ch === p[k]) k++; return k === p.length; };
  const memo = new Map();
  const go = (i, j) => { // a[i..] against t[j..]
    if (j === t.length) return i === a.length;
    const key = i * 64 + j;
    if (memo.has(key)) return memo.get(key);
    let ok = false;
    if (STOP.has(t[j])) ok = go(i, j + 1) || (t[j] === 'AND' && a[i] === 'N' && go(i + 1, j + 1));
    for (let k = i + 1; !ok && k <= a.length; k++) {
      ok = a[i] === t[j][0] && sub(a.slice(i, k), t[j]) && go(k, j + 1);
    }
    memo.set(key, ok);
    return ok;
  };
  return go(0, 0);
}

// "ecology" for ECOLOGY & ENVIRONMENTAL SCI: safe only within one branch.
function startsTitle(short, title) {
  const s = words(short).filter(w => !NOISE.has(w));
  const t = words(title);
  return s.join('').length >= 5 && s.length < t.length && s.every((w, i) => w === t[i]);
}

class CourseMatcher {
  // bulletin: [[title, code]] from the Bulletin's course descriptions.
  // branches: reference/branches/data docs ({ cdcs: { "3-2": [...] }, dels, huels }).
  constructor({ courses, duplicates = {}, aliases = {}, nicknames = {}, bulletin = [], branches = [] }) {
    // The courses a semester folder or a DELs/HUELs folder can hold, across
    // every branch: the path rarely says which branch, and one more branch's
    // CDCs only makes a short form less likely to be unique, never wrong.
    this.inSem = new Map();
    this.inPool = { DEL: new Set(), HUEL: new Set() };
    this.branches = new Map(branches.map(b => [b.branch_code, b]));
    for (const b of branches) {
      for (const [sem, list] of Object.entries(b.cdcs || {})) {
        if (!this.inSem.has(sem)) this.inSem.set(sem, new Set());
        for (const e of list) for (const c of e.split('|')) this.inSem.get(sem).add(c.trim());
      }
      for (const c of b.dels || []) this.inPool.DEL.add(c);
      for (const c of b.huels || []) this.inPool.HUEL.add(c);
    }
    this.duplicates = duplicates;
    this.titles = new Map();          // code -> title
    this.codes = new Map();           // "CSF211" -> "CS F211"
    this.phrases = new Map();         // "DATA STRUCTURE ALGO" -> { codes:Set, source }
    this.contextual = new Map();      // ambiguous nickname -> [{ course, context }]
    this.prior = new Map();           // code -> folders whose name carries that code
    this.batchOf = new Map();         // drive -> the batch whose new codes its folders print
    this.dropped = [];                // phrases learn() found misleading (see learn())
    this.listing = new Map();         // code -> "F303|COMPUTER NETWORK" (see same())
    // A current department's name ("BIO", "ECON") alone is never a course.
    // Retired ones ("TOC", "ES") are left alone: students use those as names.
    this.depts = new Set(courses.map(c => c.code.trim().toUpperCase())
      .filter(c => /^\S+ [FG]/.test(c)).map(c => c.split(/\s+/)[0]));
    for (const { code, name } of courses) {
      const c = code.trim().toUpperCase();
      this.codes.set(c.replace(/\s+/g, ''), c);
      this.titles.set(c, name);
      this.listing.set(c, `${c.split(/\s+/)[1]}|${words(name).join(' ')}`);
      this._addPhrase(name, c, 'title');
    }
    // Real cross-listings span at most four departments (CS/ECE/EEE/INSTR
    // F241). "DESIGN PROJECT" F376 under 23 is a per-department course.
    const size = new Map();
    for (const l of this.listing.values()) size.set(l, (size.get(l) || 0) + 1);
    for (const [c, l] of this.listing) if (size.get(l) > 4) this.listing.delete(c);
    for (const [alias, codes] of Object.entries(aliases)) {
      for (const c of codes) this._addPhrase(alias, c.toUpperCase(), 'alias');
    }
    for (const [nick, value] of Object.entries(nicknames)) {
      if (typeof value === 'string') this._addPhrase(nick, value.toUpperCase(), 'nickname');
      else for (const key of this._variants(nick)) this.contextual.set(key, value);
    }
    // Initials ("DBS", "SAPM", "POE"), with and without the connectives.
    // learn() drops the ones that mislead; _pick settles collisions.
    for (const { code, name } of courses) {
      const all = name.toUpperCase().split(/[^A-Z0-9]+/).filter(Boolean);
      // A numbered course keeps its numeral: "PC-IV", "OC1", "SP 2". The
      // numeral makes two letters specific enough, unless they spell a
      // department: "CS 2-2" is second year, not CASE STUDIES II.
      const n = Math.max(ROMAN.indexOf(all[all.length - 1]), +all[all.length - 1] || 0);
      const ini = all.slice(0, -1).filter(w => !STOP.has(w)).map(w => w[0]).join('');
      if (all.length >= 3 && n > 0 && n < ROMAN.length && /^\S+ [FG]/.test(code.trim()) && !this.depts.has(ini)) {
        for (const key of [`${ini} ${n}`, `${ini} ${ROMAN[n]}`, `${ini}${n}`]) {
          if (!this.phrases.has(key)) this._addPhrase(key, code.trim().toUpperCase(), 'initials');
        }
      }
      for (const ws of [all, all.filter(w => !STOP.has(w))]) {
        const key = ws.map(w => w[0]).join('');
        if (key.length < 3 || (this.phrases.has(key) && this.phrases.get(key).source !== 'initials')) continue;
        if (this.contextual.has(key) || EVERYDAY.has(key)) continue;
        this._addPhrase(key, code.trim().toUpperCase(), 'initials');
      }
    }
    // Full Bulletin titles, where courses_master cuts them short. The parse
    // behind them swapped some rows (ECON F313/F344), so a Bulletin title is
    // used only if it agrees with the master title for the same code, and
    // only as a new name: merged into existing ones it lowered accuracy.
    // Words agree if one starts the other or they share a 5-letter stem
    // (BIOLOGICAL / BIOLOGY); 1–2 letter master words ("I C") are skipped.
    const alike = (x, w) => x === w || (Math.min(x.length, w.length) >= 3 && (x.startsWith(w) || w.startsWith(x)))
      || (x.length >= 5 && w.length >= 5 && x.slice(0, 5) === w.slice(0, 5));
    const agree = (short, full) => {
      const f = words(full);
      const s = words(short).filter(w => w.length > 2);
      return s.filter(w => f.some(x => alike(x, w))).length >= Math.ceil(s.length * 2 / 3);
    };
    this.fullTitles = new Map(); // code -> agreeing Bulletin title, for abbreviates()
    for (const [title, code] of bulletin) {
      const key = words(title).join(' ');
      if (!this.titles.has(code) || !agree(this.titles.get(code), title)) continue;
      this.fullTitles.set(code, title);
      if (!this.phrases.has(key) && !this.contextual.has(key)) this._addPhrase(title, code, 'bulletin');
    }
  }

  // "M3" is also written "M 3" and "M III"; "ORGANIC CHEMISTRY III" also "... 3".
  _variants(text) {
    const w = words(text);
    const out = [w.join(' ')];
    const last = w[w.length - 1] || '';
    const head = w.slice(0, -1);
    const glued = /^([A-Z]+)(\d)$/.exec(last);
    if (glued) {
      out.push([...head, glued[1], glued[2]].join(' '));
      if (ROMAN[glued[2]]) out.push([...head, glued[1], ROMAN[glued[2]]].join(' '));
    }
    if (head.length && ROMAN.indexOf(last) > 0) out.push([...head, ROMAN.indexOf(last)].join(' '));
    if (head.length && ROMAN[+last]) out.push([...head, ROMAN[+last]].join(' '));
    return out.filter(k => k.length >= 2);
  }

  _addPhrase(text, code, source) {
    const keys = this._variants(text);
    // Students drop it: "Topology" for INTRODUCTION TO TOPOLOGY.
    const intro = /^INTRO(DUCTION)? (\S{4,}.*)$/.exec(keys[0]);
    if (source === 'title' && intro) keys.push(...this._variants(intro[2]));
    const curated = source === 'alias' || source === 'nickname';
    for (const key of keys) {
      // A one-word exam or resource label ("MSE", "LAB") is never a course
      // name, nor, unless a person said so, a department's.
      if (!key.includes(' ') && (NOISE.has(key) || (!curated && this.depts.has(key)))) continue;
      // A nickname replaces a title or alias of the same words, so learn() keeps it.
      const old = this.phrases.get(key);
      const entry = old && (source !== 'nickname' || old.source === source) ? old : { codes: new Set(), source };
      entry.codes.add(code);
      this.phrases.set(key, entry);
    }
    this._trie = null;
  }

  // Cross-listed: in duplicate_courses, or the same number and title under
  // another department (CS F303 / IS F303), which is how BITS cross-lists.
  same(a, b) {
    return a === b || !!this.duplicates[a]?.includes(b) || !!this.duplicates[b]?.includes(a)
      || (this.listing.has(a) && this.listing.get(a) === this.listing.get(b));
  }

  // Distinct courses among codes: cross-listed codes count once.
  _distinct(codes) {
    const out = [];
    for (const c of codes) if (!out.some(o => this.same(o, c))) out.push(c);
    return out;
  }

  expand(codes) {
    const out = new Set(codes);
    for (const c of codes) {
      for (const d of this.duplicates[c] || []) out.add(d);
      const l = this.listing.get(c);
      if (l) for (const [d, ld] of this.listing) if (ld === l) out.add(d);
    }
    return [...out];
  }

  codesIn(text) {
    return [...new Set(this._codeSpans(text).flatMap(s => s.codes))];
  }

  // [{ codes, index, length }] for each code written in the text.
  _codeSpans(text) {
    const up = text.toUpperCase();
    const spans = [];
    for (const m of [...up.matchAll(CODE_RE), ...up.matchAll(LAB_RE)]) {
      const code = this.codes.get(m[1] + m[2] + m[3]);
      if (code) spans.push({ codes: [code], index: m.index, length: m[0].length });
    }
    for (const m of up.matchAll(GLUED_RE)) {
      if (spans.some(s => s.index === m.index)) continue;
      const codes = this._unglue(m[1], m[2], m[3], m[4]);
      if (codes) spans.push({ codes, index: m.index, length: m[0].length });
    }
    return spans.sort((a, b) => a.index - b.index);
  }

  _unglue(letters, series, num, tail) {
    const nums = [num];
    if (tail) {
      const next = tail.length === 3 ? tail : num[0] + tail;
      if (+next !== +num + 1) return null;
      nums.push(next);
    }
    const split = (rest) => {
      if (!rest) return [];
      for (let n = Math.min(5, rest.length); n >= 2; n--) {
        const codes = nums.map(x => this.codes.get(rest.slice(0, n) + series + x)).filter(Boolean);
        const more = codes.length ? split(rest.slice(n)) : null;
        if (more) return [...codes, ...more];
      }
      return null;
    };
    return split(letters);
  }

  // Blanks real codes, keeping case so camelCase still splits.
  stripCodes(text) {
    const out = [...text];
    for (const s of this._codeSpans(text)) out.fill(' ', s.index, s.index + s.length);
    return out.join('');
  }

  // Word trie over every phrase. Each node also indexes its children by
  // prefix, so "ADV" finds ADVANCED and "MICROPROCESSOR" finds MICROPROC.
  _buildTrie() {
    const node = () => ({ next: new Map(), pre: new Map(), keys: [] });
    const root = node();
    for (const key of [...this.phrases.keys(), ...this.contextual.keys()]) {
      let n = root;
      for (const w of key.split(' ')) {
        if (!n.next.has(w)) {
          n.next.set(w, node());
          for (const p of prefixes(w)) n.pre.set(p, [...(n.pre.get(p) || []), w]);
        }
        n = n.next.get(w);
      }
      if (!n.keys.includes(key)) n.keys.push(key);
    }
    this._trie = root;
    this._spans = new Map();
  }

  // The longest phrase starting at w[i]: { len, keys }. Exact words beat
  // prefix matches of the same length; equal matches are all returned.
  _longest(w, i) {
    let best = null;
    const stack = [[this._trie, i, 0]];
    while (stack.length) {
      const [n, j, loose] = stack.pop();
      const len = j - i;
      if (n.keys.length && len && !(loose && len < 2)) {
        if (!best || len > best.len || (len === best.len && loose < best.loose)) best = { len, loose, keys: [...n.keys] };
        else if (len === best.len && loose === best.loose) best.keys.push(...n.keys.filter(k => !best.keys.includes(k)));
      }
      if (j >= w.length || len >= MAX_PHRASE) continue;
      const t = w[j];
      if (n.next.has(t)) stack.push([n.next.get(t), j + 1, loose]);
      for (const k of n.pre.get(t) || []) stack.push([n.next.get(k), j + 1, loose + 1]);
      for (const p of prefixes(t)) if (n.next.has(p)) stack.push([n.next.get(p), j + 1, loose + 1]);
    }
    return best;
  }

  // [{ len, keys }] for one segment, longest first, left to right. Cached:
  // the same folder names repeat across thousands of files.
  _phraseSpans(text) {
    if (!this._trie) this._buildTrie();
    if (this._spans.has(text)) return this._spans.get(text);
    const w = words(text);
    const spans = [];
    for (let i = 0; i < w.length;) {
      const best = this._longest(w, i);
      if (best) { spans.push(best); i += best.len; } else i++;
    }
    this._spans.set(text, spans);
    return spans;
  }

  _codesOf(key, context) {
    if (this.contextual.has(key)) return [this._resolveContext(this.contextual.get(key), context)];
    return [...this.phrases.get(key).codes];
  }

  phrasesIn(text, context = [], { initials = true } = {}) {
    const hits = [];
    for (let { keys, loose } of this._phraseSpans(text)) {
      // Shared initials are coincidence ("RIP"), not one course renumbered.
      keys = keys.filter(k => this.phrases.get(k)?.source !== 'initials'
        || (initials && this._distinct([...this.phrases.get(k).codes]).length === 1));
      if (!keys.length) continue;
      let codes = keys.flatMap(k => this._codesOf(k, context));
      // Students abbreviate courses they take now: a prefix match ("Phy &
      // Chem" for PHYSICAL CHEMISTRY) never lands on a retired code.
      if (loose) codes = codes.filter(c => /^\S+ [FG]/.test(c));
      codes = this._pick(codes);
      if (!codes.length) continue;
      const source = this.contextual.has(keys[0]) ? 'nickname' : this.phrases.get(keys[0]).source;
      // Drive names are sentences: "GENOMICS, BIO PROCESS" is not "gen bio".
      if (loose && !initials && source === 'nickname') continue;
      hits.push({ keys, codes, source, exact: !loose && (source === 'title' || source === 'bulletin') });
    }
    return hits;
  }

  // One title shared by several courses ("ELECTRICAL SCIENCES" is EEE F111 and
  // EEE U111): current F/G codes over retired C-series and off-campus ones
  // (OPAC's old paper folders inflate their counts), then the one the drives
  // actually use, if it clearly dominates.
  _pick(codes) {
    const isCurrent = c => /^\S+ [FG]/.test(c);
    // Current first, so a cross-listed pair is represented by its current code.
    let distinct = this._distinct([...codes].sort((a, b) => isCurrent(b) - isCurrent(a)));
    const current = distinct.filter(isCurrent);
    if (current.length) distinct = current;
    if (distinct.length === 1) return distinct;
    const score = c => this.prior.get(c) || 0;
    distinct.sort((a, b) => score(b) - score(a));
    const total = distinct.reduce((s, c) => s + score(c), 0);
    return total > 0 && score(distinct[0]) >= 0.8 * total ? [distinct[0]] : [];
  }

  // context is [folder path, drive name]: "Mech Drive/Finance Minor/FM" is finance.
  _resolveContext(options, [near = '', far = ''] = []) {
    const hitsIn = (opt, text) => {
      const ctx = ` ${words(text).join(' ')} `;
      return (opt.context || []).filter(h => ctx.includes(` ${words(h).join(' ')} `)).length;
    };
    const ranked = options.map(opt => [opt, hitsIn(opt, near), hitsIn(opt, far)])
      .sort((a, b) => b[1] - a[1] || b[2] - a[2]);
    return ranked[0][0].course.toUpperCase();
  }

  // { codes, tier, via } for one folder or file name, or null.
  segment(text, context = [], opts = {}) {
    const codes = this.codesIn(text);
    if (codes.length) return { codes, tier: 'code', via: '' };
    const hits = this.phrasesIn(text, context, opts);
    if (!hits.length) return null;
    return {
      codes: this._distinct(hits.flatMap(h => h.codes)),
      tier: 'phrase',
      via: hits.map(h => `${h.source}:${h.keys[0]}`).join(', '),
      exact: hits.some(h => h.exact),
      source: hits.length === 1 ? hits[0].source : 'several names',
      weak: hits.every(h => WEAK.has(h.source)),
    };
  }

  _sems(up) {
    const sems = [...up.matchAll(SEM_RE)].map(m => `${m[1]}-${m[2]}`);
    for (const m of up.matchAll(YEAR_RE)) sems.push(`${m[1] || m[2]}-1`, `${m[1] || m[2]}-2`);
    return sems;
  }

  // The courses a path's folders allow: CDCs of each semester it names, and
  // every DEL/HUEL if a folder says so. Empty when the path says neither.
  allowedBy(text) {
    const up = text.toUpperCase();
    const out = new Set();
    for (const s of this._sems(up)) for (const c of this.inSem.get(s) || []) out.add(c);
    for (const m of up.matchAll(POOL_RE)) for (const c of this.inPool[m[1]]) out.add(c);
    return out;
  }

  // The branches the nearest folder, else the drive, names: { codes, depts }.
  branchOf(driveName, folders) {
    for (const text of [...folders].reverse().concat(driveName)) {
      const hits = words(this.stripCodes(text)).map(w => BRANCH_WORDS[w]).filter(Boolean);
      if (hits.length) return { codes: [...new Set(hits.flatMap(h => h[0]))], depts: [...new Set(hits.flatMap(h => h[1]))] };
    }
    return null;
  }

  // A folder read as its branch's students mean it: "CN" in an ECE drive is
  // COMMUNICATION NETWORKS. The semester's courses first, then the branch's.
  byBranch(text, branch, above) {
    const up = above.toUpperCase();
    text = text.replace(SESSION_RE, ' ');
    if (/\b(HUELS?|MINORS?)\b/.test(up) || this.depts.has(words(text).join(' '))) return null;
    const own = branch.codes.map(b => this.branches.get(b)).filter(Boolean);
    const list = (entries) => new Set(entries.flatMap(e => e.split('|').map(c => c.trim())));
    // Folders only: "ENI+DELS" is a drive with both.
    if (/\bDELS?\b/.test(up.slice(up.indexOf('/') + 1))) return this.byContext(text, list(own.flatMap(b => b.dels || [])));
    // First-year folders are every branch's; the shared rules know those courses.
    const folders = this._sems(up.slice(up.indexOf('/') + 1));
    const sems = folders.length ? folders : this._sems(up);
    if (sems.length && sems.every(s => s[0] === '1')) return null;
    return this.byContext(text, list(own.flatMap(b => sems.flatMap(s => b.cdcs?.[s] || []))), true)
      || this.byContext(text, list(own.flatMap(b => Object.entries(b.cdcs || {}).filter(([s]) => s[0] !== '1').flatMap(([, l]) => l))), true);
  }

  // The one allowed course `text` abbreviates, or null.
  byContext(text, allowed, leading = false) {
    if (!allowed.size || this.codesIn(text).length) return null;
    const hits = [...allowed].filter(c => this.titles.has(c)
      && (abbreviates(text, this.titles.get(c)) || (this.fullTitles.has(c) && abbreviates(text, this.fullTitles.get(c)))
        || (leading && startsTitle(text, this.titles.get(c)))));
    const codes = this._distinct(hits);
    return codes.length === 1 ? codes : null;
  }

  // pins: { "<path prefix>": "CODE" } set by an admin. driveCode: the
  // source's courseCode, used only when the path itself says nothing.
  // Returns { codes, tier, via, rule, guess? }; codes is [] when nothing decides.
  match(driveName, filePath, opts = {}) {
    const { at = 0, ...r } = this._match(driveName, filePath, opts);
    const segs = [driveName || '', ...(filePath || '').split('/').filter(Boolean)];
    // Branch charts already list new codes, so a semester folder's "ES" starts from the old one.
    if (r.tier === 'context') r.codes = r.codes.map(c => OLD_CODE[c] || c);
    const recode = (codes, i) => this._recode(codes, segs.slice(0, i + 1));
    if (['phrase', 'context'].includes(r.tier) || (r.tier === 'drive' && r.via !== 'drive pin')) {
      if (this.codesIn(r.via).length === 0) r.codes = recode(r.codes, at);
    }
    if (r.guess) r.guess.codes = recode(r.guess.codes, segs.length - 1);
    return r;
  }

  // A renumbered course's new code, if the nearest folder with a year, else the drive, is
  // of a batch that takes it. Higher years ("2-1") keep the old one.
  _recode(codes, segs) {
    const sems = this._sems(segs.join('/').toUpperCase());
    if (sems.length && !sems.some(s => s[0] === '1')) return codes;
    let year = null;
    for (const s of [...segs].reverse()) {
      const years = [...s.toUpperCase().matchAll(BATCH_RE)]
        .filter(m => !m[1] || +m[2] === +m[1] + 1).map(m => 2000 + +(m[1] || m[3] || m[4]));
      if (years.length) { year = Math.max(...years); break; }
    }
    year ??= this.batchOf.get(segs[0]) ?? 0;
    const map = Object.assign({}, ...Object.keys(RENUMBERED).filter(b => +b <= year).map(b => RENUMBERED[b]));
    return codes.map(c => (this.titles.has(map[c]) ? map[c] : c));
  }

  _match(driveName, filePath, { driveCode = null, pins = {} } = {}) {
    const segs = (filePath || '').split('/').filter(Boolean);
    for (let i = segs.length; i >= 1; i--) {
      const prefix = segs.slice(0, i).join('/');
      if (pins[prefix]) return { codes: [pins[prefix]], tier: 'pin', via: prefix, rule: 'pin' };
    }
    const found = segs.map((s, i) => this.segment(s, [segs.slice(0, i + 1).join(' '), driveName]));
    const last = segs.length - 1;
    // Given to one course: only a folder's own code or full name says otherwise.
    const oneCourse = driveCode || this._distinct(this.codesIn(driveName)).length === 1;
    for (let i = 0; i < last; i++) {
      if (found[i]?.tier === 'code') continue;
      const above = segs.slice(0, i);
      const branch = this.branchOf(driveName, above);
      if (!branch) continue;
      const bare = this._distinct([...segs[i].toUpperCase().matchAll(BARE_RE)]
        .flatMap(m => branch.depts.map(d => this.codes.get(d + m[1] + m[2])).filter(Boolean)));
      if (bare.length === 1) { found[i] = { codes: bare, tier: 'code', via: '', source: 'bare number' }; continue; }
      // A course's full name still wins; a short form or part of a name doesn't.
      if (oneCourse || found[i]?.exact) continue;
      const codes = this.byBranch(segs[i], branch, `${driveName}/${above.join('/')}`);
      if (codes) found[i] = { codes, tier: 'phrase', via: 'branch', source: 'branch' };
    }
    if (oneCourse && found[last]?.tier === 'phrase') found[last] = null;
    // Two learned letters in a file name are chance ("TD Learning" is not thermodynamics).
    if (/^learned:\w\w$/.test(found[last]?.via || '')) found[last] = null;
    let guess = null;
    if (found[last]?.tier === 'phrase' && found[last].weak) {
      if (found[last].codes.length === 1) guess = { codes: found[last].codes, via: `${segs[last]} (${found[last].via})` };
      found[last] = null;
    }
    for (const tier of ['code', 'phrase']) {
      // A course folder holds topic folders ("Graph Theory") far more often
      // than the reverse, so the shallowest one-course folder wins. A folder
      // naming several courses decides only if nothing deeper names one.
      const at = found.map((r, i) => (r?.tier === tier ? {
        codes: r.codes, tier, via: `${segs[i]}${r.via ? ` (${r.via})` : ''}`, rule: `${i === last ? 'file' : 'folder'}: ${r.source || tier}`, at: i + 1,
      } : null));
      const single = at.find(r => r && r.codes.length === 1);
      if (single) return single;
      if (tier === 'code' && at.some(Boolean)) return at.find(Boolean);
    }
    // Folders only: file names ("L13CALF.pdf") abbreviate too much by chance.
    for (let i = 0; i < segs.length - 1; i++) {
      const codes = this.byContext(segs[i], this.allowedBy(`${driveName}/${segs.slice(0, i).join('/')}`));
      if (codes) return { codes, tier: 'context', via: segs[i], rule: 'folder: context', at: i + 1, guess };
    }
    if (driveCode) return { codes: [driveCode], tier: 'drive', via: 'drive pin', rule: 'drive pin' };
    // Drive names are free text ("…Acad Drive MANOJ ESS"): initials there are noise.
    const r = this.segment(driveName, [filePath, driveName], { initials: false });
    if (r && (r.tier === 'code' || r.codes.length === 1)) {
      return { codes: r.codes, tier: 'drive', via: `${driveName}${r.via ? ` (${r.via})` : ''}`, rule: `drive: ${r.source || 'code'}`, guess };
    }
    return { codes: [], tier: null, via: null, rule: null, guess };
  }

  // Learns from the corpus itself. Every folder whose name carries exactly
  // one code teaches the rest of its name as a phrase for that course (kept
  // only if every such folder agrees, and never over a curated alias or
  // nickname) and counts towards that course's prior. Then every phrase is
  // graded on the paths that also carry a code, and one that names some
  // other course there ("LABORATORY", "COMP MARK") is dropped. A nickname
  // is ours, so it stays in use and is only reported (dropped[].kept) to fix;
  // an alias is the app's search list, and searching is looser than filing.
  learn(files) {
    const learned = new Map(); // key -> Map(code -> Set(folder))
    const prior = new Map();
    const driveOf = new Map(); // folder -> drive
    const each = (fn) => {
      for (const { driveName = '', path: p = '' } of files) {
        const segs = [driveName, ...p.split('/').slice(0, -1)];
        fn(segs, i => `${driveName}/${segs.slice(1, i + 1).join('/')}`);
      }
    };
    each((segs, folderAt) => {
      for (let i = 0; i < segs.length; i++) {
        const codes = this._distinct(this.codesIn(segs[i]));
        if (codes.length !== 1) continue;
        if (!prior.has(codes[0])) prior.set(codes[0], new Set());
        prior.get(codes[0]).add(folderAt(i));
        driveOf.set(folderAt(i), segs[0]);
        const key = words(this.stripCodes(segs[i])).filter(w => !NOISE.has(w) && !/\d/.test(w)).join(' ');
        // Two letters is enough ("EG", "ES"): one-word names need two folders anyway.
        if (key.length < 2 || key.split(' ').length > MAX_PHRASE) continue;
        if (!key.includes(' ') && this.depts.has(key)) continue;
        if (!learned.has(key)) learned.set(key, new Map());
        const byCode = learned.get(key);
        if (!byCode.has(codes[0])) byCode.set(codes[0], new Set());
        byCode.get(codes[0]).add(folderAt(i));
      }
    });
    this.prior = new Map([...prior].map(([c, s]) => [c, s.size]));
    // Whose drive it is, where no year says so: mostly new codes means the new batch.
    this.batchOf = new Map();
    for (const [batch, map] of Object.entries(RENUMBERED)) {
      const count = new Map(); // drive -> [new, old] folders
      const tally = (codes, k) => {
        for (const c of codes) for (const at of prior.get(c) || []) {
          const drive = driveOf.get(at);
          if (!count.has(drive)) count.set(drive, [0, 0]);
          count.get(drive)[k]++;
        }
      };
      tally(Object.values(map), 0);
      tally(Object.keys(map), 1);
      for (const [drive, [now, old]] of count) if (now >= 3 && now > old) this.batchOf.set(drive, +batch);
    }
    let added = 0;
    for (const [key, byCode] of learned) {
      const existing = this.phrases.get(key);
      if ((existing && !['title', 'bulletin', 'initials'].includes(existing.source)) || this.contextual.has(key)) continue;
      const codes = this._distinct([...byCode.keys()]);
      if (codes.length !== 1) continue;
      // Same words as a title: the corpus adds its course, _pick chooses.
      if (existing?.source === 'title' || existing?.source === 'bulletin') { existing.codes.add(codes[0]); continue; }
      // One word from one folder ("CHEMISTRY", "MOCK") is too thin to trust.
      if (!key.includes(' ') && [...byCode.values()].reduce((n, f) => n + f.size, 0) < 2) continue;
      this.phrases.set(key, { codes: new Set([codes[0]]), source: 'learned' });
      added++;
    }
    this._trie = null;

    const grade = new Map(); // key -> { ok:Set(folder), bad:Set(folder), seen:Map(code -> n) }
    each((segs, folderAt) => {
      const label = this._distinct(segs.flatMap(s => this.codesIn(s)));
      if (label.length !== 1) return;
      // From 1: a drive name lists several courses ("CS CDCs + Social Informatics").
      for (let i = 1; i < segs.length; i++) {
        if (this.codesIn(segs[i]).length) continue;
        for (const { keys } of this._phraseSpans(segs[i])) {
          for (const key of keys) {
            if (!this.phrases.has(key)) continue;
            if (!grade.has(key)) grade.set(key, { ok: new Set(), bad: new Set(), seen: new Map() });
            const g = grade.get(key);
            const ok = [...this.phrases.get(key).codes].some(c => this.same(c, label[0]));
            g[ok ? 'ok' : 'bad'].add(folderAt(i));
            if (!ok) g.seen.set(label[0], (g.seen.get(label[0]) || 0) + 1);
          }
        }
      }
    });
    this.dropped = [];
    for (const [key, { ok, bad, seen }] of grade) {
      if (bad.size >= MIN_BAD && ok.size < MIN_PRECISION * (ok.size + bad.size)) {
        const { codes, source } = this.phrases.get(key);
        const instead = [...seen].sort((a, b) => b[1] - a[1]).slice(0, 3).map(([c]) => c);
        const kept = source === 'nickname';
        this.dropped.push({ key, codes: [...codes], source, ok: ok.size, bad: bad.size, instead, kept });
        if (!kept) this.phrases.delete(key);
      }
    }
    this._trie = null;
    return added;
  }
}

// The accuracy check for any change to these rules. A path that names its
// code is a free label: learn from half the drives, hide every code in the
// other half, and count how often the matcher still finds the course.
// Splitting by drive keeps a drive from grading its own phrases.
// make() returns a fresh CourseMatcher.
function crossValidate(files, make) {
  const res = { right: 0, wrong: 0, unclassified: 0, rules: new Map(), mistakes: new Map() };
  const half = d => crypto.createHash('md5').update(d || '').digest()[0] & 1;
  const labeller = make();
  for (const fold of [0, 1]) {
    const m = make();
    m.learn(files.filter(f => half(f.driveName) !== fold));
    for (const f of files) {
      if (half(f.driveName) !== fold) continue;
      const label = labeller.codesIn(`${f.driveName}/${f.path}`);
      if (!label.length) continue;
      const { codes, rule, via } = m.match(m.stripCodes(f.driveName || ''), m.stripCodes(f.path || ''));
      const verdict = !codes.length ? 'unclassified' : codes.some(c => label.some(l => m.same(c, l))) ? 'right' : 'wrong';
      res[verdict]++;
      if (!rule) continue;
      if (!res.rules.has(rule)) res.rules.set(rule, { right: 0, wrong: 0 });
      res.rules.get(rule)[verdict]++;
      if (verdict !== 'wrong') continue;
      const name = (/\(([^()]*)\)$/.exec(via) || [])[1] || via.trim();
      const key = `${name} -> ${codes[0]}, really ${label[0]}`;
      res.mistakes.set(key, (res.mistakes.get(key) || 0) + 1);
    }
  }
  return res;
}

module.exports = { CourseMatcher, crossValidate, words, abbreviates };

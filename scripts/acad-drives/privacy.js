// Finds files that carry other students' details: marks lists, class lists, contacts.
// Pure; it only says why a file looks private, and a person decides.

// 2020A7PS0001H, 2019B3A70000P, 2021H1030000H, 2022PHXP0000H. OCR and Excel add spaces.
const ID_RE = /\b(?:19|20)\d\d\s?(?:[A-D][A-Z0-9](?:PS|TS|RM|[A-D][A-Z0-9])|H[DS]?\d{2,3}|PH[A-Z]{2})\s?\d{3,4}\s?[PGHDU]?\b/g;
const MAIL_RE = /\b[fhp]\d{8}@(?:hyderabad|pilani|goa|dubai)\.bits-pilani\.ac\.in\b|\bf20\d{6}\b/gi;
const PHONE_RE = /(?<![\d.])(?:\+?91[\s-]?)?[6-9]\d{4}[\s-]?\d{5}(?![\d.])/g;
const MARKS_RE = /\b(marks?|total|grades?|score|quiz|mid\s?-?sem|compre|average|avg|percentile|t\s?-?[12]|out of)\b/i;
const SECRET_RE = /\b(aadhaa?r (?:no|number|card)|bank account|account number|ifsc|medical certificate|passport (?:no|number))\b/i;
const NAME_RE = /marks?\s*(?:sheet|list)|\bmarks\b|\bgrades?\b(?!\s*(?:planner|calc))|\bPCT\b|attendance|(?:student|class|roll|name|registration)\s*list|\bscores?\b/i;

const MARKS_NAME_RE = /marks?(?![a-z])|totals?(?![a-z])|grades?(?![a-z])|scores?(?![a-z])/i;
const SEATING_RE = /seating|\bblack\s?board here\b/i;
const UNREADABLE_RE = /\.(pdf|jpe?g|png|heic|docx?|xls[xmb]?|ods|numbers|zip|rar|7z)$/i;

const MIN = 5; // a report by a project team names up to four

const distinct = (text, re) => new Set([...text.matchAll(re)].map((m) => m[0].toUpperCase().replace(/[\s-]/g, ''))).size;

/** { why, ids, detail } or null. why: marks | students | report | seating (ids only) | contacts | private | name */
function privacy(name, text) {
  const ids = Math.max(distinct(text, ID_RE), distinct(text, MAIL_RE));
  const phones = distinct(text, PHONE_RE);
  if (ids >= MIN) {
    // Numbers beside the ids, not a word somewhere else on the page.
    const rows = text.split('\n').filter((l) => l.match(ID_RE));
    const scored = rows.filter((l) => (l.replace(ID_RE, ' ').match(/(?<![\w.])\d{1,3}(?:\.\d+)?(?![\w.])/g) || []).length >= 1).length;
    // Many marks sheets say so only in the file name.
    // A long document naming a few people is a report or handout, not a marks list.
    const report = ids < 10 && text.length > 5000;
    const marks = !report && (MARKS_RE.test(text) || MARKS_NAME_RE.test(name)) && (scored >= rows.length / 2 || NAME_RE.test(name));
    if (!marks && (SEATING_RE.test(name) || SEATING_RE.test(text))) return { why: 'seating', ids, detail: `seating plan, ${ids} student IDs` };
    // A long report or handout that only names its authors.
    if (!marks && ids < 30 && text.length / ids >= 1000) return { why: 'report', ids, detail: `long document naming ${ids} students` };
    return { why: marks ? 'marks' : 'students', ids, detail: marks ? `${ids} student IDs with marks` : `${ids} student IDs` };
  }
  if (SECRET_RE.test(text) && (ids || phones)) return { why: 'private', ids, detail: text.match(SECRET_RE)[0].toLowerCase() };
  if (phones >= 8) return { why: 'contacts', ids, detail: `${phones} phone numbers` };
  // Nothing readable inside, so the name is all there is to go on.
  if (text.trim().length < 40 && NAME_RE.test(name) && (UNREADABLE_RE.test(name) || !/\.\w{1,8}$/.test(name))) return { why: 'name', ids, detail: 'only the file name suggests it' };
  return null;
}

module.exports = { privacy };

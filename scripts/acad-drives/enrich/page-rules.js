// What the words on a page say: exam, term, collection. Text in, facts out;
// no files, network or model.

const EXAMS = [
  ['midsem', /mid[\s-]*(semester|sem|term)/i],
  ['compre', /compre(hensive)?|end[\s-]*sem(ester)?/i],
  ['quiz', /\bquiz/i],
  ['test', /\btest(?![a-z])/i], // "Test1", "Test-II"
];

const MONTHS = ['jan', 'feb', 'mar', 'apr', 'may', 'jun', 'jul', 'aug', 'sep', 'oct', 'nov', 'dec'];

/** The term an exam on this date belongs to: Jan–May is Sem 2 of the year
 * before's academic year, Jun–Jul the summer term, Aug–Dec Sem 1. */
function termFromDate(month, year) {
  if (!month || !year) return {};
  if (month <= 5) return { acad_year: year - 1, semester: 2 };
  if (month <= 7) return { acad_year: year - 1, semester: 'summer' };
  return { acad_year: year, semester: 1 };
}

/** The first date printed in the text: "Date: 10.05.2023", "22nd Oct 2021",
 * "JUNE 2020". A bare "2/2/2021" is left alone: on printed web forms it is the
 * day someone printed the page, not the exam. */
function dateIn(text) {
  const num = text.match(/\b(?:date|dt)\b\s*[:.-]?\s*(\d{1,2})\s*[./-]\s*(\d{1,2})\s*[./-]\s*(20\d\d)(?!\d)/i);
  const named = text.match(/(?:(\d{1,2})(?:st|nd|rd|th)?\s+)?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*\.?,?\s+(20\d\d)\b/i);
  const pick = [num && { at: num.index, month: Number(num[2]), year: Number(num[3]) },
    named && { at: named.index, month: MONTHS.indexOf(named[2].toLowerCase()) + 1, year: Number(named[3]) }]
    .filter((d) => d && d.month >= 1 && d.month <= 12).sort((a, b) => a.at - b.at)[0];
  return pick ? { month: pick.month, year: pick.year } : null;
}

/** Fields the standard BITS header states; any of them may be missing. */
function fromHeader(text) {
  const head = text.slice(0, 1500);
  const out = {};
  const sem = head.match(/(first|second|1st|2nd|I{1,2})\s+sem(?:ester)?\.?[,\s]*(?:of\s+)?(20\d\d)\s*[-–/]\s*(\d{2,4})/i)
    || head.match(/(summer)\s+term[,\s]*(20\d\d)\s*[-–/]\s*(\d{2,4})/i);
  if (sem) {
    const first = /^(first|1st|I)$/i.test(sem[1]);
    const start = Number(sem[2]);
    // Dated as printed: academic year (its start) + semester.
    out.acad_year = start;
    out.semester = /summer/i.test(sem[1]) ? 'summer' : first ? 1 : 2;
  } else {
    // No term line: the exam's date says which term it was.
    const d = dateIn(head);
    if (d) Object.assign(out, termFromDate(d.month, d.year), { from_date: true });
  }
  // The exam named first on the page is the title; later ones are instructions.
  let at = Infinity;
  for (const [exam, re] of EXAMS) {
    const m = head.match(re);
    if (m && m.index < at) { at = m.index; out.exam = exam; }
  }
  return out;
}

// Words that mean a page with an exam and a term may still not be a question
// paper (a handout lists both), so the model has to look.
const NOT_JUST_A_PAPER = /\b(hand\s?-?out|seating|solutions?|answer\s?key|marking\s+scheme|marks?\s+(list|distribution|statement)|evaluation\s+(scheme|component)|lecture\s+(plan|schedule)|notice|attendance|scope\s+and\s+objective|text\s?books?)\b/i;

/** Whether the header alone settles a file, without the model. */
function settles(header, text, name = '') {
  return !!(header.exam && header.acad_year && header.semester && !header.from_date)
    && !NOT_JUST_A_PAPER.test(text.slice(0, 3000)) && !NOT_JUST_A_PAPER.test(name.replace(/[_.+-]+/g, ' '));
}

/** The distinct terms printed at the top of a PDF's pages. */
function termsOf(pages) {
  const out = new Set();
  for (const p of pages) {
    const h = fromHeader(p.slice(0, 800));
    if (h.acad_year && h.semester && !h.from_date) out.add(`${h.acad_year}/${h.semester}`);
  }
  return [...out];
}

/** Several papers in one file: pages from different terms, or a name like
 * "PYQs 2015-2022". Dating it by page one would be wrong. */
function isCollection(terms, name) {
  const span = name.match(/(?<!\d)(20\d\d)\s*(?:[-–_]|to)\s*(20\d\d)(?!\d)/i);
  return terms.length > 1 || (!!span && Number(span[2]) - Number(span[1]) > 1);
}

const readable = (text) => (text || '').replace(/\s+/g, '').length >= 150;

/** The header's facts, or {} for a page with too little text to trust. */
const headerOf = (text) => (readable(text) ? fromHeader(text) : {});

module.exports = { termFromDate, dateIn, fromHeader, settles, termsOf, isCollection, readable, headerOf };

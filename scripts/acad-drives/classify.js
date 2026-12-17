// Sorts a drive file into a resource type from its name and folder path.
// The app reads `resource_type` / `exam` / `year`; keep the type keys in sync
// with `AcadResourceType` in lib/models/acad_resource_type.dart.

// Checked in this order within one path segment, so "quiz-1_solutions" is a
// solution, not a paper. MSE/ESE and L1/L2 are left out on purpose: they are
// course nicknames and section names as often as exam or lecture labels.
const TYPE_RULES = [
  // Course admin (seating charts, notices) sits in folders named after the
  // exam it concerns, so it must be caught before "quiz"/"compre" make it a paper.
  ['other', /\b(seating|notices?|announcements?|attendance)\b/],
  ['handout', /\bhandouts?\b/],
  ['solutions', /\b(sol|soln|solns|solutions?|solved|answers?|ans|answer ?keys?)\b/],
  ['pyq', /\b(pyqs?|qp|question ?papers?|papers?|mid ?sem|midsem|midterm|compre|comprehensive|end ?sem|endsem|pre ?compre|pre ?mid ?sem|quiz(zes)?|qz|exams?|(open|closed) ?book)\b/],
  ['lectures', /\b(slides?|ppts?|lec(ture)?s?(slides?)?|lecures?|recordings?|videos?)\b/],
  ['notes', /\b(notes?|handwritten|summary|cheat ?sheets?|study ?materials?)\b/],
  ['books', /\b(books?|textbooks?|tb|rb|reference ?books?|references?|edition|reading ?materials?)\b/],
  ['assignments', /\b(assignments?|assingments?|asignments?|assign|hw|homework|labs?|labsheets?|experiments?|tutorials?|tuts?|tutsheets?|workbooks?|practi[cs]e|problem ?sets?|worksheets?|sheets?)\b/],
];

// A paper is a document or a photo, never code or build output: those pick up
// "pyq" from a folder like "DSA Lab Compre". Code is lab work; the rest is junk.
// Solutions may be code (lab-sheet solutions), so for them only junk moves.
const CODE_EXTENSIONS = new Set(['.c', '.cpp', '.cc', '.h', '.hpp', '.java', '.py', '.ipynb', '.js', '.ts', '.go', '.rs',
  '.m', '.r', '.sql', '.sh', '.asm', '.s', '.v', '.vhd', '.vhdl', '.txt', '.md', '.cs', '.kt', '.swift', '.hs', '.ml', '.pl']);
// No extension is not on the list: "Midsem pg1" and "Compre pdf" are papers saved without one.
const NOT_A_PAPER = new Set(['.out', '.o', '.exe', '.class', '.jar', '.plist', '.yml', '.yaml', '.json', '.xml', '.dll',
  '.so', '.dylib', '.ds_store', '.ini', '.log', '.csv', '.tsv', '.mkv', '.mp4', '.mov', '.webm', '.avi', '.mp3', '.m4a']);
const LECTURE_EXTENSIONS = new Set(['.ppt', '.pptx', '.key', '.mp4', '.mkv', '.mov', '.webm', '.avi']);

const EXAM_RULES = [
  ['midsem', /\b(mid ?sem|midsem|midterm|mid)\b/],
  ['compre', /\b(compre|comprehensive|end ?sem|endsem|finals?)\b/],
  ['quiz', /\b(quiz(zes)?|qz)\b/],
  // Older courses ran Test 1 / Test 2 in place of quizzes.
  ['test', /\btests?\b/],
];

// A year later than next year is a number in a file name, not a year.
const MAX_YEAR = new Date().getFullYear() + 1;

// Underscores, dots, hyphens and camelCase count as word breaks, so
// "MMP_Midsem_QP" and "DSAmidsemSlides" split.
function normalise(segment) {
  return fixAcademicYear(segment)
    .replace(/([a-z])([A-Z])/g, '$1 $2').toLowerCase().replace(/[_.+\-()[\]]+/g, ' ');
}

// "2000-21" is a typo for 2020-21: when an academic year's halves disagree,
// the suffix wins. Suffixes 01–12 could be a month ("2023-05"), and a third
// part makes it a date, so both are left alone.
function fixAcademicYear(segment) {
  return segment.replace(/\b20(\d\d)\s*[-–]\s*(\d\d)\b(?![-/.]\d)/g, (m, start, end) => {
    const e = Number(end);
    // A corrected year past MAX_YEAR means the suffix was the stray number.
    if (e < 13 || (Number(start) + 1) % 100 === e || 2000 + e - 1 > MAX_YEAR) return m;
    return `20${String(e - 1).padStart(2, '0')}-${end}`;
  });
}

// "2022-23", "2022-2023", "22-23": the start year, when the halves are consecutive.
const ACAD_RE = /(?<![\d-])(20)?(\d\d)\s*[-–/]\s*(?:20)?(\d\d)(?![\d-])/g;
const SEMESTER_RULES = [
  // "Sem" may be glued to what comes before it: "[2025-26Sem1]".
  [1, /\b(first|1st|I)\s*sem(ester)?\b|(?<![a-z])sem(ester)?[\s_-]*(1|I)\b/i],
  [2, /\b(second|2nd|II)\s*sem(ester)?\b|(?<![a-z])sem(ester)?[\s_-]*(2|II)\b/i],
];
// A year-of-study folder like "3-2" is the second semester of some year.
const YEAR_SEM_RE = /(?<![\d-])[1-4]\s*-\s*([12])(?![\d-])/;

/** Academic year (its start year) and semester from the nearest term in
 * the path. A nearer bare year must fall in that term ("2023-24/…2024_Compre"
 * agrees), else it wins: "[2025-26]/Old/2018/Midterm" is not 2025-26. The
 * semester is only kept with a year. */
// A folder of older material under a term folder: its files aren't from that term.
const OLDER_RE = /\b(old(er)?|prev(ious)?|past|archives?)\b/i;
// "Pre 24-25" is everything before that term.
const BEFORE_RE = /\b(pre|before|till|until|upto|up to)[\s_-]*$/i;
// A year on its own, or opening a date like 20220501.
const BARE_YEAR_RE = /(?<!\d)(?:19|20)\d\d(?=(?:0[1-9]|1[0-2])\d\d(?!\d)|(?!\d))/;

function academicTerm(segments) {
  const out = {};
  let bare = null;
  let at = 0;
  for (const [i, seg] of segments.entries()) {
    at = i;
    for (const m of seg.matchAll(ACAD_RE)) {
      const a = Number(m[2]), b = Number(m[3]);
      if (BEFORE_RE.test(seg.slice(0, m.index))) return {};
      if ((a + 1) % 100 === b && 2000 + a < MAX_YEAR) { out.acad_year = 2000 + a; break; }
    }
    if (out.acad_year) {
      if (bare && bare !== out.acad_year && bare !== out.acad_year + 1) return {};
      break;
    }
    if (OLDER_RE.test(seg)) return {};
    bare ??= Number((seg.match(BARE_YEAR_RE) || [])[0]) || null;
  }
  if (!out.acad_year) return out;
  // Above the term only until a folder of older papers: a senior's "1-1" over
  // "Prev Year Papers/2016-17" says when the senior took it, not the paper.
  for (const [i, seg] of segments.entries()) {
    if (i > at && OLDER_RE.test(seg)) break;
    const hit = SEMESTER_RULES.find(([, re]) => re.test(seg));
    if (hit) { out.semester = hit[0]; break; }
    const ys = seg.match(YEAR_SEM_RE);
    if (ys) { out.semester = Number(ys[1]); break; }
  }
  return out;
}

function classifyResource(fileName, filePath = '') {
  const ext = (fileName.match(/\.[^.]+$/) || [''])[0].toLowerCase();
  const stem = ext ? fileName.slice(0, -ext.length) : fileName;
  const folders = filePath.split('/').slice(0, -1);
  // Nearest first: the file's own name, then its folder, then that folder's parent.
  const segments = [stem, ...folders.reverse()].map(normalise);

  let type = null;
  for (const segment of segments) {
    const hit = TYPE_RULES.find(([, re]) => re.test(segment));
    if (hit) { type = hit[0]; break; }
  }
  if (!type) type = LECTURE_EXTENSIONS.has(ext) ? 'lectures' : 'other';
  if (type === 'pyq' || type === 'solutions') {
    // Lab-sheet solution code stays a solution; only papers can't be code.
    if (type === 'pyq' && CODE_EXTENSIONS.has(ext)) type = 'assignments';
    else if (NOT_A_PAPER.has(ext) || /\.dsym\//i.test(filePath)) type = LECTURE_EXTENSIONS.has(ext) ? 'lectures' : 'other';
  }

  const result = { resource_type: type };
  if (type === 'pyq' || type === 'solutions') {
    for (const segment of segments) {
      const exam = EXAM_RULES.find(([, re]) => re.test(segment));
      if (exam) { result.exam = exam[0]; break; }
    }
  }
  if (result.exam !== undefined || type === 'pyq' || type === 'solutions') {
    Object.assign(result, academicTerm([stem, ...filePath.split('/').slice(0, -1).reverse()].map(fixAcademicYear)));
  }
  // Nearest year wins: "2022 batch/2024 Midsem.pdf" is the 2024 paper.
  for (const segment of segments) {
    const years = (segment.match(/\b20[0-3]\d\b/g) || []).map(Number).filter(y => y <= MAX_YEAR);
    if (years.length) { result.year = years[years.length - 1]; break; }
  }
  return result;
}

module.exports = { classifyResource };

if (require.main === module) {
  const assert = require('assert');
  const check = (name, p, expected) =>
    assert.deepStrictEqual(classifyResource(name, p), expected, `${p}`);

  check('MMP_Midsem_Solutions.pdf', 'MMP/PYQs/MMP_Midsem_Solutions.pdf',
    { resource_type: 'solutions', exam: 'midsem' });
  check('MMP Compre.pdf', 'MMP/PYQs/MMP Compre.pdf', { resource_type: 'pyq', exam: 'compre' });
  check('quiz-1_solutions.pdf', 'MMP/PYQs/quiz-1_solutions.pdf',
    { resource_type: 'solutions', exam: 'quiz' });
  // The folder decides when the file name says nothing.
  check('Practice Sheet-2.pdf', 'MMP/Practice Sheets/Practice Sheet-2.pdf',
    { resource_type: 'assignments' });
  check('1-intro.pdf', 'CS F469/Slides/1-intro.pdf', { resource_type: 'lectures' });
  check('DAA-Notes.pdf', '3-2/CS F364/DAA-Notes.pdf', { resource_type: 'notes' });
  check('TOR Handout.docx', 'Theory of Relativity/TOR Handout.docx', { resource_type: 'handout' });
  check('week3.pptx', 'CS F211/week3.pptx', { resource_type: 'lectures' });
  check('random.pdf', 'CS F211/random.pdf', { resource_type: 'other' });
  check('2024 Midsem.pdf', 'DSA/2022-23/2024 Midsem.pdf',
    { resource_type: 'pyq', exam: 'midsem', year: 2024 });
  check('Midsem 2023.pdf', 'CS F211/PYQs/2021/Midsem 2023.pdf',
    { resource_type: 'pyq', exam: 'midsem', year: 2023 });
  // "Labs" must not swallow a solution file inside it.
  check('Lab 3 solution.pdf', 'CS F111/Labs/Lab 3 solution.pdf', { resource_type: 'solutions' });
  // Admin pages filed under an exam folder are not papers.
  check('Seating chart.xlsx', 'HSS F340/Compre-Seating Chart/Seating chart.xlsx', { resource_type: 'other' });
  check('Comp+-+closed+book.docx', 'OPAC/Question Papers/ME F311/Comp+-+closed+book.docx', { resource_type: 'pyq' });
  check('Test+2.docx', 'OPAC/Question Papers/HSS F337/Test+2.docx', { resource_type: 'pyq', exam: 'test' });
  check('DSA-L10.pdf', 'Drive/DSAmidsemSlides/DSA-L10.pdf', { resource_type: 'lectures' });
  check('TCP.pdf', 'CN/Assingment/TCP.pdf', { resource_type: 'assignments' });
  check('precompre-M3.pdf', 'M3/precompre-M3.pdf', { resource_type: 'pyq' });
  // A mistyped academic year takes its suffix; a month or a date is not one.
  check('Set C BIO F213 Compre Sem 1, 2000-21 QP.docx', 'First Semester 2020-21 _ Question Papers/BIOT F213/Set C BIO F213 Compre Sem 1, 2000-21 QP.docx',
    { resource_type: 'pyq', exam: 'compre', acad_year: 2020, semester: 1, year: 2020 });
  check('Midsem 2023-24.pdf', 'CS F211/PYQs/Midsem 2023-24.pdf', { resource_type: 'pyq', exam: 'midsem', acad_year: 2023, year: 2023 });
  check('Quiz 2023-05.pdf', 'CS F211/PYQs/Quiz 2023-05.pdf', { resource_type: 'pyq', exam: 'quiz', year: 2023 });
  check('End sem Qp-Sem-2-2025-56-Final.pdf', 'FIN F313/End sem Qp-Sem-2-2025-56-Final.pdf', { resource_type: 'pyq', exam: 'compre', year: 2025 });
  check('Midsem 2024-10-14.pdf', 'CS F211/PYQs/Midsem 2024-10-14.pdf', { resource_type: 'pyq', exam: 'midsem', year: 2024 });
  // Academic year and semester, as papers are dated (2026-12-16).
  check('DSA Compre 22-23.pdf', 'Year 2 Sem 2/CS F211/DSA Papers/DSA Compre 22-23.pdf',
    { resource_type: 'pyq', exam: 'compre', acad_year: 2022, semester: 2 });
  check('Compre.pdf', 'Mech/1-1/PHY F111/Prev Year Papers/2016-17/Compre.pdf', { resource_type: 'pyq', exam: 'compre', acad_year: 2016, year: 2016 });
  check('Midsem.pdf', '2-1 (2023-24)/M3/PYQs/Midsem.pdf', { resource_type: 'pyq', exam: 'midsem', acad_year: 2023, semester: 1, year: 2023 });
  check('Compre.pdf', 'II Semester 2021-2022/CS F211/Compre.pdf', { resource_type: 'pyq', exam: 'compre', acad_year: 2021, semester: 2, year: 2022 });
  check('Quiz.pdf', 'Sem 2/CS F211/Quiz.pdf', { resource_type: 'pyq', exam: 'quiz' });
  // Only papers are dated by term, so a lecture range is never read as one.
  check('Lec 10-11.pdf', 'CS F211/Slides/Lec 10-11.pdf', { resource_type: 'lectures' });
  check('Midterm-new.pdf', '2-1DRIVE/LogicInCS[2025-26Sem1]/PreviousYears/2018/Midterm-new.pdf', { resource_type: 'pyq', exam: 'midsem', year: 2018 });
  check('TEST-1.pdf', 'M3[2025-26Sem1]/PYQs(7+yrs)/2014-12/TEST-1.pdf', { resource_type: 'pyq', exam: 'test', year: 2014 });
  check('Quiz_6.pdf', '2-1DRIVE/DigitalDesign[2025-26Sem1]/quizSol/Quiz_6.pdf', { resource_type: 'pyq', exam: 'quiz', acad_year: 2025, semester: 1, year: 2025 });
  check('test 2.pdf', 'Phoenix - Control Systems/Pre 24-25/prev yr material/old/QP/test 2.pdf', { resource_type: 'pyq', exam: 'test' });
  check('2024 QP Control System Exam.pdf', 'Phoenix - Control Systems/2024-25/Old Files/Compre/2024 QP Control System Exam.pdf', { resource_type: 'pyq', exam: 'compre', year: 2024 });
  check('Quiz 1-20220501.zip', 'CS/2024-25/Quiz 1-20220501.zip', { resource_type: 'pyq', exam: 'quiz', year: 2024 });
  check('Mid-sem Regular.pdf', 'CS/Pre 24-25/2017-18/Midsem/Mid-sem Regular.pdf', { resource_type: 'pyq', exam: 'midsem', acad_year: 2017, year: 2017 });
  // Code and build output in an exam folder are not papers.
  check('_problem_set01_q01.cpp', 'dsa/DSA Lab Compre/psets/_problem_set01_q01.cpp', { resource_type: 'assignments' });
  check('1.c', 'CS_2-2/DSA/DSA-Lab-Solutions/Lab Compre/1.c', { resource_type: 'assignments' });
  check('Lecture01_08_Jan.txt', 'dsa/DSA Lab Compre/rand_prog/Lecture01_08_Jan.txt', { resource_type: 'assignments' });
  check('a.out', 'dsa/DSA Lab Compre/rand_prog/a.out', { resource_type: 'other' });
  check('_problem_set02_q04', 'dsa/DSA Lab Compre/psets/_problem_set02_q04.dSYM/Contents/Resources/DWARF/_problem_set02_q04', { resource_type: 'other' });
  check('DSA Midsem Revision - Varun Gumma.mkv', 'CS F211/DSA Midsem Revision - Varun Gumma.mkv', { resource_type: 'lectures' });
  // A photo or an archive of a paper still is one.
  check('Midsem.jpg', 'CS F211/PYQs/Midsem.jpg', { resource_type: 'pyq', exam: 'midsem' });
  check('MATH+F243.rar', 'OPAC/Question Papers/MATH F243/MATH+F243.rar', { resource_type: 'pyq' });
  check('Midsem pg1', 'MECH DRIVE/DELS/ME F321/Midsem pg1', { resource_type: 'pyq', exam: 'midsem' });
  check('q1.c', 'CS F211/Lab Sheets/Lab Sheet 2 solutions/q1.c', { resource_type: 'solutions' });
  console.log('classify.js self-check passed');
}

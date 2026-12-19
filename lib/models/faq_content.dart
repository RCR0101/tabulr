import 'package:flutter/material.dart';

/// One question and its answer.
///
/// [answer] is a short lead paragraph; [bullets] carry the specifics that are
/// easier to scan as a list. [source] cites the governing clause so a student
/// can verify the claim rather than take the app's word for it.
class FaqEntry {
  const FaqEntry({
    required this.question,
    required this.answer,
    this.bullets = const [],
    this.source,
    this.keywords = const [],
  });

  final String question;
  final String answer;
  final List<String> bullets;
  final String? source;

  /// Extra terms that should match this entry in search but don't appear in
  /// the visible text (synonyms, abbreviations students actually type).
  final List<String> keywords;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return question.toLowerCase().contains(q) ||
        answer.toLowerCase().contains(q) ||
        bullets.any((b) => b.toLowerCase().contains(q)) ||
        keywords.any((k) => k.toLowerCase().contains(q)) ||
        (source?.toLowerCase().contains(q) ?? false);
  }
}

class FaqCategory {
  const FaqCategory({
    required this.title,
    required this.icon,
    required this.entries,
  });

  final String title;
  final IconData icon;
  final List<FaqEntry> entries;
}

/// Curated answers drawn from the BITS Pilani Academic Regulations (18th
/// printing, March 2023), the Bulletin 2025-26, and AUGSD's summary of the
/// Revised Curriculum 2026.
///
/// The 2026 batch onwards has its own category. Elsewhere, an answer that
/// quotes units says which batches it is for and gives the 2026 figure.
///
/// Deliberately not a transcription: each entry is the short version of a rule
/// students actually ask about, with the clause cited so the full text can be
/// looked up when the detail matters. Keep answers to a few lines — anything
/// longer belongs in the source document, not here.
const List<FaqCategory> faqCategories = [
  FaqCategory(
    title: '2026 Batch Onwards',
    icon: Icons.school_outlined,
    entries: [
      FaqEntry(
        question: 'What is different if I joined in 2026 or later?',
        answer:
            'You follow a revised curriculum. Courses are counted in credit hours instead of units, and some requirements are new. If you joined in 2025 or earlier, none of this applies to you.',
        bullets: [
          'Your courses have a U in the code, like MATH U101.',
          'Your CGPA is weighted by credit hours.',
          'Everyone now takes well-being courses, which earn Points of Experience instead of credit.',
          'M.Sc. students can leave with a B.S. degree.',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026)',
        keywords: ['2026', 'new curriculum', 'revised', 'batch', 'u code'],
      ),
      FaqEntry(
        question: 'What is a credit hour?',
        answer:
            'It is the total time a course should take you each week: classes plus your own study.',
        bullets: [
          'Credit hours = lectures + tutorials + practicals + self-study, in hours a week.',
          'Self-study is usually two hours for each lecture hour, plus half of the practical hours.',
          'Example: 3 lectures and 1 tutorial a week, with 6 hours of study, is 10 credit hours.',
          'Courses with a lot of work outside the lab can count more.',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), point 2',
        keywords: ['ch', 'credit hours', 'units', 'self study', 'workload'],
      ),
      FaqEntry(
        question: 'What will I take in first year?',
        answer:
            'Nearly everyone takes the same courses, about 116 credit hours over two semesters. Which semester each one falls in depends on your campus.',
        bullets: [
          'Maths — Multivariable Calculus, Linear Algebra and Differential Equations, Probability and Statistics',
          'Sciences — Classical and Quantum Waves, Atomic Structures, Biological Sciences, and the Physics and Chemistry labs',
          'Engineering — Electrical Sciences, Engineering Design and Prototyping, Chemical Process Calculations',
          'Also Computational Thinking and Programming, Foundations of Measurement and Experimentation, and Innovation and Design Thinking',
          'B. Pharm., M.Sc. Biology and Environmental Engineering swap in a few of their own, with easier maths and science options for students who came in with Biology.',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), point 8',
        keywords: ['first year', '1-1', '1-2', 'fresher', 'subjects'],
      ),
      FaqEntry(
        question: 'How many credit hours does a 2026 degree need?',
        answer:
            'Normally 399 to 450 for a B.E. or B.S., and 435 to 498 for an M.Sc., over eight semesters.',
        bullets: [
          'General Institutional Requirement — at least 170, across 20 courses, plus 30 Points of Experience',
          'Discipline core and electives — 136 to 168 for a B.E. or B.S., 172 to 216 for an M.Sc.',
          'Open electives — 36 to 72, across 4 to 8 courses',
          'Practice School or Thesis — 27 to 75',
          'These ranges are guidelines. Your department publishes the exact chart.',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), point 7',
        keywords: ['total', 'graduate', 'graduation', 'requirement', 'gir', 'open elective'],
      ),
      FaqEntry(
        question: 'What are restricted electives?',
        answer:
            'Electives you pick from a short list. They are part of the General Institutional Requirement, and start in second year.',
        bullets: [
          'STEM — at least 1, like Optimization or Food Chemistry',
          'Computing — at least 1, like Foundations of Data Science',
          'Economics and Management — at least 1: Principles of Economics or Contemporary Management',
          'Humanities, Arts and Social Sciences (HASS) — at least 3',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), points 4, 7 and 10',
        keywords: ['rel', 'hass', 'huel', 'humanities', 'stem', 'electives'],
      ),
      FaqEntry(
        question: 'What are well-being courses and Points of Experience?',
        answer:
            'Points of Experience (PE) are for activities that carry no academic credit. You need 30 PE, from at least 6 well-being courses worth 5 PE each.',
        bullets: [
          'Basic Fitness, and one physical or creative course you choose',
          'Social Conduct I and II',
          'Wellbeing Workshop',
          'Community Engagement Project',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), points 5 and 6',
        keywords: ['pe', 'wellness', 'fitness', 'sports', 'social conduct', 'community'],
      ),
      FaqEntry(
        question: 'Can I leave an M.Sc. with a B.S. degree?',
        answer:
            'Yes. If you joined an M.Sc. programme in 2026 or later, you can exit with a B.S. once you meet the credit requirements of the matching B.S. programme.',
        bullets: [
          'M.Sc. students are still offered a B.E. as a second degree under the dual degree scheme.',
        ],
        source: 'Revised Curriculum 2026 (AUGSD, 26 October 2026), point 1',
        keywords: ['bs', 'msc', 'exit', 'dual degree'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Grades & CGPA',
    icon: Icons.calculate_outlined,
    entries: [
      FaqEntry(
        question: 'What is each grade worth?',
        answer:
            'Letter grades carry the grade points used in every CGPA calculation.',
        bullets: [
          'A — 10  ·  Excellent',
          'A- — 9  ·  Very Good',
          'B — 8  ·  Good',
          'B- — 7  ·  Above Average',
          'C — 6  ·  Fair / Average',
          'C- — 5  ·  Below Average',
          'D — 4  ·  Poor',
          'E — 2  ·  Exposed',
        ],
        source: 'Academic Regulations 4.11',
        keywords: ['grade points', 'marks', 'scale'],
      ),
      FaqEntry(
        question: 'How is CGPA actually calculated?',
        answer:
            'It is the credit-weighted average of grade points across every course you have been awarded a letter grade in, since you joined.',
        bullets: [
          'CGPA = Σ(units × grade points) ÷ Σ(units)',
          'Only letter grades count — reports like NC or W are excluded entirely.',
          'It covers everything from entry up to the latest semester or term.',
          '2026 batch onwards: the same formula, with credit hours in place of units.',
        ],
        source: 'Academic Regulations 4.21',
        keywords: ['cg', 'sgpa', 'formula', 'average'],
      ),
      FaqEntry(
        question: 'If I repeat a course, do both grades count?',
        answer:
            'No. The new grade replaces the earlier one in the CGPA — the old attempt stops counting entirely.',
        bullets: [
          'This only applies when a real grade emerges from the repeat.',
          'If the repeat produces just a report (NC, W, RC), your earlier grade stands.',
        ],
        source: 'Academic Regulations 4.21',
        keywords: ['repeat', 'retake', 'again', 'summer'],
      ),
      FaqEntry(
        question: 'What is NC, and does it hurt my CGPA?',
        answer:
            'NC (Not Cleared) is a report, not a grade. It carries no grade points and its units stay out of your CGPA — so it neither raises nor lowers the number.',
        bullets: [
          'It is reported when you stayed registered but gave the instructor no real basis to evaluate you.',
          'For a compulsory course you must register again and earn a valid grade.',
          'For an elective you may repeat it or choose a different elective instead.',
        ],
        source: 'Academic Regulations 4.19, 4.20',
        keywords: ['not cleared', 'fail', 'zero'],
      ),
      FaqEntry(
        question: 'What do W, RC, I and GA mean?',
        answer:
            'All four are reports rather than grades, so none of them affects your CGPA.',
        bullets: [
          'W — Withdrawn from the course.',
          'RC — Registration Cancelled.',
          'I — Incomplete; a temporary report pending a real grade.',
          'GA — Grade Awaited, used when a grade is delayed.',
          'For W and RC the rule is to fall back to your previous performance in that course, if any.',
        ],
        source: 'Academic Regulations 4.13–4.19',
        keywords: ['withdraw', 'incomplete', 'grade awaited', 'reports'],
      ),
      FaqEntry(
        question: 'Do audit courses count toward CGPA?',
        answer:
            'No. Audited courses are graded Satisfactory or Unsatisfactory, which are non-letter grades and sit outside the CGPA.',
        source: 'Academic Regulations 4.11',
        keywords: ['audit', 'atc', 'satisfactory'],
      ),
      FaqEntry(
        question: 'Is there a separate CGPA for a minor?',
        answer:
            'Yes. A first-degree student pursuing a minor is awarded an additional CGPA specifically for that minor, alongside the degree CGPA.',
        bullets: [
          'The minor CGPA does not change how those courses count toward your degree CGPA.',
          'A minor certificate needs at least 4.50 in the courses applied to it.',
        ],
        source: 'Academic Regulations 4.21, 9.01a',
        keywords: ['minor', 'certificate'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Academic Standing',
    icon: Icons.trending_up,
    entries: [
      FaqEntry(
        question: 'What are the minimum requirements each semester?',
        answer:
            'Three standards are checked at the end of every semester. Failing even one is called an "affliction".',
        bullets: [
          'No more than one E grade (integrated first degree); any E counts for a higher degree.',
          'CGPA of at least 4.50 (first degree) or 5.50 (higher degree).',
          'Cleared the courses expected for two-thirds of the semesters you have spent — i.e. never more than 50% extra time.',
        ],
        source: 'Academic Regulations 5.02',
        keywords: ['minimum', 'affliction', 'requirement', 'standing'],
      ),
      FaqEntry(
        question: 'What is ACB?',
        answer:
            'The Academic Counselling Board takes charge of students who fall short of the minimum requirements, with the single objective of steering them back out.',
        bullets: [
          'While under ACB you lose the usual registration freedoms — course choice, repetition, overloading and amendments.',
          'ACB sets a specific course package and time frame each semester.',
          'Meeting clause 5.02 again in a later semester is the minimum condition for release.',
        ],
        source: 'Academic Regulations 5.03, 5.04',
        keywords: ['acb', 'counselling', 'probation', 'backlog'],
      ),
      FaqEntry(
        question: 'How many units can I register for?',
        answer:
            'Up to 25 units a semester in a first degree if you joined in 2025 or earlier, and 20 in a higher degree. Deficiency and audit courses don\'t count.',
        bullets: [
          '2026 batch onwards: up to 70 credit hours a semester in a first degree.',
          'One unit is roughly three hours of total effort per week, including self-study.',
          'A higher-degree student may take at most 2 deficiency or audit courses.',
        ],
        source: 'Academic Regulations 1.01, 1.05',
        keywords: ['units', 'credits', 'overload', 'load'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Exams & Evaluation',
    icon: Icons.assignment_outlined,
    entries: [
      FaqEntry(
        question: 'How is a course evaluated?',
        answer:
            'Every structured course has at least three evaluation components, one of which must be a comprehensive examination covering the whole course, held at the end of the semester.',
        bullets: [
          'At least 20% of evaluation must be open book for a first-degree course; 40% for a higher-degree course.',
          'Components are spread evenly through the semester.',
          'The instructor announces the full scheme within one week of classes starting.',
        ],
        source: 'Academic Regulations 4.05, 4.04',
        keywords: ['compre', 'midsem', 'exam', 'evaluation', 'open book'],
      ),
      FaqEntry(
        question: 'Is there a minimum attendance requirement?',
        answer:
            'No. The regulations explicitly do not stipulate any minimum attendance percentage before you may sit a test or examination.',
        bullets: [
          'You are still expected to attend regularly, sit scheduled tests, and complete assigned work.',
          'The real consequence is different: if you cooperate so little that the instructor cannot award a grade at all, they may report NC.',
          'Withdrawal, make-ups and feedback exist to absorb genuinely unforeseen situations.',
        ],
        source: 'Academic Regulations 1.17',
        keywords: ['attendance', '75', 'percentage', 'minimum', 'bunk', 'absent'],
      ),
      FaqEntry(
        question: 'I missed a test — can I get a make-up?',
        answer:
            'Approach the instructor-in-charge immediately. If satisfied it was genuine, they may arrange a make-up as close as possible to the original.',
        bullets: [
          'If you can anticipate the clash, tell the instructor beforehand.',
          'The instructor-in-charge\'s decision on make-ups is final.',
        ],
        source: 'Academic Regulations 4.07',
        keywords: ['makeup', 'make-up', 'missed', 'absent'],
      ),
      FaqEntry(
        question: 'Do I get to see my evaluated answer scripts?',
        answer:
            'Yes. Answer scripts must be promptly evaluated, shown to you for clarification and returned wherever practicable, and performance discussed in class.',
        source: 'Academic Regulations 4.08',
        keywords: ['answer script', 'paper', 'recheck', 'feedback'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Courses & Registration',
    icon: Icons.menu_book_outlined,
    entries: [
      FaqEntry(
        question: 'What can stop me registering for a semester at all?',
        answer:
            'Four things block registration outright, regardless of your grades.',
        bullets: [
          'Dues outstanding to the Institute, hostel or any recognised body.',
          'Your grade sheet from the previous semester being withheld.',
          'An Incomplete (I) report in the immediately preceding semester.',
          'Being specifically debarred or asked to stay away that semester.',
          'Registration is in person and is your own responsibility — without it you may not attend classes or use Institute facilities.',
        ],
        source: 'Academic Regulations 3.04, 3.09',
        keywords: ['register', 'blocked', 'dues', 'cannot register', 'hold'],
      ),
      FaqEntry(
        question: 'How does a backlog restrict what I can register for?',
        answer:
            'Backlog is the first charge on your registration. You must register for your entire backlog before anything else — the order is strict.',
        bullets: [
          'Backlog first, then your prescribed semester courses (PSC), and only then higher-level or repeat courses.',
          'If you are registered for only part of your backlog, you cannot add anything else that semester.',
          'Dropping works in reverse: remove higher-level and repeat courses first, then PSC, then backlog.',
          'Backlog counts courses with no grade, unresolved NC, or a grade too low for a later course\'s prerequisite.',
        ],
        source: 'Academic Regulations 3.25 I',
        keywords: ['backlog', 'bl', 'psc', 'order', 'priority', 'first charge'],
      ),
      FaqEntry(
        question: 'What is the difference between a prerequisite and prior preparation?',
        answer:
            'A prerequisite attaches to a single course. Prior preparation is a package — a whole set of earlier courses you must have cleared before a semester\'s courses or Practice School open up.',
        bullets: [
          'PS-I normally needs everything in the semesters before it; PS-II needs all named courses including PS-I.',
          'If at most two courses of the package are outstanding and they do not bear on Core courses, the DCA may recommend a modified semester pattern.',
          'Prerequisites still have to be met even under a modified pattern.',
        ],
        source: 'Academic Regulations 3.13, 3.14',
        keywords: ['prerequisite', 'prereq', 'prior preparation', 'dca'],
      ),
      FaqEntry(
        question: 'What are PSC, and can I move ahead of them?',
        answer:
            'Your prescribed semester courses (PSC) are the courses sitting in your current semester of the programme pattern. Anything earlier is your past region; anything later is a higher-level course.',
        bullets: [
          'You may depart from your PSC at your own responsibility where the rules permit.',
          'With planning you can graduate earlier or later than the Bulletin pattern.',
          'Anyone going off-pace should make sure they stay clear of the clause 5.02 sanctions, and is advised to plan with a Registration Advisor.',
        ],
        source: 'Academic Regulations 3.21–3.23',
        keywords: ['psc', 'higher level', 'early', 'graduate early', 'pace'],
      ),
      FaqEntry(
        question: 'Can I take a course from outside my own discipline?',
        answer:
            'Yes — the general course pool is open for electives, but two extra conditions apply on top of the usual prerequisites.',
        bullets: [
          'A Discipline course of another degree needs the prior preparation of your own third year, first semester.',
          'A higher-degree course in your own discipline needs your first set of Discipline Core courses cleared — normally prescribed in second year.',
          'You cannot register for a course you are considered over-prepared or under-prepared for.',
        ],
        source: 'Academic Regulations 3.15, 3.18',
        keywords: ['other discipline', 'outside', 'pool', 'higher degree course'],
      ),
      FaqEntry(
        question: 'Does my timetable have to be clash-free to register?',
        answer:
            'Yes — the regulations require the final semester programme to be free from any timetable conflict.',
        bullets: [
          'Where a backlog course clashes with a prescribed course, the Dean names which combination you must register in.',
          'If a course you are required to take is no longer offered, the Dean names an academically similar one carrying the same units.',
        ],
        source: 'Academic Regulations 3.19, 3.20, 3.25 I(d)',
        keywords: ['clash', 'conflict', 'timetable', 'overlap'],
      ),
      FaqEntry(
        question: 'Can I swap or drop a course after registering?',
        answer:
            'Yes, but the two options have different deadlines and you have to initiate both yourself.',
        bullets: [
          'Substitution (swap one course for another) — within 2 weeks of the semester starting, or 1 week for the summer term.',
          'Withdrawal (drop it entirely) — a formal application within 10 weeks of the semester starting, or 5 weeks for the summer term.',
          'A withdrawal is reported as W, which does not affect your CGPA.',
          'In genuinely exceptional circumstances the Dean may allow withdrawal from any or all courses.',
        ],
        source: 'Academic Regulations 3.26',
        keywords: ['drop', 'withdraw', 'substitute', 'swap', 'deadline', 'add drop'],
      ),
      FaqEntry(
        question: 'Can I repeat a course I already passed to improve my grade?',
        answer:
            'Yes — repeating a cleared course to improve the grade is allowed at your own option, if the Institute has room for it and the course is part of your current prescribed programme.',
        bullets: [
          'The new grade replaces the old one in your CGPA.',
          'It stops being available once you have completed the graduation requirements, or are just short of them via PS or Thesis/Seminar.',
          'Practice School, Thesis, Seminar, Internship and project courses cannot be repeated this way.',
          'You cannot spend a whole semester doing nothing but repeats.',
        ],
        source: 'Academic Regulations 3.25 II',
        keywords: ['repeat', 'improve', 'grade improvement', 'retake'],
      ),
      FaqEntry(
        question: 'Do I have to take electives in the listed semester?',
        answer:
            'No. You may delay or advance an elective relative to where it appears in the semester-wise pattern, planning your whole elective quota yourself — at your own responsibility.',
        source: 'Academic Regulations 3.25 IV',
        keywords: ['electives', 'order', 'sequence', 'plan'],
      ),
      FaqEntry(
        question: 'How does the summer term work?',
        answer:
            'Summer term is an accelerated eight-week term, used to catch up or get ahead.',
        bullets: [
          '2025 batch and earlier: at most 3 courses, totalling no more than 10 units.',
          '2026 batch onwards: at most 30 credit hours.',
          'Some courses — Practice School II, Thesis, Dissertation — cannot be compressed into it.',
        ],
        source: 'Academic Regulations 1.02, 1.03',
        keywords: ['summer', 'st', 'term', 'accelerated'],
      ),
      FaqEntry(
        question: 'Is a summer course guaranteed to run?',
        answer:
            'No. Summer offerings exist mainly for students who can graduate that term. Others may register if there is room, but a course can be cancelled if the students it was opened for withdraw.',
        bullets: [
          'A higher-level course in summer needs you to have no backlog — or just one you can register for at the same time.',
        ],
        source: 'Academic Regulations 7.06, 7.07',
        keywords: ['summer', 'cancelled', 'guaranteed'],
      ),
      FaqEntry(
        question: 'How many courses and units does my degree need in total?',
        answer:
            'If you joined in 2025 or earlier, an integrated first degree needs at least 42 courses and 144 units, split across three requirement buckets plus Practice School or Thesis.',
        bullets: [
          'General Institutional Requirement — 51 to 54 units across 19 to 22 courses.',
          'Discipline requirement (Core + Electives) — 57 to 60 units across 15 to 20 courses.',
          'Open Electives — 15 to 27 units across 5 to 9 courses.',
          'PS-I and PS-II together are 25 units; the Thesis route is 9 to 20 units instead.',
          'You must clear the minimum in every category, not just the overall total.',
          '2026 batch onwards: normally 399 to 450 credit hours for a B.E. See 2026 Batch Onwards.',
        ],
        source: 'Bulletin 2025-26, Part IV',
        keywords: ['units', 'total', 'requirement', 'how many', 'graduation', '144'],
      ),
      FaqEntry(
        question: 'What makes up the General Institutional Requirement?',
        answer:
            'The GIR is the common foundation every first-degree student takes, whatever their branch.',
        bullets: [
          'Humanities Electives — 8 units, 3 courses',
          'Science Foundation — 9 units, 3 courses',
          'Mathematics Foundation — 12 units, 4 courses',
          'Engineering Foundation — 6 units, 2 courses',
          'Technical Arts — 10 units, 4 courses',
          'General Awareness / Professional — 6 to 9 units, 3 to 6 courses',
          'In a dual degree the GIR is shared — you do not repeat it for the second degree.',
          'These are for the 2025 batch and earlier. 2026 batch onwards: 20 courses, at least 170 credit hours, and 30 Points of Experience.',
        ],
        source: 'Bulletin 2025-26, Part IV',
        keywords: ['gir', 'general institutional', 'foundation', 'technical arts'],
      ),
      FaqEntry(
        question: 'How many electives do I need?',
        answer:
            'If you joined in 2025 or earlier, at least 12 elective courses, chosen across the elective categories.',
        bullets: [
          'Humanities electives (HUEL), Discipline electives (DEL) and Open electives (OPEL).',
          'Chosen well, they let you go deeper in your discipline or broaden into another area.',
          '2026 batch onwards, for a B.E.: 4 to 6 discipline electives, 4 to 8 open electives and at least 6 restricted electives.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['electives', 'huel', 'del', 'open elective'],
      ),
      FaqEntry(
        question: 'What does a prerequisite actually stop me doing?',
        answer:
            'Courses are meant to be taken in the sequence given in the Bulletin. Falling out of that order builds a backlog, which the regulations treat as something to correct quickly rather than carry.',
        bullets: [
          'Left uncorrected, a backlog can create an illusion of progress while costing you time overall.',
          'A large backlog brings you under ACB.',
        ],
        source: 'Academic Regulations 1.10, 3.25',
        keywords: ['prerequisite', 'prereq', 'backlog', 'sequence'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Minors',
    icon: Icons.workspace_premium_outlined,
    entries: [
      FaqEntry(
        question: 'What is a minor, and which ones exist?',
        answer:
            'A minor lets you build focused depth outside your major, certified separately on completion.',
        bullets: [
          'Sixteen exist: Aeronautics, Computational Economics, Computing and Intelligence, Data Science, English Studies, Entrepreneurship, Film and Media, Finance, Management, Materials Science and Engineering, Philosophy Economics and Politics, Physics, Public Policy, Robotics and Automation, Supply Chain Analytics, Water and Sanitation.',
          'Which ones actually run varies by campus, but a new minor or a rule change applies to all three campuses alike.',
          'Needs the core courses, the stipulated electives, and at least 4.50 in those courses.',
        ],
        source: 'Bulletin 2025-26, Part II · Regulations 9.01a',
        keywords: ['minor', 'specialisation', 'specialization', 'list'],
      ),
      FaqEntry(
        question: 'How do I actually get a minor, start to finish?',
        answer:
            'You declare at the end of your 2nd year, pay for it, complete the coursework, then apply for the certificate.',
        bullets: [
          'Declare a specific minor at the end of the 2nd academic year — that is when the decision is made, so plan for it in your 2nd year.',
          'A fee is charged for the logistics, in two instalments.',
          'Once the requirements are met you apply for a minor certificate; it is verified before being awarded.',
          'The certificate is issued only when you complete your degree — it never arrives ahead of the major.',
        ],
        source: 'Minor Programmes handbook, Students\' Academic Cell',
        keywords: ['declare', 'apply', 'certificate', 'process', 'when'],
      ),
      FaqEntry(
        question: 'How many courses and units does a minor need?',
        answer:
            'The institute-wide floor is 5 courses and 15 units, split between core and electives. Individual minors may demand more.',
        bullets: [
          'Minor Core — at most 4 courses, at most 12 units.',
          'Minor Electives — at least 2 courses, at least 6 units.',
          'Total — at least 5 courses and 15 units.',
          'Several minors set a higher bar: Aeronautics, Computing and Intelligence, Film and Media and PEP each ask for 6 courses and 18 units.',
          'At most one project or seminar type course may be used toward a minor.',
        ],
        source: 'Minor Programmes handbook · Bulletin 2025-26, Part IV',
        keywords: ['units', 'how many', 'core', 'electives', '15', 'minimum'],
      ),
      FaqEntry(
        question: 'Can courses I already take for my degree count toward a minor?',
        answer:
            'Some of them, up to a hard cap — the rest of the minor has to be extra coursework.',
        bullets: [
          'At most 2 courses and at most 6 units may come from your degree\'s mandatory courses.',
          'Those may be from the General Institutional Requirement (Humanities excluded) or your discipline Core.',
          'No course may count toward two different minors.',
          'No course may count toward two majors and a minor at the same time.',
        ],
        source: 'Minor Programmes handbook',
        keywords: ['overlap', 'double count', 'cdc', 'gir', 'reuse', 'counts'],
      ),
      FaqEntry(
        question: 'What does a minor cost?',
        answer:
            'A fee on top of your normal semester fees, paid in two halves — one on admission to the minor, one on completion.',
        bullets: [
          'The certificate instalment is 6% of the semester tuition fee of the corresponding academic year.',
          'International students pay 3% at the start and 3% on completion instead.',
          'For AY 2022-23 the total was ₹26,000, paid as ₹13,000 + ₹13,000. It is revised each year per Institute norms, so treat that as a ballpark.',
        ],
        source: 'Minor Programmes handbook',
        keywords: ['fee', 'cost', 'price', 'money', 'payment', 'rupees'],
      ),
      FaqEntry(
        question: 'Is there a cut-off to get into a minor?',
        answer:
            'For the popular ones, yes. CG cut-offs exist to stop a department being overwhelmed, not to rank you.',
        bullets: [
          'They are applied selectively — a Finance intake took 270 of over 300 applicants.',
          'Less crowded minors have effectively no barrier.',
          'If a minor you want is not being offered because too few students signed up, you can approach the head of that department — programmes have run for very small groups before.',
        ],
        source: 'Minor Programmes handbook, interview with Dean AUGSD',
        keywords: ['cutoff', 'cut-off', 'cg', 'selection', 'admission', 'competitive'],
      ),
      FaqEntry(
        question: 'Does being in a minor help me get its courses?',
        answer:
            'Yes — students pursuing a minor get priority in registration for the courses that minor requires.',
        bullets: [
          'That matters most for courses which fill up fast, where an ordinary elective registration would miss out.',
          'It applies to the courses the minor needs, not to your registration generally.',
        ],
        source: 'Minor Programmes handbook, student accounts',
        keywords: ['priority', 'registration', 'seats', 'full', 'allotment'],
      ),
      FaqEntry(
        question: 'How do I fit minor courses into my schedule?',
        answer:
            'This is the part that goes wrong. Minor courses are ordinary courses — they run in fixed semesters and carry their own prerequisites, so the sequence has to be planned years ahead.',
        bullets: [
          'Many courses run only in odd or only in even semesters; a prerequisite chain across them can cost you a whole year if taken in the wrong order.',
          'Worked example: Statistical Mechanics needs Quantum Mechanics-1, which runs in even semesters — miss QM-1 in 2-2 and Stat Mech slips to 4-1, colliding with PS-1.',
          'Dual degree students usually clear minor courses in the summer term, but not every course is offered then.',
          'Without a summer term you can finish in 5-1 or 5-2 (the semester with no PS), but only with a shorter thesis and at most three more courses — which rules out a double PS.',
          'On a single degree a minor eats into your Open Elective freedom and adds surplus discipline courses on top of your normal load.',
        ],
        source: 'Minor Programmes handbook, student accounts',
        keywords: ['plan', 'planning', 'prerequisite', 'summer', 'clash', 'odd', 'even', 'workload'],
      ),
      FaqEntry(
        question: 'Why take a minor instead of just taking the same courses as open electives?',
        answer:
            'The coursework can look identical — the difference is that a minor is structured and certified, so it demonstrates a deliberate specialisation rather than a scatter of electives.',
        bullets: [
          'It is worth something at placements, particularly for reaching roles outside your own branch.',
          'It does not compensate for weak performance in your own discipline — a good CGPA in the major still comes first.',
          'Minors are meant to be chosen out of genuine interest; the ones taken for the label tend to become dead weight.',
        ],
        source: 'Minor Programmes handbook, interview with Dean AUGSD',
        keywords: ['opel', 'open elective', 'worth it', 'placement', 'why', 'benefit'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Practice School & Degrees',
    icon: Icons.work_outline,
    entries: [
      FaqEntry(
        question: 'What is Practice School?',
        answer:
            'Practice School is BITS\'s built-in industry immersion, taken as two courses that put you inside a real professional setting.',
        bullets: [
          'PS-I — about two months, in the summer following your second year.',
          'PS-II — about five and a half months, during the final year.',
          'Every integrated first-degree programme has a Practice School option.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['ps', 'ps1', 'ps2', 'internship', 'practice school'],
      ),
      FaqEntry(
        question: 'How does the dual degree scheme work?',
        answer:
            'Dual degree students work toward two first degrees at once, typically taking about 5 to 5½ years — roughly 10 to 11 semesters.',
        bullets: [
          'A single degree normally runs 8 semesters over 4 years.',
          'The modular structure means some students finish faster and some slower.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['dual degree', 'dual', 'second degree'],
      ),
      FaqEntry(
        question: 'How long is Practice School, and can I take courses during it?',
        answer:
            'PS-I runs about 8 weeks and PS-II about 22 weeks. While registered for any PS course you cannot register for any other course at the same time.',
        bullets: [
          'PS-II opens only after every named course, PS-I included, has been cleared.',
          'A substantial part of the summer term is used to fit these durations alongside semester time.',
          'You must be available for the exact dates in the academic calendar, or you may be moved out of the PS option.',
          'At graduation you also receive a Practice School Transcript rating your professional performance.',
        ],
        source: 'Academic Regulations 6.04–6.06a',
        keywords: ['ps', 'ps1', 'ps2', 'practice school', 'duration', 'weeks'],
      ),
      FaqEntry(
        question: 'What happens if I ignore my PS station allotment?',
        answer:
            'You may forfeit the Practice School option entirely, which forces a move to the Thesis or Dissertation route instead.',
        bullets: [
          'Dean PS assigns stations and semesters, and that decision is final even when options are invited.',
          'Dean PS may advance or delay PS-I by a year, or PS-II by a semester.',
          'You are free to leave the PS option for Thesis voluntarily — but before allotment.',
        ],
        source: 'Academic Regulations 6.07–6.10',
        keywords: ['ps station', 'allotment', 'forfeit', 'reject', 'refuse'],
      ),
      FaqEntry(
        question: 'Thesis instead of PS — 9 units or 16 units?',
        answer:
            'A first-degree student choosing Thesis picks between two sizes, and the choice changes what else you must take.',
        bullets: [
          '16-unit Thesis — you cannot be registered for any other course alongside it.',
          '9-unit Thesis — you may take courses concurrently, but must add at least 2 more electives (6+ units), lifting the Open Electives requirement to at least 7 courses and 21 units.',
          'Graduation needs either a 16-unit Thesis, or PS-I (5 units) plus PS-II (20 units).',
          'If you did PS-I and then took a 9-unit Thesis, PS-I can count toward that raised elective requirement.',
          '2026 batch onwards: PS-II is 60 credit hours, a Thesis is 48, and a Reduced Thesis is 27 with two more electives.',
        ],
        source: 'Academic Regulations 6.16(c), 6.16(d)',
        keywords: ['thesis', 'ts', '9 units', '16 units', 'dissertation'],
      ),
      FaqEntry(
        question: 'How does a dual degree actually work day to day?',
        answer:
            'Your two programmes are merged into one composite programme with its own semester pattern — not two degrees run side by side.',
        bullets: [
          'Normally one degree carries Practice School and the other carries Thesis.',
          'Core courses common to both degrees are done only once.',
          'A Discipline Core of one degree cannot be counted as a Discipline Elective of the other.',
          'You cannot finish one degree separately — graduation happens for both together, and both receive the same division.',
        ],
        source: 'Academic Regulations 7.11–7.14',
        keywords: ['dual degree', 'dual', 'composite', 'thesis', 'ps'],
      ),
      FaqEntry(
        question: 'Can I leave the dual degree scheme?',
        answer:
            'Yes — you can apply in writing to Dean AUGS to withdraw, and it is handled as a transfer back to your first degree.',
        bullets: [
          'You cannot do the reverse — dropping the first degree and keeping only the second is not allowed.',
          'Departing from the scheme without permission can get the dual degree cancelled outright.',
        ],
        source: 'Academic Regulations 7.15, 7.16',
        keywords: ['dual degree', 'drop', 'quit', 'withdraw', 'exit'],
      ),
      FaqEntry(
        question: 'Can I transfer to a different programme?',
        answer:
            'Transfers exist between programmes in a tier, between the PS and Thesis options, between dual and single degree, and across tiers — always competitive, and only at the start of a semester.',
        bullets: [
          'Your entire academic record, including CGPA, carries over to the new programme.',
          'Courses that cannot be fitted into the new programme become "unaccounted"; those with grades or NC are frozen and can neither be reused nor repeated.',
          'A transfer is impossible while a sanction from your old situation is unresolved.',
        ],
        source: 'Academic Regulations 7.18–7.21',
        keywords: ['transfer', 'change branch', 'switch', 'branch change'],
      ),
      FaqEntry(
        question: 'What does taking a course on audit actually get me?',
        answer:
            'Audit is for updating your knowledge, not for credit. No degree can be earned through audited courses.',
        bullets: [
          'Even a Satisfactory on audit does not automatically count toward any programme requirement, now or later.',
          'Practice School, Thesis, Dissertation and certain other courses cannot be audited at all.',
          'Courses outside your programme can be taken on audit only, and carry an additional fee.',
        ],
        source: 'Academic Regulations 7.32–7.35',
        keywords: ['audit', 'atc', 'casual', 'credit'],
      ),
      FaqEntry(
        question: 'What are the three tiers of education at BITS?',
        answer:
            'Integrated First Degree programmes, Higher Degree programmes, and Doctoral programmes — designed so all three share structural commonality.',
        bullets: [
          'First degrees are grouped A (B.E. / B.Pharm.), B (M.Sc. sciences) and C (M.Sc. General Studies).',
          'Common courses are taught together regardless of the eventual degree.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['tier', 'structure', 'programmes', 'be', 'msc'],
      ),
    ],
  ),
  FaqCategory(
    title: 'Graduation',
    icon: Icons.workspace_premium_outlined,
    entries: [
      FaqEntry(
        question: 'What do I need to graduate?',
        answer:
            'Six conditions have to be satisfied together for a first or higher degree.',
        bullets: [
          'Cleared every course prescribed for your programme.',
          'Cleared the unit requirements for Thesis, Seminar and Dissertation where applicable.',
          'CGPA of at least 4.50 (first degree) or 5.50 (higher degree).',
          'Remained outside the purview of ACB, or been declared out of it.',
          'Resolved the consequences of any NC report.',
          'No pending case of indiscipline or unfair means, and no outstanding dues.',
        ],
        source: 'Academic Regulations 9.01, 9.03',
        keywords: ['graduate', 'graduation', 'degree', 'requirements'],
      ),
      FaqEntry(
        question: 'How is Distinction or Division decided?',
        answer:
            'Integrated first degree programmes are classified purely on final CGPA.',
        bullets: [
          'Distinction — CGPA 9.00 or above',
          'First Division — 7.00 up to 9.00',
          'Second Division — 4.50 up to 7.00',
          'No division is awarded for diplomas, higher degrees or Ph.D. programmes.',
        ],
        source: 'Academic Regulations 9.04',
        keywords: ['distinction', 'division', 'honours', 'class'],
      ),
    ],
  ),
];

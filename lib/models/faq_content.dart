import 'package:flutter/material.dart';

/// One question: a short lead [answer], [bullets] for specifics, and the
/// governing clause in [source].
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

/// Answers drawn from the Academic Regulations (18th printing, March 2023), the
/// Bulletin 2025-26 and AUGSD's Revised Curriculum 2026 summary. The 2026 batch
/// has its own category. Keep answers to a few lines and cite the clause.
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
          'Maths: Multivariable Calculus, Linear Algebra and Differential Equations, Probability and Statistics',
          'Sciences: Classical and Quantum Waves, Atomic Structures, Biological Sciences, and the Physics and Chemistry labs',
          'Engineering: Electrical Sciences, Engineering Design and Prototyping, Chemical Process Calculations',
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
          'General Institutional Requirement: at least 170, across 20 courses, plus 30 Points of Experience',
          'Discipline core and electives: 136 to 168 for a B.E. or B.S., 172 to 216 for an M.Sc.',
          'Open electives: 36 to 72, across 4 to 8 courses',
          'Practice School or Thesis: 27 to 75',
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
          'STEM: at least 1, like Optimization or Food Chemistry',
          'Computing: at least 1, like Foundations of Data Science',
          'Economics and Management: at least 1, either Principles of Economics or Contemporary Management',
          'Humanities, Arts and Social Sciences (HASS): at least 3',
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
            'Each letter grade is worth this many points. These are used to work out your CGPA.',
        bullets: [
          'A  ·  10  ·  Excellent',
          'A-  ·  9  ·  Very Good',
          'B  ·  8  ·  Good',
          'B-  ·  7  ·  Above Average',
          'C  ·  6  ·  Fair / Average',
          'C-  ·  5  ·  Below Average',
          'D  ·  4  ·  Poor',
          'E  ·  2  ·  Exposed',
        ],
        source: 'Academic Regulations 4.11',
        keywords: ['grade points', 'marks', 'scale'],
      ),
      FaqEntry(
        question: 'How is CGPA actually calculated?',
        answer:
            'It is the average of your grade points in every course where you got a letter grade, with bigger courses counting for more.',
        bullets: [
          'CGPA = Σ(units × grade points) ÷ Σ(units)',
          'Only letter grades count. Reports like NC or W are left out.',
          'It covers every semester and summer term since you joined.',
          '2026 batch onwards: the same formula, with credit hours in place of units.',
        ],
        source: 'Academic Regulations 4.21',
        keywords: ['cg', 'sgpa', 'formula', 'average'],
      ),
      FaqEntry(
        question: 'If I repeat a course, do both grades count?',
        answer:
            'No. The new grade replaces the old one in your CGPA, and the old one stops counting.',
        bullets: [
          'This only happens if you get a letter grade the second time.',
          'If you get a report instead (NC, W or RC), your earlier grade stays.',
        ],
        source: 'Academic Regulations 4.21',
        keywords: ['repeat', 'retake', 'again', 'summer'],
      ),
      FaqEntry(
        question: 'What is NC, and does it hurt my CGPA?',
        answer:
            'NC (Not Cleared) is a report, not a grade. It has no grade points and is left out of your CGPA, so it neither raises nor lowers it.',
        bullets: [
          'You get it when you stayed registered but gave the instructor nothing real to grade you on.',
          'If the course is compulsory, you must register again and get a valid grade.',
          'If it is an elective, you can repeat it or take a different one.',
        ],
        source: 'Academic Regulations 4.19, 4.20',
        keywords: ['not cleared', 'fail', 'zero'],
      ),
      FaqEntry(
        question: 'What do W, RC, I and GA mean?',
        answer:
            'All four are reports, not grades, so none of them changes your CGPA.',
        bullets: [
          'W: you withdrew from the course.',
          'RC: your registration was cancelled.',
          'I: incomplete. It is temporary until you get a real grade.',
          'GA: grade awaited. Your grade is delayed.',
          'With W or RC, your earlier result in that course is used, if you have one.',
        ],
        source: 'Academic Regulations 4.13–4.19',
        keywords: ['withdraw', 'incomplete', 'grade awaited', 'reports'],
      ),
      FaqEntry(
        question: 'Do audit courses count toward CGPA?',
        answer:
            'No. Audited courses are marked Satisfactory or Unsatisfactory. Those are not letter grades, so they are not in your CGPA.',
        source: 'Academic Regulations 4.11',
        keywords: ['audit', 'atc', 'satisfactory'],
      ),
      FaqEntry(
        question: 'Is there a separate CGPA for a minor?',
        answer:
            'Yes. If you are doing a minor in your first degree, you get a separate CGPA for it as well as your degree CGPA.',
        bullets: [
          'Those courses still count towards your degree CGPA in the usual way.',
          "You need at least 4.50 in the minor's courses to get the certificate.",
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
            'Three things are checked at the end of every semester. Missing even one is called an "affliction".',
        bullets: [
          'No more than one E grade in an integrated first degree. In a higher degree, no E grades at all.',
          'CGPA of at least 4.50 (first degree) or 5.50 (higher degree).',
          'You have cleared the courses expected for two-thirds of the semesters you have spent. In other words, you are never taking more than 50% extra time.',
        ],
        source: 'Academic Regulations 5.02',
        keywords: ['minimum', 'affliction', 'requirement', 'standing'],
      ),
      FaqEntry(
        question: 'What is ACB?',
        answer:
            'The Academic Counselling Board (ACB) looks after students who miss the minimum requirements and helps them get back on track.',
        bullets: [
          "While you are under ACB, you can't freely choose, repeat or change courses, or take extra ones.",
          'ACB decides which courses you take each semester and by when.',
          'To be released, you must at least meet the clause 5.02 requirements again in a later semester.',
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
          'One unit is about three hours of work a week, including your own study.',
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
            'Every regular course has at least three graded parts. One of them must be a comprehensive exam (compre) on the whole course at the end of the semester.',
        bullets: [
          'At least 20% must be open book in a first-degree course, and 40% in a higher-degree course.',
          'The tests and assignments are spread evenly through the semester.',
          'The instructor tells you the full plan within one week of classes starting.',
        ],
        source: 'Academic Regulations 4.05, 4.04',
        keywords: ['compre', 'midsem', 'exam', 'evaluation', 'open book'],
      ),
      FaqEntry(
        question: 'Is there a minimum attendance requirement?',
        answer:
            'No. The rules do not set any minimum attendance for taking a test or an exam.',
        bullets: [
          'You are still expected to attend regularly, take your tests and finish your work.',
          "If you take part so little that the instructor can't grade you at all, they may report NC.",
          'If something unexpected happens, you can ask for a make-up or withdraw from the course.',
        ],
        source: 'Academic Regulations 1.17',
        keywords: ['attendance', '75', 'percentage', 'minimum', 'bunk', 'absent'],
      ),
      FaqEntry(
        question: 'I missed a test. Can I get a make-up?',
        answer:
            'Talk to the instructor in charge straight away. If they agree the reason is genuine, they may hold a make-up as close as possible to the original date.',
        bullets: [
          'If you know about it in advance, tell the instructor before the test.',
          'The instructor in charge has the final say on make-ups.',
        ],
        source: 'Academic Regulations 4.07',
        keywords: ['makeup', 'make-up', 'missed', 'absent'],
      ),
      FaqEntry(
        question: 'Do I get to see my evaluated answer scripts?',
        answer:
            'Yes. Papers must be checked quickly, shown to you so you can ask questions, and returned where possible. The results should also be discussed in class.',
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
            'Any of these four will stop you, whatever your grades are.',
        bullets: [
          'You owe money to the Institute, your hostel or any recognised body.',
          'Your grade sheet from the last semester is being withheld.',
          'You had an Incomplete (I) in the semester just before.',
          'You have been barred or asked to stay away that semester.',
          "You must register in person, and it is up to you to do it. Without it you can't attend classes or use Institute facilities.",
        ],
        source: 'Academic Regulations 3.04, 3.09',
        keywords: ['register', 'blocked', 'dues', 'cannot register', 'hold'],
      ),
      FaqEntry(
        question: 'How does a backlog restrict what I can register for?',
        answer:
            'Your backlog comes first. You must register for all of it before you add anything else.',
        bullets: [
          'The order is: backlog, then your prescribed semester courses (PSC), then higher-level or repeat courses.',
          "If you register for only part of your backlog, you can't add anything else that semester.",
          'Dropping goes the other way: higher-level and repeat courses first, then PSC, then backlog.',
          'Your backlog includes courses with no grade, an NC you have not cleared, or a grade too low for the next course that needs it.',
        ],
        source: 'Academic Regulations 3.25 I',
        keywords: ['backlog', 'bl', 'psc', 'order', 'priority', 'first charge'],
      ),
      FaqEntry(
        question: 'What is the difference between a prerequisite and prior preparation?',
        answer:
            "A prerequisite is for one course. Prior preparation is a whole set of earlier courses you must clear before you can take a semester's courses or go for Practice School.",
        bullets: [
          'PS-I normally needs everything from the semesters before it. PS-II needs all named courses, including PS-I.',
          "If you have two or fewer of these left, and they don't affect your Core courses, the DCA may suggest a changed semester plan.",
          'You still have to meet prerequisites in a changed plan.',
        ],
        source: 'Academic Regulations 3.13, 3.14',
        keywords: ['prerequisite', 'prereq', 'prior preparation', 'dca'],
      ),
      FaqEntry(
        question: 'What are PSC, and can I move ahead of them?',
        answer:
            'Your prescribed semester courses (PSC) are the ones listed for your current semester. Courses from later semesters are called higher-level courses.',
        bullets: [
          'You can choose differently where the rules allow it, but it is your responsibility.',
          'If you plan it, you can graduate earlier or later than the Bulletin shows.',
          'If you go faster or slower than usual, make sure you still meet clause 5.02. A Registration Advisor can help you plan.',
        ],
        source: 'Academic Regulations 3.21–3.23',
        keywords: ['psc', 'higher level', 'early', 'graduate early', 'pace'],
      ),
      FaqEntry(
        question: 'Can I take a course from outside my own discipline?',
        answer:
            'Yes, as an elective. Apart from the usual prerequisites, these rules apply.',
        bullets: [
          "For another degree's Discipline course, you need the prior preparation for your own third year, first semester.",
          'For a higher-degree course in your own discipline, you must have cleared your first set of Discipline Core courses, usually from second year.',
          "You can't take a course if you are considered over-prepared or under-prepared for it.",
        ],
        source: 'Academic Regulations 3.15, 3.18',
        keywords: ['other discipline', 'outside', 'pool', 'higher degree course'],
      ),
      FaqEntry(
        question: 'Does my timetable have to be clash-free to register?',
        answer:
            "Yes. Your final set of courses for the semester can't have any timetable clash.",
        bullets: [
          'If a backlog course clashes with a prescribed one, the Dean decides which ones you take.',
          'If a course you must take is no longer offered, the Dean picks a similar one with the same units.',
        ],
        source: 'Academic Regulations 3.19, 3.20, 3.25 I(d)',
        keywords: ['clash', 'conflict', 'timetable', 'overlap'],
      ),
      FaqEntry(
        question: 'Can I swap or drop a course after registering?',
        answer:
            'Yes, but swapping and dropping have different deadlines, and you have to apply for them yourself.',
        bullets: [
          'Substitution (swapping one course for another): within 2 weeks of the semester starting, or 1 week in the summer term.',
          'Withdrawal (dropping it): apply within 10 weeks of the semester starting, or 5 weeks in the summer term.',
          'A withdrawal shows as W and does not change your CGPA.',
          'In exceptional cases, the Dean may let you withdraw from any or all of your courses.',
        ],
        source: 'Academic Regulations 3.26',
        keywords: ['drop', 'withdraw', 'substitute', 'swap', 'deadline', 'add drop'],
      ),
      FaqEntry(
        question: 'Can I repeat a course I already passed to improve my grade?',
        answer:
            'Yes, if there is room and the course is part of your current programme.',
        bullets: [
          'The new grade replaces the old one in your CGPA.',
          "You can't do this once you have met the graduation requirements, or only have PS or Thesis/Seminar left.",
          'This does not apply to Practice School, Thesis, Seminar, Internship or project courses.',
          "You can't fill a whole semester with only repeats.",
        ],
        source: 'Academic Regulations 3.25 II',
        keywords: ['repeat', 'improve', 'grade improvement', 'retake'],
      ),
      FaqEntry(
        question: 'Do I have to take electives in the listed semester?',
        answer:
            'No. You can take an elective earlier or later than the semester it is listed in. Planning all of them is up to you.',
        source: 'Academic Regulations 3.25 IV',
        keywords: ['electives', 'order', 'sequence', 'plan'],
      ),
      FaqEntry(
        question: 'How does the summer term work?',
        answer:
            'Summer term is a fast eight-week term. You can use it to catch up or get ahead.',
        bullets: [
          '2025 batch and earlier: at most 3 courses, totalling no more than 10 units.',
          '2026 batch onwards: at most 30 credit hours.',
          "Some courses, such as Practice School II, Thesis and Dissertation, can't be done in it.",
        ],
        source: 'Academic Regulations 1.02, 1.03',
        keywords: ['summer', 'st', 'term', 'accelerated'],
      ),
      FaqEntry(
        question: 'Is a summer course guaranteed to run?',
        answer:
            'No. Summer courses are mainly for students who can graduate that term. Others can join if there is room, but a course can be cancelled if the students it was opened for withdraw.',
        bullets: [
          'To take a higher-level course in summer, you need no backlog, or only one course that you can take at the same time.',
        ],
        source: 'Academic Regulations 7.06, 7.07',
        keywords: ['summer', 'cancelled', 'guaranteed'],
      ),
      FaqEntry(
        question: 'How many courses and units does my degree need in total?',
        answer:
            'If you joined in 2025 or earlier, an integrated first degree needs at least 42 courses and 144 units, in three groups, plus Practice School or Thesis.',
        bullets: [
          'General Institutional Requirement: 51 to 54 units across 19 to 22 courses.',
          'Discipline requirement (Core + Electives): 57 to 60 units across 15 to 20 courses.',
          'Open Electives: 15 to 27 units across 5 to 9 courses.',
          'PS-I and PS-II together are 25 units. If you do a Thesis instead, it is 9 to 20 units.',
          'You need the minimum in every group as well as the overall total.',
          '2026 batch onwards: normally 399 to 450 credit hours for a B.E. See 2026 Batch Onwards.',
        ],
        source: 'Bulletin 2025-26, Part IV',
        keywords: ['units', 'total', 'requirement', 'how many', 'graduation', '144'],
      ),
      FaqEntry(
        question: 'What makes up the General Institutional Requirement?',
        answer:
            'The General Institutional Requirement (GIR) is the set of courses every first-degree student takes, whatever their branch.',
        bullets: [
          'Humanities Electives: 8 units, 3 courses',
          'Science Foundation: 9 units, 3 courses',
          'Mathematics Foundation: 12 units, 4 courses',
          'Engineering Foundation: 6 units, 2 courses',
          'Technical Arts: 10 units, 4 courses',
          'General Awareness / Professional: 6 to 9 units, 3 to 6 courses',
          'In a dual degree, you do the GIR only once.',
          'These are for the 2025 batch and earlier. 2026 batch onwards: 20 courses, at least 170 credit hours, and 30 Points of Experience.',
        ],
        source: 'Bulletin 2025-26, Part IV',
        keywords: ['gir', 'general institutional', 'foundation', 'technical arts'],
      ),
      FaqEntry(
        question: 'How many electives do I need?',
        answer:
            'If you joined in 2025 or earlier, at least 12 elective courses, spread across these three types.',
        bullets: [
          'Humanities electives (HUEL), discipline electives (DEL) and open electives (OPEL).',
          'You can use them to go deeper into your own subject or to explore another one.',
          '2026 batch onwards, for a B.E.: 4 to 6 discipline electives, 4 to 8 open electives and at least 6 restricted electives.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['electives', 'huel', 'del', 'open elective'],
      ),
      FaqEntry(
        question: 'What happens if I take courses out of order?',
        answer:
            'Courses should be taken in the order given in the Bulletin. If you fall behind that order you build up a backlog, which the rules expect you to clear quickly.',
        bullets: [
          'If you leave it, you can feel like you are moving ahead while losing time overall.',
          'A large backlog puts you under ACB.',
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
            'A minor lets you study a second area in depth alongside your degree. You get a separate certificate for it.',
        bullets: [
          'Twenty-three exist: Aeronautics, Biomedical Engineering, Computational Economics, Computational Mechanics, Computing and Intelligence, Data Science, Data Science in Climate and Health, English Studies, Entrepreneurship, Film and Media, Finance, Management, Materials Science and Engineering, Nanoscience and Nanobiotechnology, Philosophy Economics and Politics, Physics, Public Policy, Quantum Information and Technologies, Robotics and Automation, Semiconductor Devices and Technology, Supply Chain Analytics, Tissue Engineering, Water and Sanitation.',
          'Which ones run depends on your campus, but new minors and rule changes apply to all three.',
          'You need its core courses, its electives, and at least 4.50 in them.',
        ],
        source: 'Bulletin 2025-26, Part II · Regulations 9.01a',
        keywords: ['minor', 'specialisation', 'specialization', 'list'],
      ),
      FaqEntry(
        question: 'How do I actually get a minor, start to finish?',
        answer:
            'You declare at the end of your 2nd year, pay for it, complete the coursework, then apply for the certificate.',
        bullets: [
          'Declare your minor at the end of your 2nd year, so think about it during that year.',
          'There is a fee, paid in two parts.',
          'When you have finished the courses, apply for the certificate. It is checked before you get it.',
          'You get the certificate only when you finish your degree, never before.',
        ],
        source: 'Minor Programmes handbook, Students\' Academic Cell',
        keywords: ['declare', 'apply', 'certificate', 'process', 'when'],
      ),
      FaqEntry(
        question: 'How many courses and units does a minor need?',
        answer:
            'At least 5 courses and 15 units, split between core and electives. Some minors need more.',
        bullets: [
          'Minor Core: at most 4 courses, at most 12 units.',
          'Minor Electives: at least 2 courses, at least 6 units.',
          'Total: at least 5 courses and 15 units.',
          'Aeronautics, Computing and Intelligence, Film and Media, and PEP each need 6 courses and 18 units. Data Science in Climate and Health needs 6 courses and 17 units.',
          'Only one project or seminar course can count towards a minor.',
        ],
        source: 'Minor Programmes handbook · Bulletin 2025-26, Part IV',
        keywords: ['units', 'how many', 'core', 'electives', '15', 'minimum'],
      ),
      FaqEntry(
        question: 'Can courses I already take for my degree count toward a minor?',
        answer:
            'Some of them, up to a limit. The rest of the minor has to be extra courses.',
        bullets: [
          "At most 2 courses and 6 units can come from your degree's compulsory courses.",
          'They can be from the General Institutional Requirement (not Humanities) or your discipline Core.',
          "A course can't count towards two minors.",
          "A course can't count towards two majors and a minor at the same time.",
        ],
        source: 'Minor Programmes handbook',
        keywords: ['overlap', 'double count', 'cdc', 'gir', 'reuse', 'counts'],
      ),
      FaqEntry(
        question: 'What does a minor cost?',
        answer:
            'It is paid on top of your semester fees, in two halves: one when you join the minor and one when you finish.',
        bullets: [
          'In 2025-26 it is ₹32,000: ₹16,000 when you are admitted to the minor and ₹16,000 when you finish. It goes up over the years.',
          "International students pay 3% of that year's semester tuition fee at the start and 3% on completion instead.",
        ],
        source: 'Bulletin 2025-26, Part III',
        keywords: ['fee', 'cost', 'price', 'money', 'payment', 'rupees'],
      ),
      FaqEntry(
        question: 'Is there a cut-off to get into a minor?',
        answer:
            "For the popular ones, yes. The CG cut-off is there so a department doesn't get more students than it can handle.",
        bullets: [
          'Even then, many get in: Finance once took 270 of over 300 applicants.',
          'Less popular minors have almost no cut-off.',
          "If a minor isn't running because too few students signed up, talk to the head of that department. Some have run for very small groups.",
        ],
        source: 'Minor Programmes handbook, interview with Dean AUGSD',
        keywords: ['cutoff', 'cut-off', 'cg', 'selection', 'admission', 'competitive'],
      ),
      FaqEntry(
        question: 'Does being in a minor help me get its courses?',
        answer:
            'Yes. You get priority when registering for the courses your minor needs.',
        bullets: [
          'This helps most with courses that fill up fast.',
          "It only covers the minor's courses, not the rest of your registration.",
        ],
        source: 'Minor Programmes handbook, student accounts',
        keywords: ['priority', 'registration', 'seats', 'full', 'allotment'],
      ),
      FaqEntry(
        question: 'How do I fit minor courses into my schedule?',
        answer:
            'Plan early. Minor courses run in fixed semesters and have their own prerequisites, so you may need to plan years ahead.',
        bullets: [
          'Many courses run only in odd or only in even semesters. Taking them in the wrong order can cost you a year.',
          'Example: Statistical Mechanics needs Quantum Mechanics-1, which runs in even semesters. If you miss QM-1 in 2-2, Stat Mech moves to 4-1 and clashes with PS-1.',
          'Dual degree students usually take minor courses in the summer term, but not every course runs then.',
          "Without a summer term, you can finish in 5-1 or 5-2 (the semester with no PS). That only works with a shorter thesis and at most three more courses, so you can't do a double PS.",
          'In a single degree, a minor uses up some of your Open Electives and adds extra courses to your normal load.',
        ],
        source: 'Minor Programmes handbook, student accounts',
        keywords: ['plan', 'planning', 'prerequisite', 'summer', 'clash', 'odd', 'even', 'workload'],
      ),
      FaqEntry(
        question: 'Why take a minor instead of just taking the same courses as open electives?',
        answer:
            'The courses can be the same. The difference is that a minor is planned around one area and you get a certificate that shows it.',
        bullets: [
          'It can help in placements, mostly for roles outside your own branch.',
          "It won't make up for a weak CGPA in your own branch.",
          'Pick one because the subject interests you. It is hard to keep going if you only want the title.',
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
            'Practice School is where you work at a real company or organisation as part of your degree. It is taken as two courses.',
        bullets: [
          'PS-I: about two months, in the summer following your second year.',
          'PS-II: about five and a half months, during the final year.',
          'Every integrated first-degree programme has a Practice School option.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['ps', 'ps1', 'ps2', 'internship', 'practice school'],
      ),
      FaqEntry(
        question: 'How does the dual degree scheme work?',
        answer:
            'You study for two first degrees at once. It usually takes 5 to 5½ years, or about 10 to 11 semesters.',
        bullets: [
          'A single degree normally runs 8 semesters over 4 years.',
          'Some students finish faster and some slower.',
        ],
        source: 'Bulletin 2025-26, Part II',
        keywords: ['dual degree', 'dual', 'second degree'],
      ),
      FaqEntry(
        question: 'How long is Practice School, and can I take courses during it?',
        answer:
            "PS-I is about 8 weeks and PS-II about 22 weeks. You can't take any other course while you are on PS.",
        bullets: [
          'You can go for PS-II only after you clear every named course, including PS-I.',
          'PS also uses a large part of the summer term.',
          'You must be free on the exact dates in the academic calendar, or you may be moved out of PS.',
          'When you graduate, you also get a Practice School Transcript that rates your work.',
        ],
        source: 'Academic Regulations 6.04–6.06a',
        keywords: ['ps', 'ps1', 'ps2', 'practice school', 'duration', 'weeks'],
      ),
      FaqEntry(
        question: 'What happens if I ignore my PS station allotment?',
        answer:
            'You may lose the Practice School option completely and have to do a Thesis or Dissertation instead.',
        bullets: [
          'Dean PS decides your station and semester. The decision is final, even if you were asked for your choices.',
          'Dean PS can move PS-I by a year, or PS-II by a semester, earlier or later.',
          'You can choose to switch from PS to Thesis, but only before stations are allotted.',
        ],
        source: 'Academic Regulations 6.07–6.10',
        keywords: ['ps station', 'allotment', 'forfeit', 'reject', 'refuse'],
      ),
      FaqEntry(
        question: 'Thesis instead of PS: 9 units or 16 units?',
        answer:
            'In a first degree you can pick either size, and it changes what else you must take.',
        bullets: [
          "16-unit Thesis: you can't take any other course with it.",
          '9-unit Thesis: you can take other courses with it, but you need at least 2 more electives (6+ units). Your Open Electives then become at least 7 courses and 21 units.',
          'To graduate you need either a 16-unit Thesis, or PS-I (5 units) plus PS-II (20 units).',
          'If you did PS-I and then a 9-unit Thesis, PS-I can count towards those extra electives.',
          '2026 batch onwards: PS-II is 60 credit hours, a Thesis is 48, and a Reduced Thesis is 27 with two more electives.',
        ],
        source: 'Academic Regulations 6.16(c), 6.16(d)',
        keywords: ['thesis', 'ts', '9 units', '16 units', 'dissertation'],
      ),
      FaqEntry(
        question: 'How does a dual degree actually work day to day?',
        answer:
            'Your two degrees are combined into one programme with its own semester plan.',
        bullets: [
          'Usually you do Practice School for one degree and a Thesis for the other.',
          'You take Core courses that both degrees share only once.',
          "A Discipline Core course of one degree can't count as a Discipline Elective of the other.",
          "You can't finish one degree on its own. You graduate from both together, with the same division.",
        ],
        source: 'Academic Regulations 7.11–7.14',
        keywords: ['dual degree', 'dual', 'composite', 'thesis', 'ps'],
      ),
      FaqEntry(
        question: 'Can I leave the dual degree scheme?',
        answer:
            'Yes. Apply in writing to Dean AUGS. It is treated as a transfer back to your first degree.',
        bullets: [
          "You can't drop the first degree and keep only the second.",
          'If you leave without permission, your dual degree can be cancelled.',
        ],
        source: 'Academic Regulations 7.15, 7.16',
        keywords: ['dual degree', 'drop', 'quit', 'withdraw', 'exit'],
      ),
      FaqEntry(
        question: 'Can I transfer to a different programme?',
        answer:
            'Yes, but it is always competitive and happens only at the start of a semester. You can move between programmes in the same tier or another tier, between PS and Thesis, and between dual and single degree.',
        bullets: [
          'Your whole academic record comes with you, including your CGPA.',
          'Courses that don\'t fit the new programme become "unaccounted". If they have a grade or an NC, you can\'t use them or repeat them.',
          "You can't transfer while a penalty from your earlier situation is still open.",
        ],
        source: 'Academic Regulations 7.18–7.21',
        keywords: ['transfer', 'change branch', 'switch', 'branch change'],
      ),
      FaqEntry(
        question: 'What does taking a course on audit actually get me?',
        answer:
            "You learn the subject, but get no credit. Audited courses can't earn you a degree.",
        bullets: [
          'Even a Satisfactory does not automatically count towards any requirement, now or later.',
          "You can't audit Practice School, Thesis, Dissertation and some other courses.",
          'Courses outside your programme can only be taken on audit, and cost extra.',
        ],
        source: 'Academic Regulations 7.32–7.35',
        keywords: ['audit', 'atc', 'casual', 'credit'],
      ),
      FaqEntry(
        question: 'What are the three tiers of education at BITS?',
        answer:
            'Integrated First Degree, Higher Degree and Doctoral programmes. All three are built on a similar structure.',
        bullets: [
          'First degrees are grouped A (B.E. / B.Pharm.), B (M.Sc. sciences) and C (M.Sc. General Studies).',
          'Shared courses are taught together, whichever degree you are doing.',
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
            'You need all six of these, for a first or a higher degree.',
        bullets: [
          'You have cleared every course in your programme.',
          'You have the units for Thesis, Seminar and Dissertation, if they apply to you.',
          'CGPA of at least 4.50 (first degree) or 5.50 (higher degree).',
          'You are not under ACB, or ACB has released you.',
          'You have dealt with any NC report.',
          'You have no open discipline or unfair means case, and no unpaid dues.',
        ],
        source: 'Academic Regulations 9.01, 9.03',
        keywords: ['graduate', 'graduation', 'degree', 'requirements'],
      ),
      FaqEntry(
        question: 'How is Distinction or Division decided?',
        answer:
            'For integrated first degrees, it depends only on your final CGPA.',
        bullets: [
          'Distinction: CGPA 9.00 or above',
          'First Division: 7.00 up to 9.00',
          'Second Division: 4.50 up to 7.00',
          'No division is awarded for diplomas, higher degrees or Ph.D. programmes.',
        ],
        source: 'Academic Regulations 9.04',
        keywords: ['distinction', 'division', 'honours', 'class'],
      ),
    ],
  ),
];

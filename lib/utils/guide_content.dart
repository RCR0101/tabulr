import 'package:flutter/material.dart';

import '../widgets/app_destinations.dart';
import '../widgets/app_tools.dart';
import 'page_info_helper.dart';

enum GuideVisual {
  weekGrid,
  agenda,
  courseCards,
  coursesTab,
  clashes,
  stats,
  generatorResult,
  rankingImportance,
  examTimeline,
  examDates,
  academicCalendar,
  cgpaTrajectory,
  bugStatuses,
}

class GuideTopic {
  const GuideTopic({
    required this.title,
    required this.anchor,
    required this.icon,
    required this.lead,
    this.pageInfo,
    this.steps = const [],
    this.visuals = const [],
    this.keywords = const [],
  });

  final String title;

  final String anchor;

  final IconData icon;
  final String lead;

  final PageInfo? pageInfo;

  final List<String> steps;
  final List<GuideVisual> visuals;

  final List<String> keywords;

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return title.toLowerCase().contains(q) ||
        lead.toLowerCase().contains(q) ||
        steps.any((s) => s.toLowerCase().contains(q)) ||
        keywords.any((k) => k.toLowerCase().contains(q)) ||
        (pageInfo?.features.any(
              (f) => '${f.label} ${f.description}'.toLowerCase().contains(q),
            ) ??
            false);
  }
}

class GuideSection {
  const GuideSection({
    required this.title,
    required this.anchor,
    required this.icon,
    required this.blurb,
    required this.topics,
  });

  final String title;
  final String anchor;
  final IconData icon;
  final String blurb;
  final List<GuideTopic> topics;
}

List<GuideTopic> get guideTopics => [
  for (final section in guideSections) ...section.topics,
];

GuideTopic? guideTopicAt(String anchor) {
  for (final topic in guideTopics) {
    if (topic.anchor == anchor) return topic;
  }
  return null;
}

String? guideAnchorForScreen(DrawerScreen screen) => switch (screen) {
  DrawerScreen.timetables => 'your-timetables',
  DrawerScreen.calendar => 'calendar',
  DrawerScreen.freeSlotFinder => 'free-slots',
  DrawerScreen.cgpaCalculator => 'cgpa',
  DrawerScreen.examSeating => 'exam-seating',
  DrawerScreen.acadDrives => 'acad-drives',
  DrawerScreen.profChambers => 'professors',
  DrawerScreen.announcements => 'announcements',
  DrawerScreen.minors => 'minors',
  DrawerScreen.faq => 'academic-faq',
  DrawerScreen.bugReport => 'bug-reports',
  DrawerScreen.admin => null,
};

String? guideAnchorForTool(AppTool tool) => switch (tool) {
  AppTool.sampleTimetables => 'sample-timetables',
  AppTool.trimTimetable => 'trim',
  AppTool.courseGuide => 'course-guide',
  AppTool.courseCatalog => 'course-catalog',
  AppTool.degreeAudit => 'degree-audit',
  AppTool.electives => 'electives',
  AppTool.minors => 'minors',
  AppTool.profChambers => 'professors',
  AppTool.compareTimetables => 'comparing',
  AppTool.credits => 'credits-page',
  AppTool.profile => 'profile',
  AppTool.guide => 'this-guide',
};

final List<GuideSection> guideSections = [
  GuideSection(
    title: 'Getting started',
    anchor: 'start',
    icon: Icons.play_circle_outline,
    blurb: 'What Tabulr is, and how to find your way around it.',
    topics: [
      const GuideTopic(
        title: 'What Tabulr is',
        anchor: 'what-is-tabulr',
        icon: Icons.calendar_month_rounded,
        lead:
            "Tabulr is a free, open-source academic companion for BITS Pilani students across Pilani, Goa and Hyderabad. Build a clash-free timetable from the course catalogue, plan your academic record, and find exam rooms, resources and course updates. Some previously loaded data is cached locally; signing in, fresh data, sharing, resources and community features need a connection.",
        steps: [
          'Pick your campus, then build a timetable (or auto-generate one) from the course catalogue.',
          'Tabulr checks every clash for you, including exam dates months out.',
          'Plan your CGPA, minors and electives, share and export, all from the same data.',
          'Look up exam rooms, professors, and crowd-sourced notes and announcements for your courses.',
        ],
        keywords: ['about', 'what is this', 'intro', 'overview', 'bits'],
      ),
      const GuideTopic(
        title: 'Signing in and picking a campus',
        anchor: 'signing-in',
        icon: Icons.login,
        lead:
            "Public lookups such as Electives, Exam Seating and Academic Rules are available without an account. Sign in with Google to save and sync your timetables and academic record. Guest timetables are saved in this browser only, so clearing browser data or switching devices loses them. Export anything you want to keep. Choose the correct campus before planning.",
        steps: [
          "Sign in, then choose your campus from the selector on My timetables.",
          "Set your ID, branch and semester in Profile to prefill planning tools.",
          "Keep an exported .tt backup of guest work; do not treat the guest editor as cloud storage.",
        ],
        keywords: [
          'google',
          'log in',
          'account',
          'guest',
          'campus',
          'pilani',
          'goa',
          'hyderabad',
        ],
      ),
      const GuideTopic(
        title: 'Finding your way around',
        anchor: 'finding-your-way',
        icon: Icons.explore_outlined,
        lead:
            "The app is organised into Timetables, Degree, Week & Exams and Explore. The tabs within each workspace keep related tools together, without mixing their data or changing what they do. Help & support lives in the desktop sidebar and the mobile More menu. Search with Ctrl+K or Cmd+K to jump to a feature, action or guide topic.",
        steps: [
          "Timetables: your saved and archived weeks, plus generated samples. Compare remains a timetable action.",
          "Degree: CGPA Calculator, Curriculum, Electives, Minors and Degree Audit.",
          "Week & Exams: Exam Seating, Calendar, Free Time and, for eligible Hyderabad accounts, Updates.",
          "Explore: Acad Drives, Course Catalog and Faculty.",
          "Help & support: Using Tabulr, Academic Rules, Report a Problem and About.",
          "Search with Ctrl+K or Cmd+K using prefixes (> actions, ? guides, @ saved plans & courses) or tap any filter chip.",
          "Page info opens a short explanation and a link to its full guide topic. Guided tours are available on selected screens, not every page.",
        ],
        keywords: [
          'navigation',
          'command palette',
          'shortcut',
          'search',
          'sidebar',
          'menu',
          'tutorial',
          'onboarding',
        ],
      ),
    ],
  ),
  GuideSection(
    title: 'Building a timetable',
    anchor: 'build',
    icon: Icons.grid_view_rounded,
    blurb: 'From an empty grid to a clash-free week you can share and export.',
    topics: [
      GuideTopic(
        title: 'Your timetables',
        anchor: 'your-timetables',
        icon: Icons.schedule,
        lead:
            "My timetables is your plan library. Each card surfaces its courses, credit load, last update and workload before you open the editor. New, Import and Compare sit beside the list heading; campus and sorting stay in the slim toolbar below. Rename, duplicate or delete from a card menu or swipe shortcut. Choose Custom Order to reveal drag handles. Past-semester plans remain grouped under archives.",
        pageInfo: PageInfoHelper.timetableList,
        keywords: [
          'home',
          'list',
          'my timetables',
          'duplicate',
          'rename',
          'delete',
          'swipe',
        ],
      ),
      GuideTopic(
        title: 'The editor',
        anchor: 'the-editor',
        icon: Icons.edit_calendar_outlined,
        lead:
            'The editor is one scheduling workspace: the course browser sits '
            'beside the timetable on desktop and opens from the bottom dock on '
            'mobile. Use Catalog to find sections; My Plan keeps selected '
            'courses and their exam schedule together. Save state, undo and '
            'redo live in the editor header, while view controls stay directly '
            'above the grid. Tabulr asks before leaving with unsaved changes.',
        pageInfo: PageInfoHelper.timetableCreator,
        visuals: [GuideVisual.weekGrid],
        keywords: ['grid', 'week', 'edit', 'undo', 'redo', 'save'],
      ),
      const GuideTopic(
        title: 'Week, day and how it looks',
        anchor: 'views',
        icon: Icons.view_week_outlined,
        lead:
            'The same classes, laid out your way. Week puts hours down the '
            'side and days across, like the printed timetable. Day rows flips '
            'it. Agenda lists every class in order. On a phone, Day opens on '
            'today and you swipe to the next; your choice there does not change '
            'the layout on your computer. You can also '
            'set how tall the rows are and which details each block shows, so a '
            'dense week stays readable.',
        visuals: [GuideVisual.agenda],
        steps: [
          'Layout: Week, Day rows or Agenda, and Day on a phone.',
          'Size: compact through extra large, or "fit" to get the whole week on one screen.',
          'Fields: hide the room or the instructor when blocks get crowded.',
        ],
        keywords: [
          'layout',
          'vertical',
          'horizontal',
          'agenda',
          'day',
          'today',
          'size',
          'compact',
          'fit',
          'display',
          'mobile',
        ],
      ),
      GuideTopic(
        title: 'Adding courses',
        anchor: 'adding-courses',
        icon: Icons.add_circle_outline,
        lead:
            'Add / Replace opens the full course catalogue for your campus. Search '
            'by code or by name, open a course, and pick the lecture, tutorial '
            'and practical sections you want. Sections that would clash with '
            'what you already have are marked before you pick them, so you are '
            'not fixing a mistake afterwards.',
        steps: [
          'Tap Add / Replace in the editor.',
          'Search for the course code (CS F211) or part of its title.',
          'Point at a section to see it on your week before adding it. On a phone, tap the section.',
          'Pick one section of each type the course requires (L, T, P).',
          'Anything left half-picked is flagged on the grid until you finish it.',
        ],
        visuals: [GuideVisual.courseCards],
        pageInfo: PageInfoHelper.addSwap,
        keywords: [
          'add',
          'course',
          'section',
          'catalog',
          'catalogue',
          'search',
          'lecture',
          'tutorial',
          'practical',
          'lab',
        ],
      ),
      GuideTopic(
        title: 'Replacing a course or section',
        anchor: 'swapping-sections',
        icon: Icons.swap_horiz,
        lead:
            "Replace one helps when a section fills up at registration, or when you want a different course. It lists the options that work, starting with the ones that change least. An option may move sections of up to two other courses; it lists each one and shows the new week before you use it.",
        steps: [
          "Open Add / Replace, choose Replace one and pick the course.",
          "Section is full: say which of your sections is full. If an option is full as well, tap Full too.",
          "Swap the course: search, or pick from electives. Courses that fit your week come first.",
          "Tap the bookmark on a course to save it as a backup. Backups stay at the top, in the order you saved them.",
          "Open What should stay the same? to keep free days or instructors, or to stop a course from moving.",
          "Tap an option to see the new week, then Use this week, then save. Undo works as usual.",
          "An option moves at most two other sections, so finding none does not prove that no timetable works.",
        ],
        pageInfo: PageInfoHelper.quickReplace,
        keywords: [
          'swap',
          'replace',
          'section full',
          'closed',
          'change section',
          'quick replace',
        ],
      ),
      const GuideTopic(
        title: 'Clashes',
        anchor: 'clashes',
        icon: Icons.warning_amber_rounded,
        lead:
            'Two kinds of collision matter and Tabulr checks both. A class '
            'clash is two sections in the same hour on the same day; that one '
            'is obvious the moment you see the grid. An exam clash is two '
            'papers in the same slot months later, which is the one that '
            'actually catches people out. Tabulr also stops you picking two '
            'sections of the same course, and warns when a compre and a class '
            'collide.',
        visuals: [GuideVisual.clashes],
        steps: [
          'Red: a real conflict; the combination will not work.',
          'Amber: worth knowing about, but you can proceed.',
          'The banner stays collapsed to one line so the grid keeps its space; tap it for the detail.',
        ],
        keywords: [
          'clash',
          'conflict',
          'overlap',
          'exam clash',
          'midsem',
          'compre',
          'same course',
          'error',
          'warning',
        ],
      ),
      const GuideTopic(
        title: 'Units and credit hours',
        anchor: 'credits',
        icon: Icons.schedule_outlined,
        lead:
            'Which number you count in depends on when you joined. The 2026 '
            'batch onwards registers in credit hours; the 2025 batch and '
            'earlier register in units. A timetable counts one way or the '
            'other, never both, so pick yours with the toggle and Tabulr '
            'will only offer courses that are on offer that way. It also '
            'keeps a running total against the semester cap, so you know when '
            'you are overloaded before registration tells you.',
        visuals: [GuideVisual.coursesTab],
        keywords: [
          'credits',
          'credit hours',
          'units',
          '2026 batch',
          'cap',
          'overload',
          'contact hours',
        ],
      ),
      const GuideTopic(
        title: 'Reading the week at a glance',
        anchor: 'stats',
        icon: Icons.insights_outlined,
        lead:
            'Stats shows your week as one strip per day, with your classes and '
            'the gaps between them, and the other sections that fit. '
            'Tabulr does not decide which week is better: pick what matters to '
            'you, such as finishing earlier or having more breaks, and the '
            'closest matches come first. Point at an option, or tap it on a '
            'phone, to see that week. The Exams tab lists your exams with the '
            'free days before each one.',
        steps: [
          'Open Stats from the editor toolbar, or from a timetable card.',
          'Pick what matters to you. Tabulr remembers it on this device.',
          'Look at an option on the week, then choose Switch. Undo puts it back.',
          'Check that the section has seats left before you register.',
        ],
        visuals: [GuideVisual.stats],
        keywords: [
          'stats',
          'insights',
          'load',
          'free day',
          'contact hours',
          'gaps',
          'earliest',
        ],
      ),
      GuideTopic(
        title: 'Auto-generate',
        anchor: 'auto-generate',
        icon: Icons.auto_awesome_mosaic,
        lead:
            'Tell Tabulr which courses you need and what a good week looks like '
            'to you, and it builds the options. You can cap hours per day, '
            'block out mornings or evenings, avoid particular instructors or '
            'lab slots, and say which of those matter most. Results come back '
            'ranked, and none of them clash. That part is not negotiable.',
        steps: [
          'Pick the courses you must take.',
          'Set your constraints: max hours a day, slots to avoid, instructors to prefer or avoid.',
          'Say what matters most: a free day, late starts, short days.',
          'Generate, then flip through the ranked options and keep one.',
          'Open Why this rank to inspect the explanation, or Protect strength to preserve an advantage while refining.',
          'If hard constraints produce no matches, review the offered relaxation actions. The app only relaxes what you choose.',
        ],
        visuals: [GuideVisual.generatorResult, GuideVisual.rankingImportance],
        pageInfo: PageInfoHelper.generator,
        keywords: [
          'generate',
          'auto',
          'generator',
          'constraints',
          'optimise',
          'optimize',
          'ranking',
          'avoid',
          'free day',
        ],
      ),
      GuideTopic(
        title: 'Trim to fit',
        anchor: 'trim',
        icon: Icons.content_cut,
        lead:
            'For when you have added more than you can register for. Trim to '
            'Fit takes an overloaded timetable and works out which courses to '
            'drop to get under the cap, keeping the ones you mark as '
            'non-negotiable and losing as little as it can.',
        pageInfo: PageInfoHelper.trimTimetable,
        keywords: [
          'trim',
          'drop',
          'overload',
          'too many credits',
          'cut',
          'fit',
        ],
      ),
      GuideTopic(
        title: 'Sample timetables',
        anchor: 'sample-timetables',
        icon: Icons.calendar_view_week,
        lead:
            "Sample Timetables starts with CDC selection directly on the page: choose your branch, semester and optional second branch, then answer any core-course choices. Tabulr generates and ranks clash-free options from the published package; these are generated results, not fixed templates. After generation, Change reopens a prefilled dialog so you can try another package without repeating the setup from memory.",
        steps: [
          'Choose the branch and semester in the setup card, then generate samples.',
          'If a CDC slot offers alternatives, select the course you actually take.',
          'Swipe through the ranked results and open Use this sample on the one you want.',
          'Add it to the current editor, save it as a new timetable, or explicitly replace a saved plan.',
          'Use Change after generation to reopen the current CDC selection in a dialog.',
        ],
        pageInfo: PageInfoHelper.sampleTimetables,
        keywords: [
          'sample',
          'template',
          'first year',
          'cdc',
          'starter',
          'preset',
          'change branch',
          'ranked timetable',
        ],
      ),
      const GuideTopic(
        title: 'Sharing and importing',
        anchor: 'sharing',
        icon: Icons.share,
        lead:
            'Every timetable can be turned into a short code and a link. Send '
            'either to a friend and they get a copy of your week in one tap; '
            'they can edit theirs without touching yours. Pasting a link or a '
            'bare code both work, so it does not matter which one they sent.',
        steps: [
          'Share from the editor to get a link like tabulr.net/s/ABC123.',
          'On the other end, Import and paste the link or the code.',
          'The copy is theirs. Later edits on either side stay separate.',
        ],
        keywords: ['share', 'code', 'link', 'import', 'friend', 'send', 'copy'],
      ),
      const GuideTopic(
        title: 'Exporting',
        anchor: 'exporting',
        icon: Icons.download,
        lead:
            'Three ways out. A PNG image of the grid, with your exam dates '
            'underneath, for sending or printing. An .ics calendar file that '
            'drops your whole semester into Google Calendar or Outlook, '
            'repeating weekly, with reminders. And a .tt file, which is a full '
            'backup you can import back into Tabulr later.',
        steps: [
          'PNG: the grid as a picture, exam table included.',
          'ICS: your classes as real calendar events with reminders.',
          'TT: a backup file, restorable into any Tabulr account.',
        ],
        keywords: [
          'export',
          'png',
          'image',
          'ics',
          'calendar',
          'google calendar',
          'outlook',
          'backup',
          'tt file',
          'download',
          'print',
        ],
      ),
      GuideTopic(
        title: 'Comparing timetables',
        anchor: 'comparing',
        icon: Icons.compare,
        lead:
            'Pick two timetables to see only what changes between them: '
            'sections, times and instructors, plus units, free days and gaps. '
            'On a computer, Both weeks shows them side by side with the '
            'matching classes faded.',
        pageInfo: PageInfoHelper.timetableComparison,
        keywords: [
          'compare',
          'side by side',
          'versus',
          'difference',
          'two timetables',
        ],
      ),
      GuideTopic(
        title: 'Finding free time with friends',
        anchor: 'free-slots',
        icon: Icons.group,
        lead:
            "Availability compares busy slots from saved timetables or imported share codes to find common free time. Choose the relevant sources and a free interval. Saving an event adds it to your own Calendar; it does not send an invitation or create a shared calendar for everyone.",
        pageInfo: PageInfoHelper.freeSlotFinder,
        keywords: [
          'free slot',
          'common',
          'friends',
          'group',
          'meet',
          'free time',
        ],
      ),
      GuideTopic(
        title: 'Archiving old semesters',
        anchor: 'archive',
        icon: Icons.inventory_2_outlined,
        lead:
            'When a semester ends you do not want its timetables in the way, '
            'but you probably do not want them gone either. Archiving moves '
            'them out of the main list and keeps them readable, which also '
            'means your CGPA record can still pull courses out of them.',
        pageInfo: PageInfoHelper.archivedTimetables,
        keywords: ['archive', 'old', 'past semester', 'previous', 'read only'],
      ),
    ],
  ),
  GuideSection(
    title: 'Planning your degree',
    anchor: 'plan',
    icon: Icons.school_outlined,
    blurb: 'Grades, electives, minors, and what you are allowed to take next.',
    topics: [
      GuideTopic(
        title: 'Degree audit and bottlenecks',
        anchor: 'degree-audit',
        icon: Icons.fact_check_outlined,
        lead:
            'Degree Audit compares your saved academic record with the core requirements for your profile branch. It also uses prerequisite and historical offering data to highlight potential bottlenecks. Elective completions are counted, but elective graduation targets are not certified; missing reference data limits the analysis.',
        pageInfo: PageInfoHelper.degreeAudit,
        steps: [
          'Set your branch in Profile and save your grades in Grades & targets.',
          'Open Degree > Audit to review completed and remaining core requirements.',
          'Review prerequisite bottlenecks and offering gaps as planning signals, then confirm requirements with your department.',
        ],
        keywords: [
          'degree',
          'audit',
          'bottleneck',
          'graduation',
          'core',
          'requirements',
        ],
      ),
      GuideTopic(
        title: 'CGPA calculator',
        anchor: 'cgpa',
        icon: Icons.calculate,
        lead:
            'Keep every semester\'s courses and grades in one place and Tabulr '
            'works out your SGPA and CGPA the way the regulations do, '
            'including what happens when you repeat a course. You do not have '
            'to type it all in: pull courses from a timetable, load your '
            'branch\'s compulsory courses automatically, or import a '
            'performance sheet PDF. On a phone, tap the current semester in the title to switch, add or remove semesters.',
        pageInfo: PageInfoHelper.cgpaCalculator,
        keywords: [
          'cgpa',
          'sgpa',
          'gpa',
          'grades',
          'marks',
          'performance sheet',
          'repeat',
          'cdc',
        ],
      ),
      GuideTopic(
        title: 'Reach a target CGPA',
        anchor: 'cgpa-target',
        icon: Icons.flag_outlined,
        lead:
            'Set the CGPA you want once, then compare three ways to get there: '
            'the grades you need this semester, the SGPA you need next '
            'semester, or courses you could retake. When one of them cannot '
            'reach it, the page says so and points to one that can.',
        steps: [
          'On the CGPA page, open Reach a target.',
          'Type the CGPA you want. Tabulr remembers it on this device.',
          'Switch between This semester, Next semester and Retakes.',
          'Before planning on a retake, check with BITS that you can take it.',
        ],
        pageInfo: PageInfoHelper.cgpaTarget,
        keywords: [
          'target',
          'goal',
          'what grades do i need',
          'grade planner',
          'planner',
          'required',
          'cg booster',
          'booster',
          'retake',
          'improve cgpa',
          'which course',
        ],
      ),
      GuideTopic(
        title: 'CGPA trajectory',
        anchor: 'trajectory',
        icon: Icons.trending_up,
        lead:
            'Your semester-by-semester standing as a line, with each '
            'semester\'s SGPA against the cumulative CGPA it produced. If you '
            'have set a target in Reach a target, it is drawn too.',
        visuals: [GuideVisual.cgpaTrajectory],
        pageInfo: PageInfoHelper.cgpaTrajectory,
        keywords: [
          'trajectory',
          'chart',
          'graph',
          'projection',
          'history',
          'trend',
        ],
      ),
      GuideTopic(
        title: 'Curriculum',
        anchor: 'course-guide',
        icon: Icons.menu_book,
        lead:
            'What your branch is supposed to take, semester by semester: the '
            'compulsory disciplinary courses and the electives that count. '
            'Useful when you are deciding what to register for and do not want '
            'to read the bulletin cover to cover. On a phone, the branch form folds into a compact Change summary after selection.',
        pageInfo: PageInfoHelper.courseGuide,
        keywords: [
          'cdc',
          'course guide',
          'branch',
          'curriculum',
          'what should i take',
        ],
      ),
      GuideTopic(
        title: 'Course catalog',
        anchor: 'course-catalog',
        icon: Icons.library_books_outlined,
        lead:
            'Browse the complete course catalogue regardless of whether a course '
            'is on this semester\'s timetable. Filter by branch elective pool '
            '(CDC, DEL, HUEL or OPEL) and see when each course was last offered '
            'from recorded semester booklets.',
        pageInfo: PageInfoHelper.courseCatalog,
        steps: [
          'Open Explore > Course Catalog (or tap Course Catalog inside Electives) to browse every recorded course.',
          'Pick a branch to tag CDC, DEL, HUEL and OPEL pools, then filter by current-semester availability.',
          'Tap a course to see its past semesters, instructors and prerequisites.',
        ],
        keywords: [
          'catalog',
          'catalogue',
          'master',
          'all courses',
          'unoffered',
          'last offered',
          'history',
        ],
      ),
      GuideTopic(
        title: 'Electives',
        anchor: 'electives',
        icon: Icons.school,
        lead:
            'Discipline, humanities and open electives in one browsable list '
            'instead of three documents. If you have filled in your CGPA '
            'record, courses you have already taken are marked, so you are not '
            'shortlisting something you passed last year. On a phone, tap the pool name in the title; the branch form folds into a Change summary after selection.',
        steps: [
          'Find electives that fit: choose how many DELs, HUELs and OPELs you want. You get whole weeks with your core courses and no clashes.',
          'Tap Free days, Start later or any other wish to put the weeks closest to it first.',
          'Tap the star on an elective to shortlist it. Compare shortlist shows your saved ones side by side.',
          'Turn off the clash filter to see the hidden electives and what each one clashes with.',
          'Before registration, open Add / Replace, choose Replace one, pick the elective and save a few backups.',
        ],
        pageInfo: PageInfoHelper.electives,
        keywords: [
          'elective',
          'del',
          'hel',
          'oel',
          'humanities',
          'open elective',
          'discipline elective',
        ],
      ),
      GuideTopic(
        title: 'Minors',
        anchor: 'minors',
        icon: Icons.workspace_premium_outlined,
        lead:
            'Every minor programme on offer, the courses each one requires, '
            'and how far along you already are. Tabulr reads your completed '
            'courses out of your CGPA record and shows what is left, so '
            '"could I finish this one?" has an actual answer.',
        pageInfo: PageInfoHelper.minors,
        keywords: ['minor', 'programme', 'program', 'requirements', 'progress'],
      ),
      const GuideTopic(
        title: 'Course pages',
        anchor: 'course-page',
        icon: Icons.menu_book_outlined,
        lead:
            'Tap a course anywhere in Tabulr to open its page. It says what the '
            'course covers, what you need before taking it, what it opens up, '
            'and which semesters it ran in. Prerequisites and past semesters '
            'are here, so there is one place to look.',
        steps: [
          'What it needs: some courses want every course in a set, some want any one of several. The ones you have cleared are marked.',
          'What it opens up: tap a course to follow the chain further.',
          'Who taught it, and when: tap a name to see everything that person has taught. IC marks who was in charge.',
          'A course that has not run in three semesters is probably not worth waiting for.',
        ],
        keywords: [
          'prerequisite',
          'prereq',
          'chain',
          'requirement',
          'before',
          'unlock',
          'history',
          'past',
          'offered',
          'last offered',
          'who taught',
          'instructor in charge',
          'ic',
        ],
      ),
    ],
  ),
  GuideSection(
    title: 'Around campus',
    anchor: 'campus',
    icon: Icons.location_city_outlined,
    blurb: 'Exams, calendars, professors, and what your classmates know.',
    topics: [
      GuideTopic(
        title: 'Calendar',
        anchor: 'calendar',
        icon: Icons.calendar_month,
        lead:
            'Your week as a real calendar, with your classes, your exams and '
            'anything else you add. Class cancelled? Mark that slot off for the '
            'week and it disappears without touching your timetable. The whole '
            'semester\'s holidays and deadlines are one tap away. On a phone, timetable switching and secondary controls are under Calendar options.',
        pageInfo: PageInfoHelper.calendar,
        visuals: [GuideVisual.academicCalendar],
        keywords: [
          'calendar',
          'week',
          'events',
          'holiday',
          'scrap',
          'cancel',
          'academic calendar',
        ],
      ),
      GuideTopic(
        title: 'Exam seating',
        anchor: 'exam-seating',
        icon: Icons.event_seat,
        lead:
            'Build a personal exam plan, enter your student ID once, and Tabulr checks every selected course for its assigned room and published ID range. Search for courses or import them from a saved timetable; the plan stays chronological and shows dates, sessions and countdowns. Save the course list and ID for your next visit. Combined-exam codes, where two courses share one paper, are handled.',
        steps: [
          'Your default timetable fills the list and finds your rooms by itself. Choose it under My timetables: open the menu on a timetable and tap Set as default.',
          'The student ID comes from your profile. Change it, or search for more courses, then choose Find rooms.',
          'Read the room and ID range on each exam card; No room found means the ID is absent from that course seating list.',
          'Save to keep the selected courses and ID, and refresh when a newer seating list is published.',
        ],
        pageInfo: PageInfoHelper.examSeating,
        visuals: [GuideVisual.examDates, GuideVisual.examTimeline],
        keywords: [
          'exam',
          'seat',
          'room',
          'seating',
          'midsem',
          'compre',
          'id number',
          'id range',
          'venue',
          'find rooms',
        ],
      ),
      GuideTopic(
        title: 'Faculty',
        anchor: 'professors',
        icon: Icons.person_search,
        lead:
            'Where a professor sits, how to reach them, and whether they are '
            'in class right now. Search by name, chamber, or a course they teach. '
            'Worth checking before you walk across campus to a closed door. '
            'Everyone on record as teaching here is listed, with the courses '
            'they have taught.',
        pageInfo: PageInfoHelper.profChambers,
        keywords: [
          'professor',
          'chamber',
          'cabin',
          'office',
          'contact',
          'email',
          'faculty',
          'where',
        ],
      ),
      GuideTopic(
        title: 'Updates',
        anchor: 'announcements',
        icon: Icons.campaign,
        lead:
            "Updates is a course-announcement feed shown to eligible signed-in Hyderabad users. Posting and voting have account restrictions, and suspended contributors cannot post. Entries can include sources, confidence and corrections; confirmations and flags help assess them, but an announcement is not automatically an official notice.",
        steps: [
          "Choose the timetable whose courses you want to follow; its campus and course codes determine the feed.",
          "Read the source and verification information before relying on an update.",
          "Confirm, deny, flag or propose a correction where the available actions allow it. Posting and community actions require an eligible account.",
        ],
        pageInfo: PageInfoHelper.announcements,
        keywords: [
          'announcement',
          'notice',
          'extra class',
          'cancelled',
          'update',
          'vote',
          'flag',
        ],
      ),
      GuideTopic(
        title: 'Acad drives',
        anchor: 'acad-drives',
        icon: Icons.folder_shared,
        lead:
            "Acad Drives is a searchable resource library for past papers, slides and notes. Star courses, bookmark individual files and use the enrolled-course section to find material related to saved timetables. On desktop, selecting a course keeps the course navigator beside its drives and folders; phones use a focused drill-down view where the compact search and sort shelf scrolls with the active list. Submit a Google Drive link to suggest a resource; there is no direct file-upload form. Downloads and fresh listings require a connection.",
        steps: [
          "Search by course code or title, then open a course to browse its source drives and folders.",
          "Star courses and bookmark files to return to them. Enrolled courses are derived from your saved timetables.",
          "Open or download individual files. Bulk ZIP download is available on web and can be cancelled.",
          "Submit a Drive link with the appropriate course information when contributing.",
        ],
        pageInfo: PageInfoHelper.acadDrives,
        keywords: [
          'drive',
          'notes',
          'past papers',
          'resources',
          'material',
          'slides',
          'upload',
          'pyq',
        ],
      ),
      GuideTopic(
        title: 'Academic Rules',
        anchor: 'academic-faq',
        icon: Icons.help_outline,
        lead:
            'Straight answers to the rules students actually ask about: what '
            'each grade is worth, how CGPA is really calculated, attendance, '
            'registration, Practice School, what happens if you fail. Every '
            'answer cites the clause it comes from, so you can check it '
            'yourself when it matters.',
        pageInfo: PageInfoHelper.academicFaq,
        keywords: [
          'faq',
          'rules',
          'regulations',
          'attendance',
          'practice school',
          'ps',
          'bulletin',
          'clause',
        ],
      ),
    ],
  ),
  GuideSection(
    title: 'Your account and the app',
    anchor: 'app',
    icon: Icons.tune,
    blurb: 'Settings, themes, where it runs, and how to tell us it broke.',
    topics: [
      GuideTopic(
        title: 'Profile',
        anchor: 'profile',
        icon: Icons.badge_outlined,
        lead:
            'Your ID number, branch and default semester. Filling these in '
            'once means exam seating knows who to look up, the CGPA calculator '
            'knows which compulsory courses to load, and the course guide '
            'opens on your branch.',
        pageInfo: PageInfoHelper.profile,
        keywords: [
          'profile',
          'id number',
          'branch',
          'settings',
          'defaults',
          'f number',
        ],
      ),
      const GuideTopic(
        title: 'Claude, ChatGPT and other AI assistants',
        anchor: 'ai-assistants',
        icon: Icons.smart_toy_outlined,
        lead:
            'Press Connect AI on the My timetables page, then ask your '
            'assistant to build a clash-free timetable, check the sections you picked, '
            'list electives or find past papers. Each timetable comes with a '
            'link that opens it here, ready to import. It can also tell you '
            'which courses usually run next semester, what a minor needs, your '
            'exam rooms and calendar dates. It needs a Hyderabad, Pilani or Goa '
            'BITS account and can only look things up. It sees your saved '
            'timetables only if you turn on "Use my saved timetables" in the '
            'same window, and never your CGPA.',
        keywords: [
          'ai',
          'claude',
          'chatgpt',
          'mcp',
          'connector',
          'assistant',
          'cursor',
          'codex',
          'gemini',
        ],
      ),
      const GuideTopic(
        title: 'Themes',
        anchor: 'themes',
        icon: Icons.palette_outlined,
        lead:
            'Eleven themes: GitHub, Dracula, Nord, Tokyo Night, Gruvbox, '
            'Catppuccin, Solarized, Arctic Frost, a true-black AMOLED, Sunset and Forest, '
            'each in light, dark, or following your system. Preview cards show '
            'the real surfaces, timetable colours, inputs and actions before '
            'you choose; component shape and depth adapt with the palette too.',
        steps: [
          'Open Appearance from the sidebar or search Change Theme with Cmd/Ctrl K.',
          'Choose Light, Dark or System at the top. System follows the current device setting.',
          'Select a preview card to apply and save that palette to your account.',
        ],
        keywords: [
          'theme',
          'dark mode',
          'light mode',
          'colours',
          'colors',
          'amoled',
          'dracula',
          'appearance',
        ],
      ),
      const GuideTopic(
        title: 'Where it runs, and offline',
        anchor: 'offline-and-platforms',
        icon: Icons.devices,
        lead:
            "Previously loaded timetables and some reference data are cached on your device. This can help on a poor connection, but offline availability depends on what has already been loaded and is not a promise that every feature works offline. Authentication, fresh catalogues, sharing, resource downloads and community updates need network access.",
        keywords: [
          'offline',
          'desktop',
          'mac',
          'windows',
          'linux',
          'pwa',
          'install',
          'sync',
          'cache',
        ],
      ),
      GuideTopic(
        title: 'Reporting a bug',
        anchor: 'bug-reports',
        icon: Icons.bug_report_outlined,
        lead:
            "Report broken screens or course data that does not match the booklet from Help & support. Sign in to submit a report and follow its replies and status in the same place. Bug reports do not award contributor reputation.",
        steps: [
          "Describe what you did, what happened and what you expected; include the relevant campus and course when reporting data.",
          "Avoid including passwords or other sensitive account information.",
          "Return to Report a problem to read replies and status changes.",
        ],
        visuals: [GuideVisual.bugStatuses],
        pageInfo: PageInfoHelper.bugReport,
        keywords: [
          'bug',
          'report',
          'broken',
          'wrong data',
          'issue',
          'feedback',
          'problem',
        ],
      ),
      const GuideTopic(
        title: 'Credits',
        anchor: 'credits-page',
        icon: Icons.info_outline,
        lead:
            'Who built and maintains Tabulr, everyone who has contributed on '
            'GitHub, and the admins who keep the course data current. It is '
            'open source. The repository is linked from there.',
        keywords: [
          'credits',
          'contributors',
          'admins',
          'github',
          'open source',
          'who made this',
          'license',
        ],
      ),
      const GuideTopic(
        title: 'This guide',
        anchor: 'this-guide',
        icon: Icons.auto_stories_outlined,
        lead:
            "Using Tabulr now lives in Help & support, beside Academic rules, Report a problem and About. Search its topics, use the section navigation, or open the matching topic from a page info panel. Existing /guide links and topic anchors remain valid, and each topic can still be copied as a link.",
        keywords: [
          'guide',
          'help',
          'manual',
          'documentation',
          'how to',
          'tutorial',
        ],
      ),
    ],
  ),
];

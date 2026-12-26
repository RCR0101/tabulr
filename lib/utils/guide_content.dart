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
    blurb: 'What Tabulr does and where to find things.',
    topics: [
      const GuideTopic(
        title: 'What Tabulr is',
        anchor: 'what-is-tabulr',
        icon: Icons.calendar_month_rounded,
        lead:
            'Tabulr is a free app for BITS Pilani students in Pilani, Goa and Hyderabad. It helps you build a timetable with no clashes, work out your CGPA, choose electives, and find your exam room, past papers and professors.',
        steps: [
          'Pick your campus, then build a timetable yourself or let Tabulr make one for you.',
          'Tabulr checks for clashes as you go, exams included.',
          'Add your grades to plan your CGPA, minors and electives.',
          'Look up exam rooms, faculty and course material when you need them.',
        ],
        keywords: ['about', 'what is this', 'intro', 'overview', 'bits'],
      ),
      const GuideTopic(
        title: 'Signing in and picking a campus',
        anchor: 'signing-in',
        icon: Icons.login,
        lead:
            'Sign in with Google to save your timetables and grades and see them on any device. You can look around without an account, but anything you make as a guest stays in this browser. If you clear your browser or change devices, it is gone.',
        steps: [
          'Sign in, then choose your campus on My timetables.',
          'Fill in your ID, branch and semester in Profile so other pages can use them.',
          'Staying a guest? Export a .tt file of anything you want to keep.',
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
            "Tabulr has four main areas: Timetables, Degree, Week & Exams and Explore. Related pages sit in tabs at the top of each. If you can't find something, press Ctrl+K (Cmd+K on a Mac) and search for it.",
        steps: [
          'Timetables: your saved timetables, past semesters and samples.',
          'Degree: CGPA Calculator, Curriculum, Electives, Minors and Degree Audit.',
          'Week & Exams: Exam Seating, Calendar, Free Time and, for Hyderabad students, Updates.',
          'Explore: Acad Drives, Course Catalog and Faculty.',
          'Help & support: this guide, Academic Rules, Report a Problem and About. On a phone, it is under More.',
          'In search, start with > for actions, ? for help topics, or @ for your timetables and courses.',
          'The info button on a page tells you what the page does. Some pages also have a short tour.',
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
    blurb: 'Make a timetable with no clashes, then share or export it.',
    topics: [
      GuideTopic(
        title: 'Your timetables',
        anchor: 'your-timetables',
        icon: Icons.schedule,
        lead:
            'My timetables is where all your timetables live. Each card shows its courses, credits and when you last changed it. You can make as many as you like, so try out different versions of your semester.',
        pageInfo: PageInfoHelper.timetableList,
        steps: [
          'Use New to start one, or Import to open one a friend shared.',
          'Open the menu on a card to rename, duplicate or delete it, or to set it as your default.',
          'Sort by Custom Order to drag cards into the order you want.',
          'Timetables from past semesters are kept separately, under archives.',
        ],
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
            'This is where you build a timetable. On a computer, courses are on one side and your week is on the other. On a phone, open the courses from the bar at the bottom.',
        pageInfo: PageInfoHelper.timetableCreator,
        visuals: [GuideVisual.weekGrid],
        steps: [
          'Catalog lets you search for courses. My Plan shows the ones you picked, with their exam dates.',
          'Undo, redo and save are at the top. Options for how the week looks are just above it.',
          'If you leave with unsaved changes, Tabulr asks first.',
          'If a course is dropped from the official timetable, Tabulr removes it from yours and tells you which one.',
        ],
        keywords: ['grid', 'week', 'edit', 'undo', 'redo', 'save'],
      ),
      const GuideTopic(
        title: 'Week, day and how it looks',
        anchor: 'views',
        icon: Icons.view_week_outlined,
        lead:
            'You can see the same classes in a few ways. Week looks like the printed timetable, with days across the top. Day rows turns that on its side. Agenda is a simple list in order. On a phone, Day opens on today and you swipe to change days.',
        visuals: [GuideVisual.agenda],
        steps: [
          'Choose Week, Day rows or Agenda. Phones also have Day. Your choice on a phone does not change your computer.',
          'Change the size from compact to extra large, or choose Fit to see the whole week at once.',
          'If the blocks look crowded, hide the room or the instructor.',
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
            'Add / Replace lets you search every course at your campus. Open a course and pick its lecture, tutorial and practical sections. Any section that clashes is marked before you pick it.',
        steps: [
          'Tap Add / Replace in the editor.',
          'Search for a course code (CS F211) or part of its name.',
          'Point at a section to see it on your week first. On a phone, tap the section.',
          'Pick one section of each type the course has: L for lecture, T for tutorial, P for practical.',
          'If you still need to pick a section, your timetable shows a reminder.',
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
            'Use Replace one when a section is full, or when you want a different course. Tabulr shows the changes that work, starting with the ones that move the least. Some of them move sections of other courses too, two at most. You always see the new week before you accept it.',
        steps: [
          'Open Add / Replace, choose Replace one and pick the course.',
          'Section is full: say which of your sections is full. If an option turns out to be full as well, tap Full too.',
          'Swap the course: search for one, or pick an elective. Courses that fit your week come first.',
          'Tap the bookmark on a course to save it as a backup. Backups stay at the top, in the order you saved them.',
          'Open What should stay the same? to keep free days or instructors, or to stop a course from moving.',
          'Tap an option to see the new week, then tap Use this week and save. You can still undo it.',
          'If nothing is found, a bigger reshuffle might still work. Tabulr only looks at moving up to two other sections.',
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
            'Two classes at the same time is a class clash, and you can see it on the grid. Two exams at the same time is an exam clash, and that one is easy to miss. Tabulr checks for both. It also stops you from picking two sections of the same type for one course.',
        visuals: [GuideVisual.clashes],
        steps: [
          'Red means it will not work. Something has to change.',
          'Amber means you should know about it, but you can go ahead.',
          'Tap the message above your timetable to see what is clashing.',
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
            'If you joined in 2026 or later, you register in credit hours. If you joined in 2025 or earlier, you register in units. Choose yours with the switch, and Tabulr will only show courses you can take that way. It adds up your total and tells you if you go over the semester limit.',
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
        title: 'Timetable stats',
        anchor: 'stats',
        icon: Icons.insights_outlined,
        lead:
            "Stats shows each day as a strip, with your classes and the gaps between them. It also shows other sections that fit your week. Tabulr won't tell you which week is better. Pick what matters to you, like finishing early or having more breaks, and the closest matches come first.",
        steps: [
          'Open Stats from the editor, or from a card on My timetables.',
          'Pick what matters to you. Tabulr remembers it on this device.',
          'Point at an option to see that week, or tap it on a phone. Tap Switch to use it, and Undo to go back.',
          'The Exams tab lists your exams and the free days before each one.',
          'Before you register, check that the section still has seats.',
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
            'Choose your courses and what you want from your week, and Tabulr builds timetables for you. You can limit hours in a day, keep mornings or evenings free, or avoid an instructor. None of the results have clashes, and the closest to what you asked for come first.',
        steps: [
          'Pick the courses you have to take.',
          "Add any limits: most hours in a day, times to avoid, instructors you want or don't want.",
          'Say what matters most: a free day, late starts or short days.',
          'Tap Generate, look through the results and keep the one you like.',
          'Why this rank explains why a result is where it is. Protect strength keeps something you like about it while you change the rest.',
          'If nothing matches, Tabulr suggests limits you could loosen. It never loosens one without asking.',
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
            'Added more than you can register for? Trim to Fit finds which courses to drop so you are back under the limit. Mark the ones you must keep, and it drops as little as possible.',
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
            "Not sure where to start? Choose your branch and semester, and Tabulr makes a few timetables with your compulsory courses. They have no clashes and use this semester's real sections.",
        steps: [
          'Choose your branch and semester. Add your second branch if you are a dual degree student.',
          'If you can choose between two courses, pick the one you are taking.',
          'Look through the results and tap Use this sample on the one you want.',
          'Add it to your open timetable, save it as a new one, or replace one you already have.',
          'Tap Change to try another branch or semester.',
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
            'You can share any timetable with a link or a short code. Your friend gets their own copy, so nothing they change affects yours.',
        steps: [
          'Tap Share in the editor to get a link like tabulr.net/s/ABC123.',
          'Your friend opens the link, or taps Import and pastes the link or the code.',
          'If you change your timetable later, share it again. Their copy does not update.',
        ],
        keywords: ['share code', 'share', 'code', 'link', 'import', 'friend', 'send', 'copy'],
      ),
      const GuideTopic(
        title: 'Exporting',
        anchor: 'exporting',
        icon: Icons.download,
        lead:
            'You can take your timetable out of Tabulr in three ways. Save a picture, add it to your calendar, or keep a backup file.',
        steps: [
          'PNG: a picture of your week with your exam dates. Good for printing or sending.',
          'ICS: adds your classes to Google Calendar or Outlook, repeating every week, with reminders.',
          'TT: a backup you can import into any Tabulr account.',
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
            'Pick two timetables to see what is different: sections, times, instructors, units, free days and gaps. On a computer, Both weeks shows them side by side and fades the classes that match.',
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
            'Find a time when you and your friends are all free. It opens on your own timetable. Add friends with the links they shared, and Tabulr suggests the best times and shows how many of you are free each hour. Nothing about your timetable is sent to them. If you save one as an event, it goes on your own calendar. It does not invite anyone.',
        pageInfo: PageInfoHelper.freeSlotFinder,
        keywords: ['share code', 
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
            'When a semester ends, its timetables move out of the way but are not deleted. You can still open them, and you can still add their courses to your CGPA.',
        pageInfo: PageInfoHelper.archivedTimetables,
        keywords: ['archive', 'old', 'past semester', 'previous', 'read only'],
      ),
    ],
  ),
  GuideSection(
    title: 'Planning your degree',
    anchor: 'plan',
    icon: Icons.school_outlined,
    blurb: 'Your grades, electives, minors and what to take next.',
    topics: [
      GuideTopic(
        title: 'Degree audit',
        anchor: 'degree-audit',
        icon: Icons.fact_check_outlined,
        lead:
            "Degree Audit shows which core courses you have finished and which are left for your branch. It also points out courses that may hold you up because of prerequisites or because they don't run often. It counts your electives but does not check them against what you need to graduate, so confirm that with your department.",
        pageInfo: PageInfoHelper.degreeAudit,
        steps: [
          'Set your branch in Profile and add your grades in the CGPA Calculator.',
          'Open Degree, then Degree Audit, to see what is done and what is left.',
          'Look at the courses that may hold you up, and plan those first.',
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
            "Add your courses and grades, and Tabulr works out your SGPA and CGPA by the BITS rules, including repeated courses. You don't have to type it all. You can import your performance sheet PDF, load your compulsory courses, or bring in a timetable.",
        pageInfo: PageInfoHelper.cgpaCalculator,
        steps: [
          'Choose a semester at the top. On a phone, tap its name to switch, add or remove one.',
          "Add courses, then tap a course's grade to set it.",
          'Save when you are done. If you are offline, your grades stay on this device and Tabulr reminds you to save them when you come back.',
        ],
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
            "Type the CGPA you want and see three ways to get there: the grades you need this semester, the SGPA you need next semester, or courses you could retake. If one of them can't get you there, the page says so and points to one that can.",
        steps: [
          'On the CGPA page, open Reach a target.',
          'Type the CGPA you want. Tabulr remembers it on this device.',
          'Switch between This semester, Next semester and Retakes.',
          'Before you plan on a retake, check with BITS that you can take it.',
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
            'A chart of your SGPA and CGPA for every semester. If you set a target in Reach a target, it is on the chart too.',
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
            'What your branch takes in each semester: the compulsory courses and the electives that count. Useful when you are deciding what to register for. On a phone, tap Change to pick another branch.',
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
            'Every course Tabulr knows about, even ones not running this semester. You can see when each one last ran and, for your branch, whether it is a CDC, DEL, HUEL or OPEL.',
        pageInfo: PageInfoHelper.courseCatalog,
        steps: [
          'Open Explore, then Course Catalog.',
          'Pick a branch to see what each course counts as. You can also show only courses running now.',
          'Tap a course to see its prerequisites, past semesters and who taught it.',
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
            'All your discipline (DEL), humanities (HUEL) and open (OPEL) electives in one place. If you have added your grades, the ones you have already taken are marked. On a phone, tap the name at the top to switch between the three.',
        steps: [
          'Find electives that fit: choose how many of each you want, and get whole weeks with your core courses and no clashes.',
          'Tap Free days, Start later or any other wish to see the weeks closest to it first.',
          'Tap the star to save an elective, then use Compare shortlist to see your saved ones side by side.',
          'Electives that clash are hidden. Turn off the clash filter to see them and what they clash with.',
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
            'Every minor on offer and the courses it needs. If you have added your grades, you can see what you have finished and what is left.',
        pageInfo: PageInfoHelper.minors,
        keywords: ['minor', 'programme', 'program', 'requirements', 'progress'],
      ),
      const GuideTopic(
        title: 'Course pages',
        anchor: 'course-page',
        icon: Icons.menu_book_outlined,
        lead:
            'Tap a course code to open its page. It shows what you need to take first, what the course lets you take later, and when it ran and who taught it.',
        steps: [
          'What it needs: sometimes you need every course in the list, sometimes any one of them. The ones you have done are marked.',
          'What it opens up: tap a course to keep following the chain.',
          'Who taught it, and when: tap a name to see everything they have taught. IC means instructor in charge.',
          "If a course has not run for three semesters, don't count on it coming back soon.",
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
    blurb: 'Exam rooms, your calendar, professors and course material.',
    topics: [
      GuideTopic(
        title: 'Calendar',
        anchor: 'calendar',
        icon: Icons.calendar_month,
        lead:
            "Your classes, exams and anything else you add, week by week. If a class is cancelled, hide it for that week and your timetable stays as it is. You can also see the semester's holidays and deadlines. On a phone, switch timetables under Calendar options.",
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
            'See where you sit for each exam. Tabulr takes the courses from your default timetable and your ID from your profile, then finds your rooms. You also get each date, the session and how many days are left.',
        steps: [
          'To choose your default timetable, open the menu on its card in My timetables and tap Set as default.',
          'You can also search for courses or change the ID, then tap Find rooms.',
          'No room found means your ID is not in the list for that course. Check with your department.',
          'Tap Save to keep the list for next time. Refresh when a new seating list comes out.',
          'If two courses share one paper, Tabulr handles that for you.',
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
            'Find where a professor sits, how to reach them, and whether they are in class right now. Search by name, chamber or a course they teach. You can also see the courses they have taught before.',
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
            'News about your courses, posted by students at Hyderabad: extra classes, changes and exam updates. These are not official notices, so look at the source and whether others have confirmed it.',
        steps: [
          'Choose the timetable whose courses you want to follow.',
          'Read the source before you rely on a post.',
          "If you know something is right or wrong, confirm it, flag it or suggest a correction. Some accounts can't post or vote.",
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
            'Past papers, slides and notes shared by students, sorted by course. The courses in your timetables are listed first so you can get to them quickly.',
        steps: [
          'Search for a course by code or name, then open it to see its files.',
          'Star a course or bookmark a file to find it again.',
          'Download one file, or several together as a ZIP.',
          "Have something to share? Submit a Google Drive link. You can't upload files directly.",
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
            'Simple answers to common questions: what each grade is worth, how CGPA is worked out, attendance, registration, Practice School and what happens if you fail a course. Each answer names the rule it comes from, so you can check it.',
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
    blurb: 'Your profile, themes, going offline and reporting problems.',
    topics: [
      GuideTopic(
        title: 'Profile',
        anchor: 'profile',
        icon: Icons.badge_outlined,
        lead:
            'Your ID number, branch, semester and the year you joined. Fill these in once and Tabulr uses them for your curriculum, electives, degree audit, compulsory courses and exam rooms.',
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
            'You can use Tabulr from an AI assistant. Tap Connect AI on My timetables and follow the steps. Then ask it to build a timetable, check your sections, find electives or look for past papers. You need a Hyderabad, Pilani or Goa BITS account.',
        steps: [
          'When it makes a timetable, it gives you a link that opens it in Tabulr, ready to import.',
          'It can also tell you which courses usually run next semester, what a minor needs, your exam rooms and important dates.',
          'It can only look things up. It cannot change anything in your account.',
          'It sees your saved timetables only if you turn on "Use my saved timetables". It never sees your CGPA.',
        ],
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
            'There are sixteen themes: GitHub, Dracula, Nord, Tokyo Night, Gruvbox, Catppuccin, Solarized, Arctic Frost, AMOLED (true black), Sunset, Forest, Rosé Pine, One Dark, Monokai, Kanagawa and Everforest. Each one has a light and a dark version, and the preview shows you how it looks before you pick.',
        steps: [
          'Open Appearance from the sidebar, or search for Change Theme.',
          'Choose Light, Dark or System. System follows your device.',
          'Tap a preview to use that theme. It is saved to your account.',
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
            'Tabulr runs in any modern browser, and you can add it to your home screen like an app. If your connection drops, what you have already opened usually still works. Anything you save is kept on this device and sent when you are back online.',
        steps: [
          'To add it on a phone, open More and tap Install Tabulr. If it is not there, your browser cannot install apps: open tabulr.net in Chrome or Safari.',
          'You need a connection to sign in, share, download files or see the latest courses.',
          'If a page did not load, it tries again by itself once you are back online.',
          'Grades you could not save come back the next time you open the CGPA page on the same device. Tap Save to send them.',
        ],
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
        title: 'Reporting a problem',
        anchor: 'bug-reports',
        icon: Icons.bug_report_outlined,
        lead:
            "Something broken, or a course that doesn't match the official timetable? Tell us in Report a Problem, under Help & support. You need to sign in so we can reply to you there.",
        steps: [
          'Say what you did, what happened and what you expected. For wrong course details, add the campus and course code.',
          "Don't include passwords or anything private.",
          'Come back to the same page to read replies and see if it is fixed.',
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
            'The people who built Tabulr, everyone who has contributed on GitHub, and the admins who keep the course information up to date. The code is open source, and there is a link to it.',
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
            'You are reading it. Search for a topic or pick one from the list. The info button on most pages brings you to the right topic, and you can copy a link to any topic to send to a friend.',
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

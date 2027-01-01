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
        (pageInfo?.title.toLowerCase().contains(q) ?? false) ||
        (pageInfo?.purpose.toLowerCase().contains(q) ?? false) ||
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
  AppTool.semesterPlan => 'semester-plan',
  AppTool.serviceStatus => 'status',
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
        pageInfo: PageInfoHelper.signIn,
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
            "Tabulr has five main areas: Timetables, Degree, Week & Exams, Past papers, and Courses & faculty. On a phone the last two are together under Papers. Related pages sit in tabs at the top of each. If you can't find something, press Ctrl+K (Cmd+K on a Mac) and search for it.",
        steps: [
          'Timetables: your saved timetables, past semesters and samples.',
          'Degree: Semester planner, CGPA Calculator, Curriculum, Electives, Minors and Degree Audit.',
          'Week & Exams includes Exam Seating, Calendar, Free Time and Updates for eligible campus accounts.',
          'Explore: Acad Drives, Course Catalog and Faculty.',
          'Help & support: Using Tabulr, Service status, Academic Rules, Report a Problem and About. On a phone, it is under More.',
          'In search, start with > for actions, ? for help topics, or @ for your timetables and courses.',
          'Type / inside the palette to try searches. With a timetable, try “classes today”, “free thu”, “room dbms” or “exams”. These use weekly class times and listed exams. Check the calendar for holidays and changes.',
          'Pin frequent results. Press Tab to cycle through search scopes. Press ? outside a text field for shortcuts and the option to open search with /.',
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
          'Use New timetable to start from scratch. Under Import, choose Share code or link to open a copy from a friend.',
          'To bring back a .tt backup you exported, use Import, then Backup file. It is added beside your other timetables.',
          'To import course and section codes, use Screenshot or text on the web, or Paste text in the app. Check sections and review the matches before saving.',
          'More timetable actions beside sorting includes offline and recovery options.',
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
          'The top of each day says how many hours it has and when it starts and ends. Hours with no class all week are thin strips; show them in full from the row height menu.',
          'Catalog lets you search for courses. My Plan shows the ones you picked, with their exam dates.',
          'Add compulsory courses uses the same semesters as Sample Timetables. For an odd term choose 1-1, 2-1 and so on. For an even term choose 1-2, 2-2 and so on.',
          'Use Undo and Redo to step through edits. On a phone, Save and Register are in the bottom bar.',
          'Tap a free hour to find sections that fit. Choose a branch to filter by HUEL, DEL, OPEL or CDC. CDC shows the compulsory courses of one semester, which you can change. Drag a class to preview a swap, or press it to see its other sections and which of them fit.',
          'On a computer you can also use the keyboard: arrows move between classes, Enter opens one, O shows its other sections and Delete removes it. Press ? to see every key. Right-click a class for the same actions, past papers and its exam room.',
          'If you leave with unsaved changes, Tabulr asks first.',
          'If a course is dropped from the official timetable, Tabulr removes it from yours and tells you which one.',
        ],
        keywords: ['grid', 'week', 'edit', 'undo', 'redo', 'save', 'keyboard', 'shortcuts', 'right click'],
      ),
      const GuideTopic(
        title: 'Registration',
        anchor: 'registration',
        pageInfo: PageInfoHelper.registration,
        icon: Icons.checklist_rounded,
        lead:
            'Open a timetable with sections and choose Registration, or Register on the phone toolbar. Tap Got it on ERP once you have a section there, and Tabulr stops moving it. Use beside ERP opens a compact web checklist. Press the arrow keys to move, S for Got it, F for Full and R to reopen. Undo or Ctrl/⌘ Z takes back the last mark or swap. The catalogue date shows the latest upload. Check seats and complete registration on the official portal.',
        steps: [
          'If shared reports are available, open Auto to see the next refresh or switch to manual updates. Reports expire after 15 minutes. Only your own marks change the checklist.',
          'Before registration day, choose Backups. Tabulr asks what you would take if each section filled up, riskiest first. The ranking icon beside a section changes its backups later, and can add other courses to take instead.',
          'If a section fills up, tap Mark full or Full. Your backups appear in order, and Swap puts one on your week in one tap, here or in the window beside ERP. Then get it on ERP.',
          'Choose Practise for a one-minute run through your own timetable: say which sections you got and which were full, and see what Tabulr offers instead. Nothing is saved.',
          'Use Find backup to rehearse a closure. After Full, Tabulr still lists other weeks that fit. Review any other moves before you use one.',
          'Open Review to compare what you got with the starting timetable. Confirm the result in ERP.',
        ],
        keywords: ['practise', 'rehearsal', 'fallback', 'swap', 'hot swap', 'closed course', 'reconciliation', 'register', 'remaining', 'closed', 'full', 'marks', 'backup', 'portal', 'ERP', 'floating', 'companion', 'split screen'],
      ),
      const GuideTopic(
        title: 'Versions & changes',
        anchor: 'versions',
        pageInfo: PageInfoHelper.versions,
        icon: Icons.history_rounded,
        lead:
            'Open Versions & changes in the editor menu before you try a different schedule. Save a checkpoint with a name you will recognise. Each version says what it would change, and View shows its whole week. Save as a new timetable keeps the original intact.',
        keywords: ['checkpoints', 'drafts', 'restore', 'backup', 'sync', 'history'],
      ),
      const GuideTopic(
        title: 'Recovering a plan',
        anchor: 'recovery',
        pageInfo: PageInfoHelper.recovery,
        icon: Icons.restore_from_trash_outlined,
        lead:
            'In My timetables, open More timetable actions next to the sort control. Choose Deleted plans & conflicts to review copies kept on this device.',
        keywords: ['trash', 'deleted plans', 'offline conflicts', 'restore'],
      ),
      const GuideTopic(
        title: 'Week preferences',
        anchor: 'week-preferences',
        icon: Icons.grid_on_outlined,
        lead:
            'In the editor menu, open Week preferences to mark hours you want to keep free. The generator tries to avoid those times when it can.',
        steps: [
          'Tap an hour, or hold the mouse and drag across several, to turn them off. Press a day or an hour’s name for the whole line. Use Turn all on to start again.',
          'Courses at those hours get a warning in the course browser. You can still add them.',
          'Adding a course keeps the colours already on your timetable. If its preferred colour is taken, Tabulr picks a free one for this week. You can reset a custom colour to free it up.',
          'Light and dark modes keep the same hues. Sign in to sync your colour choices and hours to avoid across devices.',
        ],
        keywords: ['avoid hours', 'colours', 'colors', 'blocked times', 'preferences', 'MCP'],
      ),
      const GuideTopic(
        title: 'Week, day and how it looks',
        anchor: 'views',
        icon: Icons.view_week_outlined,
        lead:
            'You can see the same classes in a few ways. Week looks like the printed timetable, with days across the top. Day rows turns that on its side. Agenda is a simple list in order. On a phone, Day opens on today, and on class days it starts with your current or next class and its room. Swipe to change days.',
        visuals: [GuideVisual.agenda],
        steps: [
          'Choose Week, Day rows or Agenda. Phones also have Day. Your choice on a phone does not change your computer.',
          'On a computer, change the size from compact to extra large, or choose Fit to see the whole week at once. A phone has Day, Week and Agenda: Week always shows all six days, with one of them wider. Tap a day name to open that one instead.',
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
          'Tap the bookmark on a course to save it as a backup. Backups stay at the top, in the order you saved them, and Registration offers them if the course fills up.',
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
            'If you joined in 2026 or later, you register in credit hours. If you joined in 2025 or earlier, you register in units. New timetables start on yours when Tabulr knows the year you joined, from your BITS email or Profile. You can change it with the switch, and Tabulr will only show courses you can take that way. It adds up your total and tells you if you go over the semester limit.',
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
          'Use Generator presets to save a combination of preferences on this device. Applying one preserves your course list.',
          'Tap Generate. The Options tab lists every week as a small picture and shows one in full, with its days off, start, finish and gaps.',
          'Tap another, use the arrows or press the arrow keys to flip through them. Classes that differ from Option 1 are outlined, and a dashed box marks where they were. Pin another option to mark changes from that one instead.',
          'Tick Compare on up to four to see them side by side, then use the one you like.',
          'Details also explains why a result is where it is. Keep holds on to something you like about it while you change the rest.',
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
          'With your branch and semester in Profile, samples appear straight away. Otherwise choose them here, with your second branch if you are a dual degree student.',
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
            'Open Share and decide how much your friend needs to see. A full timetable gives them a copy, while Availability only shows when you are busy.',
        steps: [
          'Full timetable includes the plan name and sections. Your friend can use Import with the link or code. Send a new copy if your plan changes.',
          'Availability only leaves out names, courses, rooms and event details. Hidden days appear busy.',
          'Choose 24 hours, 7 days or 30 days. A signed-in friend can open the snapshot in Free Time. Use My Timetables → More timetable actions → Manage shared links from any signed-in device. You can revoke availability links, full weeks and live calendars there.',
        ],
        keywords: ['share code', 'share', 'code', 'link', 'import', 'friend', 'send', 'copy'],
      ),
      const GuideTopic(
        title: 'Exporting',
        anchor: 'exporting',
        icon: Icons.download,
        lead:
            'Choose Export to take your timetable out of Tabulr. Save a picture, add it to your calendar, or keep a backup file.',
        steps: [
          'PNG: a picture of your week with your exam dates. Good for printing or sending.',
          'ICS: adds your classes to Google Calendar or Outlook, repeating every week, with reminders.',
          'Sync to my calendar keeps your phone or computer calendar updated after you save. Google Calendar has to be added from a computer once. An ICS download is a one-time copy. Check official notices for cancellations.',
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
            'Pick two timetables, or add a third and fourth, to see what is different: sections, times, instructors, course load, gaps, latest finish and exam spacing. Check how many sections lack a direct backup before registration. On a computer, you can also see the whole weeks side by side. That fades the classes that match.',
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
        steps: [
          'Add a friend with a shared timetable or an availability link. Pick a slot to share a proposed time.',
          'In Free Time, open Study groups and choose Save selection. Group names and link references sync when signed in. Tabulr rechecks access when you reopen a group.',
        ],
        keywords: [
          'share code',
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
      const GuideTopic(
        title: 'Plan future semesters',
        anchor: 'semester-plan',
        pageInfo: PageInfoHelper.semesterPlan,
        icon: Icons.view_column_outlined,
        lead: 'Open Semester planner in Degree to map out your remaining courses. The preview assumes you pass courses in earlier planned terms. Sign in to sync your plan across devices.',
        keywords: ['forecast', 'credits', 'prerequisites', 'named plans', 'graduation', 'CDC', 'drag', 'undo'],
        steps: [
          'Open the plan name to start a new plan, duplicate one or change the first semester.',
          'Use Compulsory courses or the add-to-plan icon in Degree Audit. For a choice, pick one course and a semester.',
          'Drag courses by the grip or use their menu. Undo recent edits from the toolbar.',
          'Hover or use Highlight dependencies to trace prerequisite paths. Availability estimates reflect past offerings.',
          'Choose What if? to test moves, try a repeat or check a minor. Select a semester to compare progress by that date. Add PS-II to compare coursework before placement.',
          'Pin courses in the preview and choose Balance workload. Review the proposed moves, then apply them or save as a new plan. Grade assumptions stay in the preview.',
          'Expand Graduation outlook to review projected core and elective gaps. Confirm eligibility with your department.',
          'Choose Build this semester to check current sections, then generate a week.',
        ],
      ),
      const GuideTopic(
        title: 'What if? Compare semester plans',
        anchor: 'semester-scenario',
        pageInfo: PageInfoHelper.semesterScenario,
        icon: Icons.science_outlined,
        lead: 'Try different courses, grades and workloads in Semester planner. Open What if? to compare changes before saving.',
        keywords: ['balance', 'pins', 'repeat', 'CGPA', 'minor', 'PS-II', 'what if'],
        steps: [
          'Choose a comparison date and use the course menus to move or remove courses and try expected grades.',
          'Pick a minor to see missing requirements and explore courses. Check for new prerequisite warnings.',
          'Pin fixed courses and select Balance workload. Review each suggested move before applying or saving a copy.',
        ],
      ),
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
        title: 'CGPA trends',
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
          'Pick a branch to see what each course counts as. You can also show only courses running now. On a phone, both are behind Filters.',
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
          'Tap the star to save an elective, then tap Compare to see your saved ones side by side.',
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
      const GuideTopic(
        title: 'Finding electives that fit',
        anchor: 'elective-finder',
        pageInfo: PageInfoHelper.electiveFinder,
        icon: Icons.manage_search,
        lead:
            'Start in Electives and open the finder. Pick the timetable you want to keep and try different combinations around its classes.',
        keywords: ['electives', 'combinations', 'fit', 'generator'],
      ),
      const GuideTopic(
        title: 'Elective shortlist',
        anchor: 'shortlist',
        pageInfo: PageInfoHelper.shortlist,
        icon: Icons.star_outline,
        lead:
            'Star courses in Electives to keep your options together. Open the shortlist to compare those courses before adding any to your plan.',
        keywords: ['elective shortlist', 'starred', 'compare'],
      ),
      GuideTopic(
        title: 'Minors',
        anchor: 'minors',
        icon: Icons.workspace_premium_outlined,
        lead:
            'Every minor on offer and the courses it needs. If you have added your grades, you can see what you have finished and what is left.',
        steps: [
          'Tap a minor to see its courses. The ones you have started come first, with what is left.',
          'With your branch in Profile, each course your degree already makes compulsory is marked. At most 2 of them, 6 units in all, count towards a minor.',
          'Will it count shows your CGPA and units in those courses.',
        ],
        pageInfo: PageInfoHelper.minors,
        keywords: ['minor', 'programme', 'program', 'requirements', 'progress'],
      ),
      const GuideTopic(
        title: 'Course pages',
        anchor: 'course-page',
        pageInfo: PageInfoHelper.course,
        icon: Icons.menu_book_outlined,
        lead:
            'Tap a course code to open its page. It shows what you need to take first, what the course lets you take later, and when it ran and who taught it.',
        steps: [
          'Prerequisites: sometimes you need every course in the list, sometimes any one of them. The ones you have done are marked.',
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
            'See where you sit for each exam. Tabulr takes the courses from the timetable you have in use and your ID from your profile, then finds your rooms. You also get each date, the session and how many days are left.',
        steps: [
          'Tabulr uses the timetable marked In use in My timetables. To change it, tap Use this one on another card.',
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
      const GuideTopic(
        title: 'Faculty details',
        anchor: 'person',
        pageInfo: PageInfoHelper.person,
        icon: Icons.person_outline,
        lead:
            'Open a name in Faculty to see how to contact an instructor. Check what they teach this semester before choosing a section.',
        keywords: ['instructor', 'professor', 'faculty', 'chamber', 'teacher'],
      ),
      GuideTopic(
        title: 'Updates',
        anchor: 'announcements',
        icon: Icons.campaign,
        lead:
            'Students at your campus post extra classes, schedule changes and exam updates. Check the source and confirmations before relying on a post. Sign in with a Pilani, Goa or Hyderabad campus account to see Updates.',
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
          'Ask it to compare two plans or suggest a repair for a clash. Review proposed changes in Tabulr before saving.',
          'When it makes a timetable, it gives you a link that opens it in Tabulr, ready to import.',
          'It can also tell you which courses usually run next semester, what a minor needs, your exam rooms and important dates.',
          'You decide whether to import a suggested plan. Your saved timetables stay unchanged until you edit them in Tabulr.',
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
            'Choose the Tabulr theme or try another colour palette, including AMOLED. Preview the light and dark versions before you decide.',
        steps: [
          'Open Appearance from the sidebar, or search for Change Theme.',
          'Choose Light, Dark or System. System follows your device.',
          'Choose Create theme, name it and pick two colours with sliders or hex codes. Preview both modes, then Save & apply. Create another theme anytime, or use the pencil on a saved theme to rename, recolour or delete it. Search for its name in the command palette to switch.',
          'Compare the sample week, workspace icons and button shape on each card. The icons show the main areas in order.',
          'Tap anywhere on a card to use its theme. Open Week preferences in the editor to choose a different colour for a course.',
        ],
        keywords: [
          'theme',
          'dark mode',
          'light mode',
          'colours',
          'colors',
          'amoled',
          'palette',
          'light mode',
          'system mode',
          'dracula',
          'appearance',
        ],
      ),
      const GuideTopic(
        title: 'Where it runs, and offline',
        anchor: 'offline-and-platforms',
        icon: Icons.devices,
        lead:
            'Install Tabulr from your browser for quick access. Check the sync status before switching devices, especially if you have been offline.',
        steps: [
          'Sign in with the same account and select the same campus to sync drafts, named checkpoints, registration marks, week preferences, study groups and semester plans.',
          'Automatic backups, deleted plans and offline conflicts stay on this device. Guest work stays local too.',
          'On the web, use Offline timetable in More timetable actions to keep a read-only copy of one week. Anyone using this browser can see it. Signing out or switching campuses removes it.',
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
      const GuideTopic(
        title: 'Check service status',
        anchor: 'status',
        pageInfo: PageInfoHelper.serviceStatus,
        icon: Icons.monitor_heart_outlined,
        lead: 'Check when campus data last changed and whether this device can reach Tabulr services. You can copy a report without account details.',
        keywords: ['diagnostics', 'data freshness', 'connection'],
        steps: ['Open Service status under Help & support.', 'Check again or copy diagnostics to include with a report.'],
      ),
      const GuideTopic(
        title: 'When the service is unavailable',
        anchor: 'maintenance',
        pageInfo: PageInfoHelper.maintenance,
        icon: Icons.construction_outlined,
        lead:
            'If a maintenance notice replaces the app, check the message for an expected return time. Try again after the interruption ends.',
        keywords: ['outage', 'maintenance', 'downtime', 'interruption'],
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
        pageInfo: PageInfoHelper.about,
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
          'handbook',
          'manual',
          'documentation',
          'how to',
          'tutorial',
        ],
      ),
    ],
  ),
];

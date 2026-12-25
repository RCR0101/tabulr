import 'package:flutter/material.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dialog.dart';
import '../screens/guide_screen.dart';
import 'guide_content.dart';
import 'page_transitions.dart';

class PageInfoHelper {
  PageInfoHelper._();

  static void show(BuildContext context, PageInfo info) {
    final scheme = Theme.of(context).colorScheme;
    final topics = guideTopics.where(
      (topic) => identical(topic.pageInfo, info),
    );
    final anchor = topics.isEmpty ? null : topics.first.anchor;

    AppDialog.adaptive(
      context: context,
      title: info.title,
      icon: Icons.info_outline,
      content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(14, 4, 0, 4),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(color: scheme.primary, width: 3),
                  ),
                ),
                child: Text(
                  info.purpose,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              if (info.features.isNotEmpty) ...[
                const SizedBox(height: 14),
                ...List.generate(info.features.length, (i) {
                  final f = info.features[i];
                  return Column(
                    children: [
                      if (i > 0)
                        Divider(
                          height: 1,
                          color: scheme.outlineVariant.withValues(alpha: 0.3),
                        ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 28,
                              child: Icon(
                                f.icon,
                                size: 18,
                                color: scheme.primary,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text.rich(
                                TextSpan(
                                  children: [
                                    TextSpan(
                                      text: '${f.label}  ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    TextSpan(
                                      text: f.description,
                                      style: TextStyle(
                                        color: scheme.onSurface.withValues(
                                          alpha: 0.7,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                style: Theme.of(
                                  context,
                                ).textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurface,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                }),
              ],
            ],
          ),
      actions: [
        if (anchor != null)
          AppButton(
            label: 'Read the guide',
            icon: Icons.auto_stories_outlined,
            variant: AppButtonVariant.ghost,
            onTap: () {
              Navigator.of(context).pop();
              Navigator.of(context).push(
                FadeSlidePageRoute<void>(
                  page: GuideScreen(initialAnchor: anchor),
                  settings: RouteSettings(name: '/guide#$anchor'),
                ),
              );
            },
          ),
        AppButton(label: 'Got it', onTap: () => Navigator.of(context).pop()),
      ],
    );
  }

  static Widget infoButton(BuildContext context, PageInfo info, {Key? key}) {
    return IconButton(
      key: key,
      icon: const Icon(Icons.info_outline, size: 20),
      tooltip: 'Page info',
      onPressed: () => show(context, info),
    );
  }

  static final timetableCreator = PageInfo(
    title: 'Timetable Editor',
    purpose:
        'Build your timetable for the semester. Your courses, exams and week are all on this page.',
    features: [
      FeatureInfo(
        Icons.library_books_outlined,
        'Course browser',
        'Catalog is for finding courses; My Plan shows the ones you picked and their exams',
      ),
      FeatureInfo(
        Icons.auto_awesome_mosaic_outlined,
        'Build',
        'let Tabulr make a timetable for you, or pick sections yourself with Add / Replace',
      ),
      FeatureInfo(
        Icons.view_week_outlined,
        'How it looks',
        'show the week, one day at a time on a phone, or a list, and change the size',
      ),
      FeatureInfo(
        Icons.touch_app_outlined,
        'Section details',
        'tap a class to see its instructor, room and timings',
      ),
      FeatureInfo(
        Icons.undo_rounded,
        'Save and undo',
        'undo mistakes, and save when you are done; on a phone, Save is at the bottom',
      ),
      FeatureInfo(
        Icons.ios_share_rounded,
        'Share and export',
        'send a link or code, or save it as a picture, calendar or .tt file',
      ),
      FeatureInfo(
        Icons.keyboard,
        'Ctrl+K / Cmd+K',
        'search for anything in Tabulr',
      ),
      FeatureInfo(
        Icons.schedule_outlined,
        'Units vs credit hours',
        'credit hours if you joined in 2026 or later, units if you joined earlier; a timetable uses only one',
      ),
    ],
  );

  static final timetableList = PageInfo(
    title: 'My Timetables',
    purpose:
        'All your saved timetables, with their courses, units and how busy each week is.',
    features: [
      FeatureInfo(
        Icons.swipe_right,
        'Swipe Right',
        'rename or duplicate a timetable',
      ),
      FeatureInfo(Icons.swipe_left, 'Swipe Left', 'delete a timetable'),
      FeatureInfo(
        Icons.view_week_outlined,
        'Weekly preview',
        'see how busy each day is without opening the timetable',
      ),
      FeatureInfo(
        Icons.drag_handle,
        'Custom Order',
        'choose Custom Order, then drag timetables into the order you want',
      ),
      FeatureInfo(
        Icons.add,
        'New Timetable',
        'start with an empty timetable',
      ),
      FeatureInfo(
        Icons.download,
        'Import',
        'add a timetable someone shared with you',
      ),
      FeatureInfo(
        Icons.compare,
        'Compare',
        'see what is different between two timetables',
      ),
      FeatureInfo(
        Icons.keyboard,
        'Ctrl+K / Cmd+K',
        'search for anything in Tabulr',
      ),
    ],
  );

  static final calendar = PageInfo(
    title: 'Calendar',
    purpose:
        'Your classes, exams, events and class updates, week by week.',
    features: [
      FeatureInfo(
        Icons.event_note,
        'Academic Calendar',
        'all the holidays, deadlines and exam dates for the semester',
      ),
      FeatureInfo(
        Icons.add,
        'Add Event',
        'add personal events alongside your classes',
      ),
      FeatureInfo(
        Icons.event_busy,
        'Cancelled classes',
        'mark a class, a course, a day or the whole week as off; it is remembered',
      ),
      FeatureInfo(Icons.restore, 'Restore', 'bring back cancelled classes'),
      FeatureInfo(
        Icons.chevron_right,
        'Week Navigation',
        'move between weeks, or jump back to today',
      ),
      FeatureInfo(
        Icons.view_week_outlined,
        'Calendar options',
        'switch timetables or set the ID used for exam rooms',
      ),
      FeatureInfo(
        Icons.today_outlined,
        'Day list',
        'on a computer, the side list shows one day of the week in full',
      ),
      FeatureInfo(
        Icons.swipe_rounded,
        'On a phone',
        'tap a date at the top, or swipe between days',
      ),
    ],
  );

  static final freeSlotFinder = PageInfo(
    title: 'Free Time',
    purpose:
        'Find the times when you and your friends are all free.',
    features: [
      FeatureInfo(
        Icons.group,
        'Add a Friend',
        'paste the link they shared with you',
      ),
      FeatureInfo(
        Icons.schedule_rounded,
        'Good Times',
        'see up to three times when everyone is free',
      ),
      FeatureInfo(
        Icons.touch_app,
        'Select & Save',
        'pick a free slot and save it as an event on your own calendar',
      ),
    ],
  );

  static final cgpaCalculator = PageInfo(
    title: 'CGPA Calculator',
    purpose:
        'Add your courses and grades to see your SGPA and CGPA.',
    features: [
      FeatureInfo(
        Icons.calendar_view_month_outlined,
        'Semesters',
        'pick a semester at the top; on a phone, tap its name',
      ),
      FeatureInfo(
        Icons.add_rounded,
        'Add Course',
        'add a course with its units and grade',
      ),
      FeatureInfo(
        Icons.file_download_outlined,
        'Import from Timetable',
        'add the courses from one of your timetables',
      ),
      FeatureInfo(
        Icons.picture_as_pdf_outlined,
        'Import Performance Sheet',
        'read your grades from the PDF',
      ),
      FeatureInfo(
        Icons.school_outlined,
        'Load CDCs',
        'add the compulsory courses for your branch',
      ),
      FeatureInfo(
        Icons.flag_outlined,
        'Reach a target',
        'the grades, SGPA or retakes it takes to get the CGPA you want',
      ),
      FeatureInfo(
        Icons.schedule_outlined,
        'Units vs credit hours',
        "credit hours if you joined in 2026 or later, units if you joined earlier; you can't mix the two",
      ),
    ],
  );

  static final examSeating = PageInfo(
    title: 'Exam Seating',
    purpose:
        'See your room, date and time for every exam.',
    features: [
      FeatureInfo(
        Icons.search_rounded,
        'Add courses',
        'search for a course, or add them from one of your timetables',
      ),
      FeatureInfo(
        Icons.badge_outlined,
        'Find rooms',
        'enter your ID once to check all your courses',
      ),
      FeatureInfo(
        Icons.calendar_month_outlined,
        'Exam plan',
        'your exams in date order, with the days left',
      ),
      FeatureInfo(
        Icons.save_outlined,
        'Save',
        'keep your ID and courses for next time',
      ),
      FeatureInfo(
        Icons.refresh_rounded,
        'Refresh',
        'check for a newer seating list; you can also pull down',
      ),
    ],
  );

  static final acadDrives = PageInfo(
    title: 'Academic Drives',
    purpose:
        'Past papers, notes and slides shared by students, sorted by course.',
    features: [
      FeatureInfo(
        Icons.cloud_upload_outlined,
        'Submit Resource',
        'submit a Google Drive link for a course; files are not uploaded here',
      ),
      FeatureInfo(
        Icons.search,
        'Search',
        'find a course by code or title; inside a course, search also finds files by the words in them, except scans',
      ),
      FeatureInfo(
        Icons.star_outline_rounded,
        'Star Courses',
        'keep the courses you use most at the top',
      ),
      FeatureInfo(
        Icons.bookmarks_outlined,
        'Bookmarks',
        'save a file so you can find it again',
      ),
      FeatureInfo(
        Icons.folder_copy_outlined,
        'Folders',
        'open drives and folders like you would on your computer',
      ),
      FeatureInfo(
        Icons.download_rounded,
        'Open and Download',
        'open the original drive, or download files, folders or all the papers for your next exam as a ZIP',
      ),
    ],
  );

  static final profChambers = PageInfo(
    title: 'Faculty',
    purpose:
        'Find a professor\'s chamber and contact details, and see what they have taught.',
    features: [
      FeatureInfo(
        Icons.search,
        'Search',
        'by name, chamber, or a course they teach',
      ),
      FeatureInfo(
        Icons.filter_list_rounded,
        'Who is listed',
        'people with a chamber to begin with; you can also pick everyone teaching this semester, or everyone on record',
      ),
      FeatureInfo(
        Icons.history_rounded,
        'Courses taught',
        'open anyone to see what they teach now and taught before; a class listed under several codes counts once',
      ),
      FeatureInfo(Icons.refresh, 'Refresh', 'reload the latest data'),
    ],
  );

  static final generator = PageInfo(
    title: 'Timetable Generator',
    purpose:
        'Choose your courses and what you want from your week. You get timetables with no clashes, best match first.',
    features: [
      FeatureInfo(
        Icons.playlist_add_check,
        'Courses',
        'choose what you must take and what is optional, or start from the courses in your timetable',
      ),
      FeatureInfo(
        Icons.schedule,
        'Time limits',
        'limit the hours in a day, or keep mornings, evenings or whole days free',
      ),
      FeatureInfo(
        Icons.person_off_outlined,
        'Avoid',
        "leave out instructors, times or labs you don't want",
      ),
      FeatureInfo(
        Icons.tune,
        'What matters most',
        'say which matters more: a free day, light days, or exam spacing',
      ),
      FeatureInfo(
        Icons.compare_arrows,
        'Compare results',
        'shortlist options and put them side by side',
      ),
      FeatureInfo(
        Icons.insights_outlined,
        'Why this rank',
        'see why a result is where it is, and keep what you like about it',
      ),
      FeatureInfo(
        Icons.tune,
        'No matches',
        'see which limits you could loosen; nothing changes unless you choose it',
      ),
    ],
  );

  static final addSwap = PageInfo(
    title: 'Add courses',
    purpose:
        'Every course at your campus this semester. Open one and pick the sections you want.',
    features: [
      FeatureInfo(
        Icons.search,
        'Search',
        'by course code or any part of the title',
      ),
      FeatureInfo(
        Icons.filter_alt_outlined,
        'Filter',
        'show one department, or only what fits your week',
      ),
      FeatureInfo(
        Icons.warning_amber_rounded,
        'Clash marks',
        'sections that clash are marked before you pick them',
      ),
      FeatureInfo(
        Icons.layers_outlined,
        'Section types',
        'a course may need one lecture, one tutorial and one practical',
      ),
    ],
  );

  static final quickReplace = PageInfo(
    title: 'Replace a course',
    purpose:
        'For when a section fills up or you want a different course. Pick the course, choose an option, and see the new week before you use it.',
    features: [
      FeatureInfo(
        Icons.event_busy_outlined,
        'Section is full',
        'lists the other sections that work; tap Full too to rule one out',
      ),
      FeatureInfo(
        Icons.swap_horiz,
        'Swap the course',
        'courses that fit your week come first, then ones that need something else to move',
      ),
      FeatureInfo(
        Icons.shield_outlined,
        'What should stay the same?',
        'keep free days or instructors where possible, and name courses that must never move',
      ),
      FeatureInfo(
        Icons.preview_outlined,
        'New week',
        'an option may move up to two other sections; each one is listed',
      ),
      FeatureInfo(
        Icons.undo,
        'Undo',
        'undo the change like any other',
      ),
    ],
  );

  static final trimTimetable = PageInfo(
    title: 'Trim to Fit',
    purpose:
        'Picked too many courses? See which ones to drop to get back under the limit.',
    features: [
      FeatureInfo(
        Icons.push_pin_outlined,
        'Keep',
        'mark the courses you will not drop',
      ),
      FeatureInfo(
        Icons.content_cut,
        'Suggestions',
        'the fewest courses to drop to get under the limit',
      ),
      FeatureInfo(
        Icons.calculate_outlined,
        'Running total',
        'see your total change as you choose',
      ),
    ],
  );

  static final sampleTimetables = PageInfo(
    title: 'Sample Timetables',
    purpose:
        'Ready-made timetables with the compulsory courses for your branch and semester, and no clashes.',
    features: [
      FeatureInfo(
        Icons.school_outlined,
        'Your branch',
        'choose your branch and semester, and a second branch if you have one',
      ),
      FeatureInfo(
        Icons.rule_rounded,
        'Choices',
        'if you can choose between two courses, pick yours',
      ),
      FeatureInfo(
        Icons.swipe_rounded,
        'Samples',
        'look through the results, best ones first',
      ),
      FeatureInfo(
        Icons.add_task_rounded,
        'Use a sample',
        'add it to your open timetable, save it as a new one, or replace an old one',
      ),
      FeatureInfo(
        Icons.edit_outlined,
        'Change selection',
        'try another branch or semester',
      ),
    ],
  );

  static final archivedTimetables = PageInfo(
    title: 'Archived Timetables',
    purpose:
        'Your timetables from past semesters. You can still open them and use them in the CGPA calculator.',
    features: [
      FeatureInfo(
        Icons.inventory_2_outlined,
        'Past semesters',
        'listed below your current timetables',
      ),
      FeatureInfo(
        Icons.visibility_outlined,
        'Read only',
        'you can look, but not change anything',
      ),
      FeatureInfo(
        Icons.file_download_outlined,
        'Still importable',
        'add their courses to your CGPA',
      ),
    ],
  );

  static final timetableComparison = PageInfo(
    title: 'Compare Timetables',
    purpose:
        'Shows only what changes between two of your timetables.',
    features: [
      FeatureInfo(
        Icons.compare,
        'What differs',
        'sections, times and instructors that are not the same in both',
      ),
      FeatureInfo(
        Icons.view_week_outlined,
        'Both weeks',
        'side by side on a computer, with matching classes faded',
      ),
      FeatureInfo(
        Icons.insights_outlined,
        'Stats',
        'units, class hours, free days and gaps for each',
      ),
    ],
  );

  static final electives = PageInfo(
    title: 'Electives',
    purpose:
        'All your discipline, humanities and open electives in one place.',
    features: [
      FeatureInfo(
        Icons.category_outlined,
        'Pools',
        'switch between the three kinds; on a phone, tap the name at the top',
      ),
      FeatureInfo(
        Icons.check_circle_outline,
        'Already taken',
        'courses in your CGPA calculator are marked',
      ),
      FeatureInfo(
        Icons.add_circle_outline,
        'Add',
        'add a section to the timetable you came from',
      ),
      FeatureInfo(
        Icons.auto_awesome_mosaic_outlined,
        'Find electives that fit',
        'say how many of each kind you want and pick from whole weeks with no clashes',
      ),
      FeatureInfo(
        Icons.star_outline_rounded,
        'Shortlist',
        'tap the star to save an elective, then compare your saved ones side by side',
      ),
      FeatureInfo(
        Icons.filter_alt_outlined,
        'Clashes',
        "electives that don't fit are hidden; turn the filter off to see why",
      ),
    ],
  );

  static final courseCatalog = PageInfo(
    title: 'Course Catalog',
    purpose:
        'Every course Tabulr knows about, even ones not running this semester.',
    features: [
      FeatureInfo(
        Icons.library_books_outlined,
        'Search',
        'find a course by name, code or topic',
      ),
      FeatureInfo(
        Icons.history_rounded,
        'Last offered',
        'show what is running now, not running, or new this semester',
      ),
      FeatureInfo(
        Icons.menu_book_outlined,
        'Course pages',
        "see a course's prerequisites, what it leads to, and who taught it",
      ),
      FeatureInfo(
        Icons.category_outlined,
        'For your branch',
        'show only CDCs, DELs, HUELs or OPELs',
      ),
    ],
  );

  static final minors = PageInfo(
    title: 'Minors',
    purpose:
        'Every minor, the courses it needs, and how far along you are.',
    features: [
      FeatureInfo(
        Icons.workspace_premium_outlined,
        'Programmes',
        'see the minors on offer',
      ),
      FeatureInfo(
        Icons.donut_large,
        'Progress',
        'what you have done and what is left, from your CGPA calculator',
      ),
      FeatureInfo(
        Icons.playlist_add_check,
        'Remaining',
        'the courses you still need to finish it',
      ),
    ],
  );

  static final courseGuide = PageInfo(
    title: 'Curriculum',
    purpose:
        'What your branch takes each semester: compulsory courses and the electives that count.',
    features: [
      FeatureInfo(
        Icons.school_outlined,
        'Branch',
        'pick your branch, and a second one if you are dual degree; on a phone, tap Change to edit it',
      ),
      FeatureInfo(
        Icons.view_timeline_outlined,
        'By semester',
        'the courses for each semester',
      ),
    ],
  );

  static final cgpaTarget = PageInfo(
    title: 'Reach a target',
    purpose:
        'Set the CGPA you want once, then compare the ways to get there.',
    features: [
      FeatureInfo(
        Icons.calculate_outlined,
        'This semester',
        'the grade you would need in each course; tap one to fix it and the rest adjust',
      ),
      FeatureInfo(
        Icons.event_outlined,
        'Next semester',
        'the SGPA you would need for the load you plan to take',
      ),
      FeatureInfo(
        Icons.refresh_rounded,
        'Retakes',
        'what repeating a course could do to your CGPA, with or without reaching the target. Check with BITS that you are allowed to',
      ),
      FeatureInfo(
        Icons.report_gmailerrorred_outlined,
        'Out of reach',
        'says so plainly, and points to a way that can get there',
      ),
    ],
  );

  static final cgpaTrajectory = PageInfo(
    title: 'CGPA Trajectory',
    purpose:
        'Your SGPA and CGPA for every semester, as a chart.',
    features: [
      FeatureInfo(
        Icons.trending_up,
        'Trend',
        'see how your CGPA has moved',
      ),
      FeatureInfo(
        Icons.flag_outlined,
        'Target line',
        'your target from Reach a target, shown on the chart',
      ),
    ],
  );

  static final profile = PageInfo(
    title: 'Profile',
    purpose:
        'Your ID, branch, semester and joining year. Fill them in once and Tabulr uses them everywhere.',
    features: [
      FeatureInfo(
        Icons.badge_outlined,
        'ID number',
        'used to find your exam rooms',
      ),
      FeatureInfo(
        Icons.school_outlined,
        'Branch',
        'used to show your compulsory courses and curriculum',
      ),
      FeatureInfo(
        Icons.calendar_month_outlined,
        'Semester',
        'the semester you are usually planning for',
      ),
    ],
  );

  static final bugReport = PageInfo(
    title: 'Report a Problem',
    purpose:
        "Tell us if something is broken, or if a course doesn't match the official timetable.",
    features: [
      FeatureInfo(
        Icons.add,
        'Report',
        'say what you did and what went wrong',
      ),
      FeatureInfo(
        Icons.forum_outlined,
        'Follow up',
        'read our replies and see if it is fixed',
      ),
    ],
  );

  static final academicFaq = PageInfo(
    title: 'Academic Rules',
    purpose:
        'Simple answers to common questions about BITS rules, each with the rule it comes from.',
    features: [
      FeatureInfo(
        Icons.search,
        'Search',
        'look for any word, like attendance or repeat',
      ),
      FeatureInfo(
        Icons.category_outlined,
        'Categories',
        'grades, attendance, registration, Practice School and more',
      ),
      FeatureInfo(
        Icons.menu_book_outlined,
        'Sources',
        'every answer names the rule it came from',
      ),
    ],
  );

  static final announcements = PageInfo(
    title: 'Updates',
    purpose:
        'News about your courses, posted by students: extra classes, changes and exam updates.',
    features: [
      FeatureInfo(Icons.add, 'Post', 'share news about a course'),
      FeatureInfo(
        Icons.arrow_upward_rounded,
        'Vote',
        'vote useful posts up',
      ),
      FeatureInfo(Icons.flag_outlined, 'Flag', 'report something that is wrong'),
      FeatureInfo(
        Icons.check_circle_outline,
        'Verify',
        'say if a post is right or wrong',
      ),
    ],
  );

  static final degreeAudit = PageInfo(
    title: 'Degree Audit',
    purpose:
        'See which core courses you have finished, which are left, and what could hold you up.',
    features: [
      FeatureInfo(
        Icons.fact_check_outlined,
        'Core progress',
        'what is done and what is left, from the grades you have added',
      ),
      FeatureInfo(
        Icons.account_tree_outlined,
        'Could hold you up',
        "courses that others depend on, or that don't run often",
      ),
      FeatureInfo(
        Icons.info_outline,
        'Not covered',
        'electives are counted but not checked against what you need to graduate; confirm with your department',
      ),
    ],
  );

  static final List<PageInfo> all = [
    degreeAudit,
    timetableCreator,
    timetableList,
    calendar,
    freeSlotFinder,
    cgpaCalculator,
    examSeating,
    acadDrives,
    profChambers,
    announcements,
    generator,
    addSwap,
    quickReplace,
    trimTimetable,
    sampleTimetables,
    archivedTimetables,
    timetableComparison,
    electives,
    courseCatalog,
    minors,
    courseGuide,
    cgpaTarget,
    cgpaTrajectory,
    profile,
    bugReport,
    academicFaq,
  ];
}

class PageInfo {
  final String title;
  final String purpose;
  final List<FeatureInfo> features;

  const PageInfo({
    required this.title,
    required this.purpose,
    this.features = const [],
  });
}

class FeatureInfo {
  final IconData icon;
  final String label;
  final String description;

  const FeatureInfo(this.icon, this.label, this.description);
}

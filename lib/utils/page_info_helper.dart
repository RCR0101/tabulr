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

    AppDialog.adaptive<bool>(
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
          Builder(builder: (dialog) => AppButton(
            label: 'Read the guide',
            icon: Icons.auto_stories_outlined,
            variant: AppButtonVariant.ghost,
            onTap: () => Navigator.of(dialog).pop(true),
          )),
        Builder(builder: (dialog) => AppButton(
          label: 'Got it', onTap: () => Navigator.of(dialog).pop())),
      ],
    ).then((read) {
      if (read != true || !context.mounted || anchor == null) return;
      Navigator.of(context).push(FadeSlidePageRoute<void>(
        page: GuideScreen(initialAnchor: anchor),
        settings: RouteSettings(name: '/guide#$anchor'),
      ));
    });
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
      FeatureInfo(Icons.push_pin_outlined, 'Favourite sections',
          'pin a section in the browser or a replacement preview. Pins rise to the top within a course and do not lock it. Tap names, rooms and exam dates to copy them.'),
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
        'tap a class for timings, instructor, room, upcoming exam and past papers. Sign in for exam seating.',
      ),
      FeatureInfo(
        Icons.undo_rounded,
        'Save and undo',
        'undo mistakes, and save when you are done; on a phone, Save is at the bottom',
      ),
      FeatureInfo(
        Icons.ios_share_rounded,
        'Share and export',
        'share busy hours or the full timetable, export a file or subscribe to a live calendar link',
      ),
      FeatureInfo(Icons.school_outlined, 'Add compulsory courses',
        'choose your branch and year. The semester list follows the odd or even term offered on campus.'),
      FeatureInfo(Icons.fact_check_outlined, 'Registration',
        'open Use beside ERP on the web or Register on mobile. Mark what you got or what is full, and test backups.'),
      FeatureInfo(Icons.history, 'Versions & changes',
        'open the editor menu to name a checkpoint, recover a draft or review schedule changes'),
      FeatureInfo(Icons.grid_on_outlined, 'Week preferences',
        'choose course colours and hours to avoid. Tap a free cell to search sections or filter by HUEL, DEL, OPEL or CDC for your branch.',

      ),
      FeatureInfo(
        Icons.keyboard_outlined,
        'Keyboard and right-click',
        'on a computer, arrows move between classes, Enter opens one and Delete removes it. Press ? for every key, or right-click a class for its menu.',
      ),
      FeatureInfo(
        Icons.keyboard,
        'Ctrl+K / Cmd+K',
        'try a department and title like ME fluid mechanics, or next exam for papers and seating. Type ? for guides.',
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
      FeatureInfo(Icons.link_rounded, 'Manage shared links',
          'open More timetable actions to copy or revoke your timetable, availability and calendar links across devices.'),
      FeatureInfo(
        Icons.more_vert,
        'Plan menu',
        'choose Duplicate and edit to open a separate copy. You can also rename, set a default or delete a plan',
      ),
      FeatureInfo(
        Icons.more_horiz_rounded,
        'More timetable actions',
        'open the menu beside sorting for deleted plans, conflicts and Clear all plans. On web you can also save one offline timetable.',
      ),
      FeatureInfo(
        Icons.view_week_outlined,
        'Weekly preview',
        'see how busy each day is without opening the timetable',
      ),
      FeatureInfo(Icons.swipe, 'Swipe a card',
          'swipe right for Rename or Duplicate, or left for Delete when available'),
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
        'choose Share code or link, paste course and section codes, read a screenshot on the web, or bring back a .tt backup',
      ),
      FeatureInfo(
        Icons.compare,
        'Compare',
        'see what is different between two timetables',
      ),
      FeatureInfo(
        Icons.keyboard,
        'Ctrl+K / Cmd+K',
        'search for courses or tools, pin a result or type ? to browse the guide',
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
        'Academic dates',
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
        'use Add a friend for a shared timetable or Availability link for busy hours only',
      ),
      FeatureInfo(
        Icons.schedule_rounded,
        'Good Times',
        'see up to three times when everyone is free',
      ),
      FeatureInfo(
        Icons.touch_app,
        'Select & Save',
        'share a proposed time or save an event on your own calendar',
      ),
      FeatureInfo(
        Icons.groups_outlined,
        'Study groups',
        'save the selection under a name. Reopening a group checks access to every link again.',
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
        'tap Import to read every grade from the PDF',
      ),
      FeatureInfo(
        Icons.school_outlined,
        'Add compulsory courses',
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
    title: 'Acad Drives',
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
      FeatureInfo(Icons.star_outline, 'Starred', 'star a person and use Starred to find them again on this device'),
      FeatureInfo(Icons.refresh, 'Refresh', 'reload the latest data'),
    ],
  );

  static final generator = PageInfo(
    title: 'Timetable Generator',
    purpose:
        'Choose your courses and what you want from your week. You get timetables with no clashes, best match first.',
    features: [
      FeatureInfo(Icons.bookmarks_outlined, 'Generator presets',
          'save preferences and ranking weights on this device or use a starter preset. Applying one keeps your current course choices.'),
      FeatureInfo(Icons.playlist_add_check, 'Add my core courses',
          'choose from the same odd or even semesters as Sample Timetables. These courses go in the mandatory list.'),
      FeatureInfo(Icons.grid_on_outlined, 'Week preferences',
          'hours marked in the editor are added to your time preferences. Check the suggested weeks for exceptions.'),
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
        Icons.swap_horiz_rounded,
        'Flip through options',
        'see each week in full, with what changes outlined. Use the arrows, or swipe the week on a phone',
      ),
      FeatureInfo(
        Icons.compare_arrows,
        'Compare options',
        'tick up to four and put them side by side',
      ),
      FeatureInfo(
        Icons.insights_outlined,
        'Why this rank',
        'open Details to see why a result is where it is, and keep what you like about it',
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
        'taken from your profile, or choose them here, with a second branch if you have one',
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
        'Shows what changes between two, three or four of your timetables.',
    features: [
      FeatureInfo(
        Icons.compare,
        'What differs',
        'sections, times and instructors that are not the same in all of them',
      ),
      FeatureInfo(
        Icons.view_week_outlined,
        'Whole weeks',
        'side by side on a computer, with matching classes faded',
      ),
      FeatureInfo(
        Icons.insights_outlined,
        'Stats',
        'compare gaps, 8 AM starts, latest finish, close exams and sections without a direct backup. A backup means a timetable fit, with no seat guarantee',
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
      FeatureInfo(Icons.undo_rounded, 'Return to results',
          'your search stays in place when you open a course and go back. Reset filters offers an Undo action. Find recently viewed courses in the command palette.'),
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
        'show only compulsory courses (CDC) or discipline (DEL), humanities (HUEL) or open (OPEL) electives',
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
        'what is left to take, by name, and what you have done, from your CGPA calculator',
      ),
      FeatureInfo(
        Icons.playlist_add_check,
        'Will it count?',
        "at most 2 of your degree's compulsory courses, 6 units in all, can count towards a minor",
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
    title: 'CGPA Trends',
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
        'News about your courses, posted by students, in date order with your exams.',
    features: [
      FeatureInfo(Icons.add, 'Post an update', 'share news about a course'),
      FeatureInfo(Icons.filter_list_rounded, 'Course buttons', 'show one course, or what is past'),
      FeatureInfo(
        Icons.thumb_up_outlined,
        'Helpful',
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
        'Track core progress and see all your courses by semester.',
    features: [
      FeatureInfo(
        Icons.fact_check_outlined,
        'Courses by semester',
        'All shows saved courses and remaining cores. Cleared shows passing results. Retake and To do focus on core requirements. Use the add-to-plan icon to schedule one.',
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

  static const versions = PageInfo(
    title: 'Versions & changes',
    purpose: 'Keep a copy before you experiment, or return to an earlier version of this timetable.',
    features: [
      FeatureInfo(Icons.bookmark_add_outlined, 'Save checkpoint',
          'Name a version you want to revisit. Your eight most recent named checkpoints sync when signed in.'),
      FeatureInfo(Icons.cloud_done_outlined, 'Not saved',
          'Changes you left without saving. Wait for Synced before switching devices. Removing one removes it across your account.'),
      FeatureInfo(Icons.history, 'Automatic backups',
          'Copies from earlier saves and conflicting edits stay on this device.'),
      FeatureInfo(Icons.restore, 'Restore',
          'puts that version in the editor, with current class times. View shows its whole week first. Save to keep it, or Undo.'),
      FeatureInfo(Icons.copy_rounded, 'Save as a new timetable',
          'Create a separate timetable to keep both versions. Use this if a section has disappeared.'),
    ],
  );

  static const recovery = PageInfo(
    title: 'Deleted plans & conflicts',
    purpose: 'Recover a deleted timetable or an offline conflict as a separate plan.',
    features: [
      FeatureInfo(Icons.devices, 'Local history',
          'The ten most recent copies are kept on this device for the current account and campus. Clearing browser storage removes them.'),
      FeatureInfo(Icons.preview_outlined, 'Preview',
          'Expand an entry to check its date, sections and weekly grid.'),
      FeatureInfo(Icons.restore_from_trash_outlined, 'Recover as copy',
          'Return to My timetables to open the recovered plan. The existing timetable stays unchanged.'),
    ],
  );

  static const registration = PageInfo(
    title: 'Registration',
    purpose: 'Track your progress alongside the official registration portal. Only ERP can register you.',
    features: [
      FeatureInfo(Icons.sync_rounded, 'Shared availability',
          'Where enabled, Auto checks every 15 minutes. Open the refresh menu to see when the next check is due or switch to manual updates. A reported closure never changes your marks. Confirm availability in ERP.'),
      FeatureInfo(Icons.keyboard_rounded, 'Keyboard and undo',
          'Use up and down to choose a section, S for Got it, F for Full and R to reopen. Undo or Ctrl/⌘ Z takes back the last mark or swap made here.'),
      FeatureInfo(Icons.picture_in_picture_alt_outlined, 'Use beside ERP',
          'On the web, move the checklist beside ERP or use the split icon for a separate window. Keep Registration open. For MATH F112, tap F112 to copy it. Copy the COM number separately if available.'),
      FeatureInfo(Icons.check_box_outlined, 'Got it on ERP',
          'Tap this once you have the section on ERP. Tabulr then keeps it in place when it looks for other weeks. Tap it again to undo.'),
      FeatureInfo(Icons.filter_list, 'Remaining',
          'Show only sections you haven’t got yet. Copy the details of one section or the entire list.'),
      FeatureInfo(Icons.block, 'Full',
          'Exclude a closed section. Choose one of the weeks that fit to see it drawn, then Use this week.'),
      FeatureInfo(Icons.low_priority_rounded, 'Backups',
          'Tabulr asks what you would take if each section filled up. The ranking icon beside a section changes its list: other sections first, then other courses if none is left. Course backups are the same list as in Add / Replace.'),
      FeatureInfo(Icons.person_off_outlined, 'Avoid',
          'Choose instructors or hours you would rather not have. Sections with them always come last in your backups and in the weeks that fit, and say why. Instructors are kept for this timetable. Hours are the ones in Week preferences.'),
      FeatureInfo(Icons.bolt_rounded, 'Swap',
          'Mark a section Full and your backups appear at the top, in your order, with what each would change. One tap on Swap puts it on your week, and Undo takes it back. Sections you marked as got stay where they are, unless you change them yourself. The window beside ERP has the same button.'),
      FeatureInfo(Icons.sort, 'Fewest backups first',
          'Prioritise sections with fewer workable swaps. The companion follows the checklist order and shows a suggested replacement when one is found.'),
      FeatureInfo(Icons.sports_esports_outlined, 'Practise',
          'A one-minute run through your timetable: say what you got and what was full, and see what Tabulr offers instead. Nothing is saved.'),
      FeatureInfo(Icons.fact_check_outlined, 'Review',
          'Compare what you got with the starting plan. Copy the review to check it against ERP. Reset starts a new comparison from the current timetable.'),
      FeatureInfo(Icons.science_outlined, 'What if full?',
          'Try up to two sections as if they had filled up. When no direct backup appears, use Find backup to rehearse possible changes. End rehearsal leaves the week unchanged.'),
      FeatureInfo(Icons.cloud_done_outlined, 'Progress',
          'Save current plan saves timetable edits. Your marks sync separately when signed in. Reset clears those marks for this timetable and term on all devices.'),
    ],
  );

  static const semesterScenario = PageInfo(
    title: 'What if?',
    purpose: 'Test a semester plan without changing your academic record.',
    features: [
      FeatureInfo(Icons.event_outlined, 'Compare by date',
          'Choose the end of a semester or the start of PS-II. The left side shows the original plan and the right side shows the preview.'),
      FeatureInfo(Icons.balance, 'Balance workload',
          'Pin courses to keep them in place. Balance looks for individual moves that reduce load differences without adding known prerequisite warnings. Check actual offerings.'),
      FeatureInfo(Icons.replay, 'Test a repeat',
          'Choose a course and an expected grade. Only letter grades affect the CGPA estimate. A repeat replaces the earlier grade.'),
      FeatureInfo(Icons.workspace_premium_outlined, 'Explore a minor',
          'Review missing core requirements and elective overlap. A match is a planning aid. Check double counting and eligibility with your department.'),
      FeatureInfo(Icons.save_outlined, 'Keep the result',
          'Reset discards changes. Apply updates the open plan in one undoable edit. Save as new keeps both plans. Grades and pins stay in the preview.'),
    ],
  );

  static const semesterPlan = PageInfo(
    title: 'Semester planner',
    purpose: 'Place courses in future semesters to check workload and prerequisite order before you decide what to take.',
    features: [
      FeatureInfo(Icons.view_agenda_outlined, 'Semester plans',
          'Open the plan name to create, copy or rename a plan and set its first semester. Set your joining year in Profile for year labels.'),
      FeatureInfo(Icons.add_circle_outline, 'Add a course',
          'Use Compulsory courses to see the ones you haven\'t planned, including retakes. Use the plus beside a semester. Search by title or code and check when the course was last offered.'),
      FeatureInfo(Icons.swap_vert_rounded, 'Move or remove',
          'Drag a course by its grip or use its menu to move or remove it. Undo reverses recent edits in the open plan.'),
      FeatureInfo(Icons.auto_awesome_mosaic_outlined, 'Build this semester',
          'Check current offerings and credit units. Continue to the generator with the included courses. Your plan stays unchanged.'),
      FeatureInfo(Icons.account_tree_outlined, 'Dependencies and availability',
          'Hover over a course or choose Highlight dependencies in its menu. Paths include alternatives. Estimates use up to four matching semesters with recorded offerings.'),
      FeatureInfo(Icons.balance, 'Balance workload',
          'Preview moves across semesters. Pin courses first in What if? to keep them fixed. Placement, thesis and unknown or mixed loads stay put. Check actual offerings.'),
      FeatureInfo(Icons.science_outlined, 'What if?',
          'Try moves, repeat grades and minor courses without changing your transcript. Compare through a semester or before PS-II. Apply placements or save a separate plan.'),
      FeatureInfo(Icons.school_outlined, 'Graduation outlook',
          'Compare passed and projected cores and check elective gaps. Planned courses stay out of your transcript. Confirm graduation eligibility with your department.'),
      FeatureInfo(Icons.school_outlined, 'Check your plan',
          'Review load warnings and remaining core requirements. Earlier planned courses count as passed only in this forecast.'),
      FeatureInfo(Icons.cloud_sync_outlined, 'Sync',
          'Sign in to keep a separate plan for each campus across devices.'),
    ],
  );

  static const serviceStatus = PageInfo(
    title: 'Service status',
    purpose: 'Check which campus services this device can reach and when their data was last updated.',
    features: [
      FeatureInfo(Icons.refresh, 'Check again',
          'A failed check can mean a connection or access problem. Sign in to include Acad Drives.'),
      FeatureInfo(Icons.history, 'Update dates',
          'A missing date means Tabulr could reach the service but could not verify the last update.'),
      FeatureInfo(Icons.copy_rounded, 'Copy diagnostics',
          'Include the version, campus and check results in a problem report. Account details are omitted.'),
    ],
  );

  static const course = PageInfo(
    title: 'Course details',
    purpose: 'Look up a course, check its current sections and follow its prerequisite chain.',
    features: [
      FeatureInfo(Icons.copy_outlined, 'Course code',
          'Copy the code to search for this course elsewhere.'),
      FeatureInfo(Icons.account_tree_outlined, 'Requirements',
          'Sign in to see prerequisites. Check whether you need every course listed or just one of the options.'),
      FeatureInfo(Icons.history, 'Past offerings',
          'Review previous semesters and instructors. Course history cannot guarantee the next offering.'),
    ],
  );

  static const person = PageInfo(
    title: 'Faculty details',
    purpose: 'Find contact information, teaching times and courses associated with an instructor.',
    features: [
      FeatureInfo(Icons.place_outlined, 'Contact',
          'Check the chamber and contact details where available.'),
      FeatureInfo(Icons.calendar_month_outlined, 'Teaching schedule',
          'Check class times before visiting. Gaps do not guarantee the instructor is available.'),
      FeatureInfo(Icons.history, 'Course history',
          'Open a course to see its requirements and previous offerings.'),
    ],
  );

  static const electiveFinder = PageInfo(
    title: 'Find electives that fit',
    purpose: 'Try combinations of electives around your current week and compare the resulting schedules.',
    features: [
      FeatureInfo(Icons.tune, 'Choose a mix',
          'Set the number you want from each pool. Use Only from my shortlist to narrow the results.'),
      FeatureInfo(Icons.view_week_outlined, 'Compare weeks',
          'Set your preferences, then inspect the sections in a suggested week before using it.'),
    ],
  );

  static const shortlist = PageInfo(
    title: 'Elective shortlist',
    purpose: 'Compare starred electives side by side before deciding which ones to try.',
    features: [
      FeatureInfo(Icons.view_column_outlined, 'Compare',
          'Scroll across to check the pool, workload, class schedule, midsem and comprehensive exam for each course.'),
      FeatureInfo(Icons.info_outline, 'Course details',
          'Open a course to check its requirements. Removing it from the shortlist leaves your timetable alone.'),
    ],
  );

  static const about = PageInfo(
    title: 'About Tabulr',
    purpose: 'Meet the people who build Tabulr and maintain the academic data.',
    features: [
      FeatureInfo(Icons.groups_outlined, 'Contributors',
          'See the project contributors and campus admins.'),
      FeatureInfo(Icons.auto_stories_outlined, 'Using Tabulr',
          'Open the student handbook to find instructions for a feature.'),
    ],
  );

  static const signIn = PageInfo(
    title: 'Signing in',
    purpose: 'Choose where to keep your work before you start planning your week.',
    features: [
      FeatureInfo(Icons.login, 'Sign in with Google',
          'Use the same account on each device. Select the same campus to find your saved plans.'),
      FeatureInfo(Icons.person_outline, 'Continue as Guest',
          'Guest work stays on this device. Export a .tt backup before clearing your browser data.'),
    ],
  );

  static const maintenance = PageInfo(
    title: 'Service interruption',
    purpose: 'Tabulr is temporarily unavailable. Read the notice for details about this interruption.',
    features: [
      FeatureInfo(Icons.refresh, 'Try again',
          'Check whether the service is available again. If it is still down, wait before retrying.'),
      FeatureInfo(Icons.monitor_heart_outlined, 'When service returns',
          'Open Service status under Help & support to check your campus data.'),
    ],
  );

  static final List<PageInfo> all = [
    versions,
    recovery,
    registration,
    semesterPlan,
    semesterScenario,
    serviceStatus,
    course,
    person,
    electiveFinder,
    shortlist,
    about,
    signIn,
    maintenance,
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

import 'package:flutter/material.dart';

import 'guide_content.dart';

/// The admin handbook, shown by [GuideScreen]. Keep it consistent with
/// docs/RUNBOOK.md.
final List<GuideSection> adminGuideSections = [
  const GuideSection(
    title: 'Getting started',
    anchor: 'admin-start',
    icon: Icons.play_circle_outline,
    blurb: 'What admins look after, and how the dashboard is laid out.',
    topics: [
      GuideTopic(
        title: 'What being an admin means',
        anchor: 'admin-role',
        icon: Icons.admin_panel_settings_outlined,
        lead:
            "Students trust Tabulr because its data is right this week: sections, rooms, exams, holidays, professors. Admins keep it that way. Almost all of it is uploading the official documents each semester and fixing what the parsers get wrong.",
        steps: [
          'Admin access comes from a document named after your email in the admin_emails collection. An existing admin or the Firebase owner adds it in the Firebase console; sign out and back in afterwards.',
          'Everything you change is live for every student, usually on their next open.',
          'Every bulk upload previews its changes before writing. Read the preview: it is the approval step.',
        ],
        keywords: ['access', 'permission', 'become admin', 'admin_emails'],
      ),
      GuideTopic(
        title: 'Reading the dashboard',
        anchor: 'admin-layout',
        icon: Icons.dashboard_outlined,
        lead:
            "Start with To do at the top, with the state of the data beside it. Below are the editors, then uploads, then this semester's settings.",
        steps: [
          'To do lists what is waiting on you: data still from last term, bug reports, drive links, file reports, chamber corrections, and problems in the current timetable. Tap one to go to the place that fixes it. Amber ones are already wrong for students.',
          'The timetable checks look for exams outside the semester dates, compulsory courses the booklet leaves out, courses with no class times, and lectures with no compre date. A compulsory course can be missing on purpose, so check the booklet first.',
          'Upstream changes (only shown when there is something new): timetable-change and seating posts from the LMS, new Bulletins, and new faculty on the BITS website. Timetable changes have a Review button; seating and new-faculty notices have an Apply button.',
          'Data freshness: when each dataset was last updated. A tick is this term, a clock last term, a red mark never. Tap a campus to update it.',
          'Manage data has four groups. Courses: Course Management, Courses Master, Prerequisites, Duplicate Courses. Degrees: Curriculum, Branch Groups, Minor Programmes. This term: Academic Calendar, Exam Seating, Professor Chambers. From students: Bug Tracker, Drive Submissions.',
          'Uploads: Timetable Upload, Exam Seating Upload and Professor Schedules. This semester: Semester Dates, Archive Timetables, and Student features, where you can pause features across Tabulr or for one campus. On a phone these start folded; tap one to open it.',
          'An amber number on the sidebar Admin item and on the Bug Tracker row counts bug reports waiting on an admin.',
        ],
        keywords: ['layout', 'overview', 'cards', 'sections', 'badge'],
      ),
    ],
  ),
  const GuideSection(
    title: 'The semester routine',
    anchor: 'admin-routine',
    icon: Icons.event_repeat_rounded,
    blurb: 'What to do, and when, so nothing goes stale.',
    topics: [
      GuideTopic(
        title: 'When a new timetable booklet comes out',
        anchor: 'admin-new-semester',
        icon: Icons.fiber_new_rounded,
        lead:
            "Booklets come out in July (odd semester) and December (even semester). Do these in order; Data freshness turns green as you go.",
        steps: [
          'Archive Timetables for the semester that just ended. This also moves the app to the new term.',
          'Timetable Upload for each campus, checking the pages Tabulr fills in from the PDF.',
          'Open Academic Calendar and check each campus: classes begin, last day of classes, holidays and exam weeks. Students\' calendars and the calendar export are built from it.',
          'Check Semester Dates match the new term.',
          'Professor schedules rebuild by themselves after the upload; for new faculty, upload a fresh roster under Professor Schedules.',
          'Approve any Drive Submissions; the weekly sync copies their files every Monday morning.',
        ],
        keywords: ['checklist', 'new term', 'rollover', 'july', 'december', 'booklet'],
      ),
      GuideTopic(
        title: 'During the semester',
        anchor: 'admin-during',
        icon: Icons.update_rounded,
        lead:
            "The Timetable Division posts 'Timetable changes' PDFs on the LMS front page. Tabulr checks every Monday and lists new ones under Upstream changes; press Check now on Data freshness when you know something was just posted.",
        steps: [
          "Press Review on the notice. Tabulr reads the PDF and lists every change against the live timetable: 'Ready' rows still match what the PDF calls existing and start ticked; 'Check' rows differ from it, so tick them only if the PDF is right anyway; 'Already in' rows need nothing. Press Apply.",
          "'Add by hand' rows are new courses with several sections sharing one hours line, which the PDF does not split; add those in Course Management.",
          "Students' saved timetables pick the change up on their next open, with a 'What changed' notice; live calendar links update at their next refresh; professor schedules rebuild by themselves.",
          'Mark the notice Done. Dismiss anything that needs no action.',
          'Seating posted on the LMS arrives under Upstream changes already read, with a one-line summary (courses, rooms, dates). Check it and press Apply; it replaces Hyderabad\'s seating.',
          'Clear the To do list every week or so.',
        ],
        keywords: ['timetable changes', 'lms', 'changes pdf', 'weekly'],
      ),
      GuideTopic(
        title: 'Once a year',
        anchor: 'admin-yearly',
        icon: Icons.menu_book_outlined,
        lead:
            "A new Bulletin appears under Upstream changes when it is published. It changes prerequisites, minors and first-year course groups.",
        steps: [
          'Prerequisites: re-run the bulletin extraction script (see the runbook), then review with Prerequisites.',
          'Minors: check each programme in Minor Programmes; use the Needs review filter.',
          'New batch: update Branch Groups and Curriculum for the incoming year.',
        ],
        keywords: ['bulletin', 'annual', 'prerequisites', 'minors', 'new batch'],
      ),
    ],
  ),
  const GuideSection(
    title: 'Courses and timetables',
    anchor: 'admin-courses',
    icon: Icons.menu_book_rounded,
    blurb: 'The catalogue, this semester\'s sections, and the uploads that fill them.',
    topics: [
      GuideTopic(
        title: 'Timetable Upload',
        anchor: 'admin-timetable-upload',
        icon: Icons.upload_file_rounded,
        lead:
            "Parses a campus's timetable booklet into this semester's courses, sections and exam dates, and optionally its academic calendar. It replaces that campus's timetable.",
        steps: [
          'Pick the PDF for each campus. Tabulr reads it and fills in the timetable pages, the calendar page and any extra headers to leave out. Check these, and change them if they look wrong.',
          'If the calendar page is filled in, the academic calendar is updated in the same upload. Clear it to leave the calendar alone.',
          'Check the exam year (the calendar year the exams fall in; it defaults correctly) and the semester.',
          'Read the preview. If it refuses because fewer than 80% of current courses remain, check the page range first; only tick "Upload anyway" if the booklet really is smaller.',
          "Saved student timetables are never lost: they keep their own copy of each section and are flagged if a section disappears.",
        ],
        keywords: ['booklet', 'pdf', 'parse', 'page range', 'exam year', 'upload'],
      ),
      GuideTopic(
        title: 'Course Management',
        anchor: 'admin-course-management',
        icon: Icons.menu_book_rounded,
        lead:
            "Edits this semester's courses on a campus: sections, instructors, rooms, timings and exam dates. LMS timetable changes are applied from Upstream changes; this is for anything that review leaves to you.",
        steps: [
          'Search the course, open it, and edit the section that changed.',
          'Saving updates students on their next open and rebuilds professor schedules.',
          'Only reaches courses running this semester; catalogue-only courses are in Courses Master.',
        ],
        keywords: ['section', 'room', 'instructor', 'timing', 'edit course', 'exam date'],
      ),
      GuideTopic(
        title: 'Courses Master',
        anchor: 'admin-courses-master',
        icon: Icons.inventory_2_outlined,
        lead:
            "The catalogue of every course that exists, offered this semester or not: code, title, units, credit hours. Titles everywhere in the app come from here.",
        steps: [
          'Use it to fix a wrong title or units, or add a course the catalogue is missing.',
          'Timetable uploads add new courses here automatically but never delete rows.',
        ],
        keywords: ['catalogue', 'catalog', 'title', 'units', 'credits'],
      ),
      GuideTopic(
        title: 'Duplicate Courses',
        anchor: 'admin-duplicates',
        icon: Icons.content_copy_rounded,
        lead:
            "Groups of course codes that are the same course under different numbers (cross-listings). Prerequisite checks, CGPA and Acad Drives treat a group as one course.",
        steps: [
          'Add a code to a group when a cross-listed twin is not being recognised.',
          'Save once at the end; leaving with unsaved changes asks first.',
        ],
        keywords: ['cross-listed', 'equivalent', 'same course', 'twin'],
      ),
      GuideTopic(
        title: 'Prerequisites',
        anchor: 'admin-prerequisites',
        icon: Icons.account_tree_rounded,
        lead:
            "Each course's prerequisites as groups: every group must be met, and any one course in a group meets it.",
        steps: [
          'Search a course to edit its groups; add a requirement for each separate condition.',
          'Bulk updates from the official list or the Bulletin are scripts; see the runbook.',
        ],
        keywords: ['prereq', 'pre-requisite', 'requirement', 'co-requisite'],
      ),
    ],
  ),
  const GuideSection(
    title: 'Degree data',
    anchor: 'admin-degree',
    icon: Icons.school_outlined,
    blurb: 'Branch curricula, first-year groups and minors.',
    topics: [
      GuideTopic(
        title: 'Curriculum',
        anchor: 'admin-course-guide',
        icon: Icons.auto_stories_rounded,
        lead:
            "Each branch's compulsory courses (CDCs) by semester, including choose-one CDC slots. Degree audit, auto-load CDCs and the course guide all read it.",
        steps: [
          'Pick a branch, then add or remove courses per semester; a choose-one slot lists its alternatives.',
          'Batches with their own curriculum: pick Joined … at the top. A semester follows the shared chart until you press Change for this batch.',
          'Dual-degree branches are made from an MSc and a BE branch.',
        ],
        keywords: ['cdc', 'curriculum', 'branch', 'compulsory', 'degree audit'],
      ),
      GuideTopic(
        title: 'Branch Groups',
        anchor: 'admin-branch-groups',
        icon: Icons.workspaces_rounded,
        lead:
            "First-year course packages. Every branch in a group takes the group's first-year CDCs; saving copies them to the member branches.",
        steps: [
          'Move a branch between groups, or edit a group\'s 1-1 and 1-2 courses.',
          'Update these when a new batch\'s first-year packages are announced.',
        ],
        keywords: ['first year', 'package', '1-1', '1-2', 'group'],
      ),
      GuideTopic(
        title: 'Minor Programmes',
        anchor: 'admin-minors',
        icon: Icons.workspace_premium_outlined,
        lead:
            "The published catalogue of minors: requirements and course groups. Some records were imported with their Core and Electives split wrong; they carry a Needs review flag.",
        steps: [
          'Use the Needs review filter as the queue; fix the groups, then clear the flag.',
          'Courses are added with the course picker, so codes and titles are never typed by hand.',
        ],
        keywords: ['minor', 'needs review', 'core', 'electives'],
      ),
    ],
  ),
  const GuideSection(
    title: 'Exams, professors and the calendar',
    anchor: 'admin-campus',
    icon: Icons.event_note_rounded,
    blurb: 'Seating, faculty, holidays and term dates.',
    topics: [
      GuideTopic(
        title: 'Exam Seating',
        anchor: 'admin-exam-seating',
        icon: Icons.event_seat_rounded,
        lead:
            "Rooms and ID ranges for each exam (Hyderabad). Students see their room in Exam Seating, and in their live calendar once they have saved their ID.",
        steps: [
          'Usually nothing to upload: seating posted on the LMS front page shows up under Upstream changes after the Monday check, or straight away with Check now, ready to Apply.',
          'For a PDF from anywhere else, upload it in the Exam Seating section.',
          'Fix or add a single course\'s rooms in the Exam Seating card.',
        ],
        keywords: ['seating', 'room', 'id range', 'midsem', 'compre'],
      ),
      GuideTopic(
        title: 'Professor Chambers and Schedules',
        anchor: 'admin-professors',
        icon: Icons.person_rounded,
        lead:
            "Faculty with their chamber, email and what they teach this semester. Schedules rebuild by themselves whenever the timetable changes. The faculty website publishes no chambers, so chambers come from admins and students.",
        steps: [
          'Professor Chambers: edit a chamber, email or phone. Students see it straight away.',
          'Chamber reports from students appear at the top of Professor Chambers; Accept writes the chamber, Reject discards it.',
          'New faculty: every Monday Tabulr compares the BITS faculty website with its list; new names appear under Upstream changes. Apply adds them (chambers and names already on file are kept).',
          'Professor Schedules: Rebuild by hand only if something looks off; it also takes a roster file made by functions-python/faculty.py.',
          'After a rebuild, check the names it says it matched only by spelling.',
        ],
        keywords: ['chamber', 'faculty', 'professor', 'roster', 'schedule', 'profs.json'],
      ),
      GuideTopic(
        title: 'Academic Calendar',
        anchor: 'admin-academic-calendar',
        icon: Icons.event_note_rounded,
        lead:
            "Each campus's holidays, deadlines and exam weeks, read from the booklet. It decides which days have class in the app's Calendar, the calendar export and live calendar links.",
        steps: [
          'Check every row after a timetable upload; the parser is good but not perfect.',
          "A day has no class if it is a holiday, marked (H), or covered by an entry that says classwork suspended, recess or vacation.",
          "Classes run from the 'Class work begins' row to the 'Last day of classes' row; keep those two labels intact.",
        ],
        keywords: ['holiday', 'calendar', 'deadline', 'classwork suspended', 'recess'],
      ),
      GuideTopic(
        title: 'Semester Dates',
        anchor: 'admin-semester-dates',
        icon: Icons.date_range_rounded,
        lead:
            "Start and end of the semester and of the mid-sem and end-sem exam windows. The Calendar shows exams in place of classes during the exam windows, and these dates are the fallback when a campus has no academic calendar.",
        steps: ['Update them each semester; they apply to everyone on their next open.'],
        keywords: ['semester start', 'semester end', 'midsem', 'endsem', 'dates'],
      ),
      GuideTopic(
        title: 'Archive Timetables',
        anchor: 'admin-archive',
        icon: Icons.archive_outlined,
        lead:
            "Moves every student's timetables from a finished semester into their archive and advances the app to the next term.",
        steps: [
          'Enter the academic year (YYYY-YYYY) and semester that just ended, then Archive All Users.',
          'Do this before uploading the new booklet.',
        ],
        keywords: ['archive', 'term', 'rollover', 'end of semester'],
      ),
    ],
  ),
  const GuideSection(
    title: 'Community and feedback',
    anchor: 'admin-community',
    icon: Icons.groups_outlined,
    blurb: 'What students send in, and the switches that protect them.',
    topics: [
      GuideTopic(
        title: 'Drive Submissions',
        anchor: 'admin-drive-submissions',
        icon: Icons.add_link_rounded,
        lead:
            "Google Drive links students submit from Acad Drives. Approving one adds it to the drive sync, which runs every Monday morning; its files appear after that.",
        steps: [
          'Open the link and check it is academic material and publicly viewable.',
          'Approve and give the drive a short name; students see that name. A name already in use is refused.',
          "If the student picked a course, every file in the drive is filed under it.",
        ],
        keywords: ['acad drives', 'drive link', 'submission', 'approve'],
      ),
      GuideTopic(
        title: 'Bug Tracker',
        anchor: 'admin-bug-tracker',
        icon: Icons.bug_report_rounded,
        lead:
            "Every bug report, newest first. 'Needs a look' lists those nobody has picked up and those where the reporter replied last.",
        steps: [
          'Set a status as you work: Pending, In Review, Dev In Progress, Fixed.',
          'Reply in the thread; the reporter sees it in Report a problem.',
          'Hide reports that need no action (duplicates, spam). They move to the Hidden tab and stop counting; the reporter still sees theirs.',
        ],
        keywords: ['bug', 'report', 'feedback', 'hidden', 'needs a look'],
      ),
      GuideTopic(
        title: 'Live Calendar Links',
        anchor: 'admin-calendar-links',
        icon: Icons.event_repeat_rounded,
        lead:
            "Students can subscribe to their timetable from Google, Apple or Outlook Calendar. This switch turns every link off at once.",
        steps: [
          'Turned off, every link serves an empty calendar, which clears the events from subscribers\' calendars, and the app hides the option.',
          'Turning it back on restores everyone; nobody needs to resubscribe.',
          'Changes reach calendars at their next refresh, which can take from minutes to a day.',
        ],
        keywords: ['webcal', 'ics', 'subscribe', 'calendar link', 'kill switch'],
      ),
      GuideTopic(
        title: 'Registration mode and Connect to ERP',
        anchor: 'admin-registration',
        icon: Icons.fact_check_outlined,
        lead:
            'Under Student features, choose what students see across campuses. Admins can always test both features on supported devices.',
        steps: [
          'Registration mode starts on. Turn it off to hide the checklist and stop student ERP checks. Saved marks and backups stay intact.',
          'Connect to ERP starts off. Enable it to offer the desktop browser reader inside Registration. Students still sign in and enroll in ERP.',
          'If you hide Registration, the ERP setting is remembered for when you bring Registration back.',
        ],
        keywords: ['erp', 'registration', 'reader', 'checklist', 'switch'],
      ),
      GuideTopic(
        title: 'Sharing, files and submissions',
        anchor: 'admin-sharing-files',
        icon: Icons.folder_zip_outlined,
        lead: 'Under Student features, these settings apply across campuses. Most pauses leave admin accounts available for testing.',
        steps: [
          'New shares and updates pauses publishing timetables and busy hours. Hosted link access also suspends existing links for everyone, including admins. Owners can still revoke them. Imported copies and plans embedded in a URL remain usable.',
          'Bulk ZIP downloads pauses folders and exam packs. File delivery also stops individual files, content search and assistant access for everyone, including admins. Allow about a minute for the servers to catch up.',
          'Drive submissions and Chamber corrections pause new suggestions independently. File reports, problem reports and review queues stay available.',
        ],
        keywords: ['links', 'sharing', 'files', 'zip', 'drives', 'submissions'],
      ),
      GuideTopic(
        title: 'Campus settings',
        anchor: 'admin-campus-switches',
        icon: Icons.school_outlined,
        lead: 'Choose the campus in Student features. This choice only affects the three switches below it.',
        steps: [
          'Exam seating hides the current room list and keeps exam dates visible. Verify any replacement in the admin account before restoring it.',
          'Course Updates participation pauses posting, voting and verification for accounts at the chosen campus. Reading, flagging and deleting your own post still work.',
          'Degree Audit hides progress and projections for the campus. Records and manual plans stay available.',
        ],
        keywords: ['campus', 'exam seating', 'degree audit', 'updates', 'reactions'],
      ),
      GuideTopic(
        title: 'Connect AI',
        anchor: 'admin-ai-access',
        icon: Icons.smart_toy_outlined,
        lead:
            "Students can connect Claude, ChatGPT or another assistant to Tabulr with Connect AI on the My timetables page. This switch turns that off for students at once.",
        steps: [
          'Turned off, assistants are refused within about a minute, and the app hides the button the next time it opens.',
          'Admin accounts (anyone in admin_emails) keep working, with any Google account.',
          'Turning it back on restores everyone; nobody needs to reconnect.',
          'To see what is left today, connect an assistant with an admin account and ask "how much usage is left?". It lists AI requests, new connections and Acad Drives for everyone.',
          'Use it if AI traffic eats into the 100,000 daily Cloudflare requests it shares with Acad Drives and the CGPA calculator.',
        ],
        keywords: ['mcp', 'claude', 'chatgpt', 'ai', 'kill switch', 'cloudflare'],
      ),
    ],
  ),
  const GuideSection(
    title: 'Outside the app',
    anchor: 'admin-outside',
    icon: Icons.terminal_rounded,
    blurb: 'Jobs that need the repository or the Firebase console.',
    topics: [
      GuideTopic(
        title: 'Scripts and the runbook',
        anchor: 'admin-scripts',
        icon: Icons.terminal_rounded,
        lead:
            "Most checks run on their own: the LMS and the faculty website weekly (Check now runs the LMS check on demand), the Acad Drives sync weekly (GitHub Actions). What is left in the repository is yearly: Bulletin prerequisites and ERP exports. docs/RUNBOOK.md has the commands, credentials and deploy steps.",
        steps: [
          'Every script is a dry run unless you add --apply (or --commit). Read the whole dry run first.',
          'Maintenance mode (taking the app offline for students) is the maintenance field on reference/app_config in the Firebase console.',
          'Handing over: add the next admins to admin_emails and give them Firebase and GitHub access; the runbook lists everything else.',
        ],
        keywords: ['script', 'runbook', 'deploy', 'maintenance', 'handover', 'firebase console'],
      ),
    ],
  ),
];

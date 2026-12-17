import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/auth_screen.dart';
import 'package:timetable_maker/screens/cg_booster_screen.dart';
import 'package:timetable_maker/screens/cgpa_trajectory_screen.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/screens/exam_seating_screen.dart';
import 'package:timetable_maker/screens/faq_screen.dart';
import 'package:timetable_maker/screens/grade_planner_screen.dart';
import 'package:timetable_maker/screens/guide_screen.dart';
import 'package:timetable_maker/screens/maintenance_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/exam_seating_service.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_navigation_scope.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/layout_audit.dart';
import '../helpers/test_data.dart';

void main() {
  late Directory cacheTempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheTempDir = await Directory.systemTemp.createTemp('screen_matrix');
    PathProviderPlatform.instance = FakePathProvider(cacheTempDir.path);
  });

  tearDownAll(() async {
    if (cacheTempDir.existsSync()) {
      await cacheTempDir.delete(recursive: true);
    }
  });

  tearDown(() {
    CourseCatalogScreen.poolsForTest = null;
    CourseCatalogScreen.historyForTest = null;
    CourseCatalogScreen.recordForTest = null;
    CourseAnnouncementsScreen.timetablesForTest = null;
    CourseAnnouncementsScreen.announcementsStreamForTest = null;
    CourseAnnouncementsScreen.reputationStreamForTest = null;
    CourseAnnouncementsScreen.authorTiersForTest = null;
    CourseAnnouncementsScreen.authorUidForTest = null;
    CoursesMasterService().clear();
  });

  CGPAData sampleCgpaData() => CGPAData(
    semesters: {
      '1-1': SemesterData(
        semesterName: '1-1',
        courses: [
          CourseEntry(
            courseCode: 'CS F111',
            courseTitle: 'Computer Programming',
            credits: 4,
            courseType: CourseType.normal,
            grade: 'B',
          ),
          CourseEntry(
            courseCode: 'MATH F111',
            courseTitle: 'Mathematics I',
            credits: 3,
            courseType: CourseType.normal,
            grade: 'C',
          ),
        ],
      ),
      '1-2': SemesterData(
        semesterName: '1-2',
        courses: [
          CourseEntry(
            courseCode: 'CS F211',
            courseTitle: 'Data Structures & Algorithms',
            credits: 4,
            courseType: CourseType.normal,
          ),
        ],
      ),
    },
  );

  void seedCatalogAndAnnouncements() {
    CoursesMasterService().seedForTest([
      CourseMasterEntry(
        courseCode: 'CS F320',
        title: 'Foundations of Data Science',
        credits: 3,
        type: 'Normal',
      ),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.fromBundle([
      {
        'term': '2025-26-2',
        'courses': {
          'CS F320': {
            'ic': ['ALICE'],
            'instructors': ['ALICE'],
            'sections': 1,
          },
        },
      },
    ]);
    CourseCatalogScreen.poolsForTest =
        (_) async => const ElectivePools(cdcs: {}, dels: {'CS F320'}, huels: {});
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;

    CourseAnnouncementsScreen.timetablesForTest =
        () async => [
          Timetable(
            id: 'tt-matrix',
            name: 'Autumn 2026',
            createdAt: DateTime(2026, 8, 1),
            updatedAt: DateTime(2026, 8, 2),
            campus: Campus.hyderabad,
            availableCourses: const [],
            selectedSections: [
              SelectedSection(
                courseCode: 'CS F211',
                sectionId: 'L1',
                section: makeSection(
                  sectionId: 'L1',
                  days: [DayOfWeek.M],
                  hours: [2],
                  instructor: 'A SHARMA',
                ),
              ),
            ],
            clashWarnings: const [],
          ),
        ];
    CourseAnnouncementsScreen.reputationStreamForTest =
        () => Stream.value(UserReputation.empty('me'));
    CourseAnnouncementsScreen.announcementsStreamForTest =
        (_, __) => Stream.value([
          CourseAnnouncement(
            id: 'ann-matrix',
            courseCode: 'CS F211',
            sectionId: 'L1',
            campus: 'hyderabad',
            title: 'Quiz 1 moved to Lecture Hall F101',
            eventDate: DateTime.now().add(const Duration(days: 2)),
            authorUid: 'author-1',
            authorName: 'Student Author',
            createdAt: DateTime.now(),
          ),
        ]);
    CourseAnnouncementsScreen.authorTiersForTest = {
      'author-1': TrustTier.newUser,
    };
    CourseAnnouncementsScreen.authorUidForTest = 'viewer';
  }

  final cgpa = sampleCgpaData();
  final exam = ExamSeating(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures & Algorithms',
    examDate: '09 March 27 - 09:30 AM to 11:00 AM',
    rooms: [
      ExamRoom(roomNo: 'F101', idFrom: '2023A7PS0001H', idTo: '2023A7PS0500H'),
    ],
  );

  final screenCases = <(String, Widget Function())>[
    ('FaqScreen', () => const FaqScreen()),
    (
      'MaintenanceScreen',
      () => MaintenanceScreen(
        message: 'Database maintenance is in progress.',
        onRetry: () async => true,
      ),
    ),
    (
      'AuthScreen',
      () => AuthScreen(
        signInWithGoogle: () async => AuthSignInResult.cancelled,
        continueAsGuest: () async {},
      ),
    ),
    (
      'ExamSeatingScreen',
      () => ExamSeatingScreen(
        initialExams: [exam],
        initialSelectedCourses: [exam],
        initialStudentId: '2023A7PS0100H',
      ),
    ),
    ('CGBoosterScreen', () => CGBoosterScreen(cgpaData: cgpa)),
    ('GradePlannerScreen', () => GradePlannerScreen(cgpaData: cgpa)),
    ('CgpaTrajectoryScreen', () => CgpaTrajectoryScreen(cgpaData: cgpa)),
    ('GuideScreen', () => const GuideScreen()),
    ('CourseCatalogScreen', () => const CourseCatalogScreen(initialBranch: 'A7')),
    ('CourseAnnouncementsScreen', () => const CourseAnnouncementsScreen()),
  ];

  final viewSpecs = [
    (label: 'desktop light', size: const Size(1280, 800), mobile: false, scale: 1.0, dark: false),
    (label: 'narrow mobile scaled dark', size: const Size(360, 780), mobile: true, scale: 1.2, dark: true),
  ];

  for (final (name, builder) in screenCases) {
    for (final spec in viewSpecs) {
      testWidgets('$name renders cleanly on ${spec.label}', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = spec.size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        seedCatalogAndAnnouncements();
        final calendar = AppWorkspaces.of(AppWorkspace.calendar);

        await tester.pumpWidget(
          MaterialApp(
            theme: spec.dark ? ThemeData.dark() : ThemeData.light(),
            builder:
                (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: TextScaler.linear(spec.scale)),
                  child: child!,
                ),
            home: WorkspaceNavigationScope(
              mobile: spec.mobile,
              label: calendar.label,
              entries: calendar.entries,
              selectedId: calendar.entries.last.id,
              onEntrySelected: (_) {},
              onSearch: () {},
              tabVisibility: 1,
              child: builder(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expectNoUnexpectedClipping(tester);
        final semantics = tester.ensureSemantics();
        try {
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          semantics.dispose();
        }
      });
    }
  }
}

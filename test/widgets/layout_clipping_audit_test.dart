import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/announcement_source.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';
import 'package:timetable_maker/widgets/workspace_navigation_scope.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/layout_audit.dart';
import '../helpers/test_data.dart';

void main() {
  late Directory cacheTempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheTempDir = await Directory.systemTemp.createTemp('layout_audit');
    PathProviderPlatform.instance = FakePathProvider(cacheTempDir.path);
  });

  tearDownAll(() async {
    if (cacheTempDir.existsSync()) {
      await cacheTempDir.delete(recursive: true);
    }
  });

  tearDown(() {
    CourseAnnouncementsScreen.timetablesForTest = null;
    CourseAnnouncementsScreen.announcementsStreamForTest = null;
    CourseAnnouncementsScreen.reputationStreamForTest = null;
    CourseAnnouncementsScreen.authorTiersForTest = null;
    CourseAnnouncementsScreen.authorUidForTest = null;

    CourseCatalogScreen.poolsForTest = null;
    CourseCatalogScreen.historyForTest = null;
    CourseCatalogScreen.recordForTest = null;
    CoursesMasterService().clear();
  });

  Timetable sampleTimetable() => Timetable(
    id: 'tt-updates',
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
  );

  CourseAnnouncement sampleAnnouncement() => CourseAnnouncement(
    id: 'ann-1',
    courseCode: 'CS F211',
    sectionId: 'L1',
    campus: 'hyderabad',
    title: 'Quiz 1 moved to Lecture Hall F101',
    description: 'Carry your ID card and arrive 10 minutes early.',
    eventDate: DateTime.now().add(const Duration(days: 2)),
    startTime: const TimeOfDay(hour: 9, minute: 0),
    endTime: const TimeOfDay(hour: 9, minute: 50),
    authorUid: 'user-author',
    authorName: 'Aarav Sharma With A Reasonably Long Name',
    createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    source: const AnnouncementSource(
      type: SourceType.lmsLink,
      url: 'https://nalanda.bits-hyderabad.ac.in',
    ),
  );

  Future<void> pumpUpdatesPage(
    WidgetTester tester, {
    required Size size,
    required bool mobile,
    double textScale = 1.0,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    CourseAnnouncementsScreen.timetablesForTest =
        () async => [sampleTimetable()];
    CourseAnnouncementsScreen.reputationStreamForTest =
        () => Stream.value(UserReputation.empty('me'));
    CourseAnnouncementsScreen.announcementsStreamForTest =
        (_, __) => Stream.value([sampleAnnouncement()]);
    CourseAnnouncementsScreen.authorTiersForTest = {
      'user-author': TrustTier.newUser,
    };
    CourseAnnouncementsScreen.authorUidForTest = 'someone-else';

    final calendar = AppWorkspaces.of(AppWorkspace.calendar);
    await tester.pumpWidget(
      MaterialApp(
        builder:
            (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: child!,
            ),
        home: WorkspaceNavigationScope(
          mobile: mobile,
          label: calendar.label,
          entries: calendar.entries,
          selectedId: calendar.entries.last.id,
          onEntrySelected: (_) {},
          onSearch: () {},
          tabVisibility: 1,
          child: const CourseAnnouncementsScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
    'Updates page renders New reputation badge and card badges without clipping on desktop',
    (tester) async {
      await pumpUpdatesPage(
        tester,
        size: const Size(1280, 800),
        mobile: false,
      );
      expect(find.text('0 · New'), findsOneWidget);
      expectNoUnexpectedClipping(tester);
    },
  );

  testWidgets(
    'Updates page renders New reputation badge and card badges without clipping on narrow mobile and scaled text',
    (tester) async {
      await pumpUpdatesPage(
        tester,
        size: const Size(360, 780),
        mobile: true,
        textScale: 1.2,
      );
      expect(find.text('0 · New'), findsOneWidget);
      expect(find.text('Right'), findsOneWidget);
      expect(find.text('Wrong'), findsOneWidget);
      expectNoUnexpectedClipping(tester);
    },
  );

  testWidgets('CourseCatalogScreen satisfies layout clipping audit', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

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

    await tester.pumpWidget(
      const MaterialApp(home: CourseCatalogScreen(initialBranch: 'A7')),
    );
    await tester.pumpAndSettle();

    expectNoUnexpectedClipping(tester);
  });

  testWidgets('WorkspaceFrame satisfies layout clipping audit on desktop and mobile', (
    tester,
  ) async {
    final degree = AppWorkspaces.of(AppWorkspace.degree);
    for (final size in [const Size(1280, 800), const Size(390, 844)]) {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: WorkspaceFrame(
            workspace: degree,
            workspaces: AppWorkspaces.all,
            entries: degree.entries,
            selectedId: degree.entries.first.id,
            onWorkspaceSelected: (_) {},
            onEntrySelected: (_) {},
            onSearch: () {},
            onTheme: () {},
            collapsed: false,
            onToggleCollapse: () {},
            child: const SizedBox(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expectNoUnexpectedClipping(tester);
    }
  });
}

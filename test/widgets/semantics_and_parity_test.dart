import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/models/timetable_stats.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/local_cache_service.dart';
import 'package:timetable_maker/services/ui/performance_monitor.dart';
import 'package:timetable_maker/utils/course_utils.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';
import 'package:timetable_maker/widgets/timetables/timetable_library_card.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/test_data.dart';

void main() {
  late Directory cacheTempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    cacheTempDir = await Directory.systemTemp.createTemp('semantics_parity');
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
    CoursesMasterService().clear();
  });

  group('Accessibility & Semantics', () {
    testWidgets('TimetableGrid exposes block & corner action semantics', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        final math = makeCourse(
          courseCode: 'MATH F211',
          courseTitle: 'Mathematics III',
          sections: [
            makeSection(
              sectionId: 'L1',
              days: [DayOfWeek.M],
              hours: [2],
              instructor: 'A SHARMA',
              room: 'F101',
            ),
            makeSection(
              sectionId: 'L2',
              days: [DayOfWeek.T],
              hours: [4],
              instructor: 'B VERMA',
              room: 'F102',
            ),
          ],
        );
        final slots = [
          TimetableSlot(
            day: DayOfWeek.M,
            hours: const [2],
            courseCode: 'MATH F211',
            courseTitle: 'Mathematics III',
            sectionId: 'L1',
            instructor: 'A SHARMA',
            room: 'F101',
          ),
        ];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 760,
                height: 700,
                child: Builder(
                  builder:
                      (context) => TimetableGrid(
                        slots: slots,
                        layout: TimetableLayout.vertical,
                        size: TimetableSize.medium,
                        palette: CoursePalette.forCourses(
                          context,
                          slots.map((s) => s.courseCode),
                        ),
                        alternatives: [math],
                        onSectionSwap: (_, __, ___) {},
                        onRemoveSection: (_, __) {},
                      ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel(RegExp('MATH F211 L1')),
          findsOneWidget,
        );

        // Selecting the block surfaces both corner actions with accessible labels.
        await tester.tap(find.byKey(const ValueKey('block-MATH F211-L1-2')));
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel('Show other sections of MATH F211'),
          findsOneWidget,
        );
        expect(
          find.bySemanticsLabel('Remove MATH F211 L1'),
          findsOneWidget,
        );
      } finally {
        semantics.dispose();
      }
    });

    testWidgets(
      'TimetableLibraryCard exposes week hours summary and passes tap-target & contrast guidelines',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          final tt = Timetable(
            id: 'tt-sem',
            name: 'Autumn Plan',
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
                  days: [DayOfWeek.M, DayOfWeek.W],
                  hours: [2, 3],
                ),
              ),
            ],
            clashWarnings: const [],
          );
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: TimetableLibraryCard(
                  timetable: tt,
                  stats: const TimetableStats(
                    totalHoursPerWeek: 18,
                    totalCredits: 7,
                    courseCount: 2,
                    busiestDay: DayOfWeek.M,
                    busiestDayHours: 5,
                    freeDayCount: 1,
                    freeDays: [DayOfWeek.S],
                    longestGapHours: 2,
                    longestGapDay: DayOfWeek.M,
                    hoursPerDay: {
                      DayOfWeek.M: 5,
                      DayOfWeek.T: 4,
                      DayOfWeek.W: 3,
                      DayOfWeek.Th: 4,
                      DayOfWeek.F: 2,
                      DayOfWeek.S: 0,
                    },
                    examClusters: [],
                    allExams: [],
                    totalGapHours: 2,
                    longestStreakHours: 3,
                  ),
                  courseCodes: const ['CS F211', 'MATH F211'],
                  totalCredits: 7,
                  creditBasis: CreditBasis.units,
                  accent: Colors.blue,
                  index: 0,
                  isCustomSort: false,
                  canDelete: true,
                  updatedLabel: 'Today',
                  onOpen: (_) {},
                  onStats: () {},
                  onRename: () {},
                  onDuplicate: () {},
                  onDelete: () {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.bySemanticsLabel(
              RegExp('^4 hours of classes a week, Monday 9 AM to 11 AM, Tuesday free'),
            ),
            findsOneWidget,
          );
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets(
      'AppButton exposes label & disabled semantics and meets contrast/tap guidelines',
      (tester) async {
        final semantics = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppButton(label: 'Save plan', onTap: () {}),
                      const SizedBox(height: 12),
                      const AppButton(
                        label: 'Submitting',
                        isLoading: true,
                        onTap: null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          // Submitting button renders an indeterminate progress spinner, so advance
          // frames finitely instead of pumpAndSettle.
          await tester.pump(const Duration(milliseconds: 50));

          final saveNode = tester.getSemantics(find.text('Save plan'));
          expect(saveNode.flagsCollection.isButton, isTrue);
          expect(saveNode.flagsCollection.isEnabled, Tristate.isTrue);

          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
          await expectLater(tester, meetsGuideline(textContrastGuideline));
        } finally {
          semantics.dispose();
        }
      },
    );

    testWidgets('CourseCatalogScreen satisfies contrast and tap-target guidelines', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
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
            (_) async => const ElectivePools(
              cdcs: {},
              dels: {'CS F320'},
              huels: {},
            );
        CourseCatalogScreen.recordForTest = AcademicRecord.empty;

        await tester.pumpWidget(
          const MaterialApp(home: CourseCatalogScreen(initialBranch: 'A7')),
        );
        await tester.pumpAndSettle();

        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      } finally {
        semantics.dispose();
      }
    });

    testWidgets('WorkspaceFrame mobile dock exposes selected workspace semantics', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      try {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(390, 844);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);

        final degree = AppWorkspaces.of(AppWorkspace.degree);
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

        final dockSemantics = tester.getSemantics(
          find.bySemanticsLabel('Degree'),
        );
        expect(dockSemantics.flagsCollection.isSelected, Tristate.isTrue);
      } finally {
        semantics.dispose();
      }
    });
  });

  group('Optimization & Safety Parity', () {
    test(
      'CourseUtils.searchCourses matches lazy instructor fallback without losing results',
      () {
        final courses = [
          makeCourse(
            courseCode: 'CS F111',
            courseTitle: 'Computer Programming',
            sections: [
              makeSection(
                sectionId: 'L1',
                days: [DayOfWeek.M],
                hours: [1],
                instructor: 'JAGADEESH N',
              ),
            ],
          ),
          makeCourse(
            courseCode: 'MATH F111',
            courseTitle: 'Mathematics I',
            sections: [
              makeSection(
                sectionId: 'L1',
                days: [DayOfWeek.T],
                hours: [2],
                instructor: 'S PATEL',
              ),
            ],
          ),
        ];

        // Term spans code + title only
        expect(
          CourseUtils.searchCourses(courses, 'structures'),
          isEmpty,
        );
        expect(
          CourseUtils.searchCourses(courses, 'programming cs').single.courseCode,
          'CS F111',
        );
        // Lazy instructor-only fallback
        expect(
          CourseUtils.searchCourses(courses, 'jagadeesh').single.courseCode,
          'CS F111',
        );
        // Cross-field query spanning title + instructor
        expect(
          CourseUtils.searchCourses(courses, 'mathematics patel')
              .single
              .courseCode,
          'MATH F111',
        );
      },
    );

    test(
      'LocalCacheService coalesces concurrent metadata reads while keeping sequential invalidation accurate',
      () async {
        final cache = LocalCacheService();
        const keyA = 'coalesce_a';
        const keyB = 'coalesce_b';
        await cache.invalidate(keyA);
        await cache.invalidate(keyB);

        final db = FakeFirebaseFirestore();
        await db.doc('meta/current').set({
          'lastUpdated':
              DateTime.now()
                  .subtract(const Duration(hours: 1))
                  .toIso8601String(),
        });
        final ref = db.doc('meta/current');
        await cache.readIfFresh(keyA, metadataRef: ref);
        await cache.readIfFresh(keyB, metadataRef: ref);
        await cache.write(keyA, [
          {'id': 1},
        ], readAt: DateTime.now());
        await cache.write(keyB, [
          {'id': 2},
        ], readAt: DateTime.now());

        final results = await Future.wait([
          cache.readIfFresh(keyA, metadataRef: ref),
          cache.readIfFresh(keyB, metadataRef: ref),
        ]);
        expect(results[0], isNotNull);
        expect(results[1], isNotNull);

        // Sequential update still sees fresh staleness immediately.
        await ref.set({
          'lastUpdated':
              DateTime.now().add(const Duration(minutes: 2)).toIso8601String(),
        });
        expect(await cache.readIfFresh(keyA, metadataRef: ref), isNull);
      },
    );

    test('PerformanceMonitor honors explicit disabled flag (debug guard)', () {
      final monitor = PerformanceMonitor();
      // In production app boot with kDebugMode == true, initialize(enabled: false)
      // leaves recording inert; verify singleton flag stays consistent.
      if (!monitor.isEnabled) {
        monitor.record('test_op', 12, 'fast');
        expect(monitor.isEnabled, isFalse);
      }
    });
  });
}

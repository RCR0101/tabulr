// Standalone Flutter test under tool/ so layout diagnostics are kept apart
// from the regression suite. Inspect OVERFLOW and CLIPS in the expanded log.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/screens/timetable_editor_screen.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/widgets/course_filters_panel.dart';
import 'package:timetable_maker/widgets/timetable/editor_exports.dart';
import 'package:timetable_maker/widgets/timetable/week_tools.dart';
import 'package:timetable_maker/widgets/timetables/library_menus.dart';
import 'package:timetable_maker/models/timetable_reconciliation.dart';
import 'package:timetable_maker/widgets/timetable_changes_dialog.dart';
import 'package:timetable_maker/widgets/timetable_stats_panel.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_selection_link.dart';
import 'package:timetable_maker/screens/add_swap_screen.dart';
import 'package:timetable_maker/screens/archived_timetables_screen.dart';
import 'package:timetable_maker/screens/free_slot_finder_screen.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/screens/plan_history_screen.dart';
import 'package:timetable_maker/screens/sample_timetables_screen.dart';
import 'package:timetable_maker/screens/timetable_comparison_screen.dart';
import 'package:timetable_maker/screens/timetables_screen.dart';
import 'package:timetable_maker/screens/trim_timetable_screen.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/sample_timetable_service.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/core/undo_redo_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/timetable_sharing_service.dart';
import 'package:timetable_maker/services/data/timetable_storage_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/auto_load_cdc_dialog.dart';
import 'package:timetable_maker/widgets/availability_dialog.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import 'package:timetable_maker/widgets/timetable/schedule_rows.dart';
import 'package:timetable_maker/widgets/export_options_dialog.dart';
import 'package:timetable_maker/widgets/read_week_dialog.dart';
import 'package:timetable_maker/widgets/share_timetable_dialog.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';
import '../../test/helpers/fake_path_provider.dart';
import '../../test/helpers/preview_harness.dart';
import '../../test/helpers/test_data.dart';

class _Core extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    apps.single.options.storageBucket = 'demo-test.appspot.com';
    return apps;
  }
}

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

class _Service extends Mock implements TimetableService {}

final codes = [
  'BIOT F422',
  'MATH F211',
  'CHEM F331',
  'ECE F341',
  'CS F303',
  'CS F363',
  'CS F364',
  'AN F312',
  'BITS F311',
  'PHY F221',
];
Timetable week({
  String id = 'w',
  String name = 'Registration preference with no morning classes',
  int offset = 0,
}) => makeTimetable(
  id: id,
  name: name,
  courses: [
    for (final (i, code) in codes.indexed)
      makeCourse(
        courseCode: code,
        courseTitle: 'Advanced Topics in Computer Science and Engineering',
        sections: [
          for (final k in [1, 2])
            makeSection(
              sectionId: 'L$k',
              days: [DayOfWeek.values[i % 5]],
              hours: [1 + i ~/ 5 + 2 * k],
              instructor: 'Prof. Sudarshan Subramanian',
            ),
        ],
        lectureCredits: 2,
        practicalCredits: 0,
      ),
  ],
)..selectedSections.removeRange(offset == 0 ? 5 : 0, offset == 0 ? 10 : 5);
final profile = {
  'small': (320.0, 640.0, 1.35),
  'phone': (360.0, 740.0, 1.0),
  'desktop': (1280.0, 820.0, 1.0),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Directory(
    'build/interaction-audit/timetables-after',
  ).createSync(recursive: true);
  setUpAll(() async {
    final dir = installFakePathProvider('interaction-timetable');
    addTearDown(() => Directory(dir).deleteSync(recursive: true));
    TestFirebaseCoreHostApi.setUp(_Core());
    await Firebase.initializeApp();
    await loadPreviewFont();
  });
  late FakeFirebaseFirestore db;
  late _Auth auth;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    AuthService().authForTest = auth = _Auth();
    when(() => auth.authStateChanges()).thenAnswer((_) => const Stream.empty());
    TimetableStorageService().firestoreForTest = db;
    CourseDataService().firestoreForTest = db;
    BranchStructureService().firestoreForTest = db;
    CoursesMasterService().seedForTest([]);
    CourseDataService().isAdminForTest = false;
    for (final c in week().availableCourses) {
      await CampusService.timetableRef(
        db,
      ).doc(c.courseCode.replaceAll(' ', '_')).set({
        'course_title': c.courseTitle,
        'sections': [for (final slot in c.sections) slot.toJson()],
      });
    }
    TimetableSharingService().firestoreForTest = db;
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  });
  tearDown(() {
    AuthService().authForTest = null;
    TimetableStorageService().firestoreForTest = null;
    TimetableSharingService().firestoreForTest = null;
  });
  for (final entry in profile.entries) {
    final device = entry.key;
    final (w, h, scale) = entry.value;
    late WidgetTester t;
    Future<void> settle() async {
      await t.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 4),
      );
    }

    Future<void> open(Widget page, {bool loading = false}) async {
      usePreviewSurface(t, Size(w * 2, h * 2));
      final theme = ThemeService();
      await t.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme:
                device == 'phone'
                    ? theme.getLightThemeData(AppTheme.tabulr)
                    : theme.getDarkThemeData(AppTheme.tabulr),
            builder:
                (ctx, child) => MediaQuery(
                  data: MediaQuery.of(
                    ctx,
                  ).copyWith(textScaler: TextScaler.linear(scale)),
                  child: child!,
                ),
            home: page,
          ),
        ),
      );
      if (!loading) await settle();
    }

    Future<void> dialog(void Function(BuildContext) show) async {
      await open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => Center(
                  child: TextButton(
                    onPressed: () => show(ctx),
                    child: const Text('Launch'),
                  ),
                ),
          ),
        ),
      );
      await t.tap(find.text('Launch'));
      await settle();
    }

    Future<void> hit(dynamic label) async {
      final Finder f = (label is String ? find.text(label) : label);
      if (f.evaluate().isEmpty) {
        throw StateError(
          'MISSING $label. Visible: ${t.widgetList<Text>(find.byType(Text)).map((e) => e.data).take(40).join("|")}',
        );
      }
      await t.ensureVisible(f.first);
      await settle();
      await t.tap(f.first);
      await settle();
    }

    Future<void> shot(String name) async {
      final key = 'tt_${device}_$name';
      final cuts = t
          .renderObjectList<RenderParagraph>(find.byType(RichText))
          .where((e) => e.hasSize && e.didExceedMaxLines)
          .map((e) => e.text.toPlainText())
          .take(10);
      debugPrint('FRAME $key  CLIPS ${cuts.join("|")}');
      await capturePreview(t, key);
      File(
        'test/goldens/$key.png',
      ).renameSync('build/interaction-audit/timetables-after/$key.png');
    }

    void test(String action, Future<void> Function() work) {
      testWidgets('$device $action', (tester) async {
        t = tester;
        final overflows = <String>[];
        final old = FlutterError.onError;
        final platform = debugDefaultTargetPlatformOverride;
        FlutterError.onError = (details) {
          if (details.exceptionAsString().contains('overflowed')) {
            overflows.add(details.exceptionAsString());
            debugPrint(
              'OVERFLOW $device $action ${details.exceptionAsString()} ${details.toString().split("\n").take(8).join(" ")}',
            );
          } else {
            old!(details);
          }
        };
        try {
          if (action == 'more_calendar' && device == 'desktop') {
            debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
          }
          await work();
        } finally {
          debugDefaultTargetPlatformOverride = platform;
          FlutterError.onError = old;
        }
        expect(overflows, isEmpty);
      });
    }

    void signed() {
      final user = _User();
      when(() => user.uid).thenReturn('fixture');
      when(() => user.email).thenReturn('abc@pilani.bits-pilani.ac.in');
      when(() => auth.currentUser).thenReturn(user);
    }

    Future<void> local() async {
      await t.runAsync(() async {
        await BranchStructureService().getAvailableBranches();
        await CourseDataService().fetchCourses();
      });

      final prefs = await SharedPreferences.getInstance();
      final list = [
        week(),
        week(id: 'y', offset: 1, name: 'Backup for late registration'),
        week(id: 'z', name: 'Second alternative'),
      ];
      await prefs.setStringList('user_timetables_list', [
        for (final tt in list) tt.id,
      ]);
      for (final tt in list) {
        await prefs.setString('timetable_${tt.id}', jsonEncode(tt.toJson()));
      }
    }

    Future<void> editorPage() => open(
      HomeScreen(
        timetable: week(),
        timetableService: TimetableService(),
        onUnsavedChangesChanged: (_) {},
      ),
    );
    Future<void> generatorPage(List<Course> courses) async {
      await open(
        Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: courses,
            currentCourses: courses.take(4).map((c) => c.courseCode).toSet(),
            onTimetableSelected: (_) {},
          ),
        ),
      );
      await hit(find.textContaining('Use my timetable'));
    }

    if (device != 'desktop') {
      test('more_grid', () async {
        await editorPage();
        await hit(find.bySemanticsLabel(RegExp(r'Monday|Mon')).first);
        await hit(find.byType(ScheduleRow).hitTestable().first);
        await shot('block_detail');
      });
    }
    test('more_omissions', () async {
      await dialog(
        (ctx) => showImportOmissions(
          ctx,
          name: week().name,
          gone: [for (final c in codes.take(4)) '$c-L2'],
          skipped: [for (final c in codes.skip(4)) '$c-L1'],
        ),
      );
      await shot('omissions');
    });
    test('more_stats', () async {
      await dialog(
        (ctx) =>
            showTimetableStats(ctx, timetable: () => week(), onOpen: () {}),
      );
      await shot('stats');
      await hit('Exams');
      await shot('stats_exams');
    });
    test('more_notice', () async {
      await dialog(
        (ctx) => TimetableChangesNotice.notify(
          ctx,
          TimetableReconciliation([
            for (final (i, course) in week().availableCourses.indexed)
              SectionChange(
                courseCode: course.courseCode,
                courseTitle: course.courseTitle,
                sectionId: 'L1',
                oldSection: course.sections.first,
                newSection: i.isEven ? null : course.sections.last,
                changedFields: i.isEven ? [] : ['Timing'],
                courseDropped: i == 0,
              ),
          ]),
        ),
      );
      await shot('notice');
    });
    test('more_bounded_hours', () async {
      await generatorPage(week().availableCourses);
      await hit('Class times');
      await hit(find.byType(AppDropdown<TimeOfDayPreference>));
      await hit('Afternoon (after 12 PM)');
      await shot('selected_preference');
      final slider = find.byType(RangeSlider);
      await t.ensureVisible(slider);
      t.widget<RangeSlider>(slider).onChanged!(const RangeValues(2, 9));
      await settle();
      await shot('bounded_hours');
      await hit(find.byTooltip('Clear class hours'));
    });
    test('more_export', () async {
      await dialog(
        (ctx) => showExportComplete(
          ctx,
          '/Users/student/Downloads/Registration first preference without morning classes and alternative practicals.ics',
        ),
      );
      await shot('export_success');
      await hit('File location');
      await shot('export_detail');
    });
    test('more_calendar', () async {
      final finish = Completer<void>();
      await dialog(
        (ctx) => showCalendarSubscription(
          ctx,
          week(),
          'fixture',
          onTurnOff: () => finish.future,
        ),
      );
      await shot('calendar_link');
      final turnOff = find.text('Turn off link');
      await t.ensureVisible(turnOff);
      await t.tap(turnOff);
      await t.pump(const Duration(milliseconds: 120));
      await t.tap(find.text('Done'));
      await settle();
      finish.complete();
      await settle();
      expect(find.text('Launch'), findsOneWidget);
    });
    test('more_filters', () async {
      var filters = const CourseFilters();
      await open(
        Scaffold(
          body: StatefulBuilder(
            builder: (context, update) => CourseFiltersPanel(
              filters: filters,
              onChanged: (next) => update(() => filters = next),
              count: 12,
              onDone: () {},
              amounts: const [1, 2, 3, 4, 5],
              amountLabel: 'Units',
              hasBranch: true,
            ),
          ),
        ),
      );
      await hit('Midsem');
      await shot('midsem');
      await hit('OK');
      await hit(find.textContaining(RegExp(r'^Midsem \d')));
      await hit('Cancel');
      expect(find.textContaining(RegExp(r'^Midsem \d')), findsOneWidget);
      await shot('picked_date');
      await hit('Compre');
      await shot('compre');
    });
    test('more_remove', () async {
      await editorPage();
      // At once, with an Undo.
      t
          .state<HomeScreenState>(find.byType(HomeScreen))
          .removeAllInBasis(CreditBasis.units);
      await settle();
      await shot('remove_basis');
    });
    test('more_editor', () async {
      await editorPage();
      if (device != 'desktop') {
        await hit('Build');
        await shot('build_choices');
        await t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
        await settle();
        await hit('Courses');
        await shot('course_drawer');
        await t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
        await settle();
      }
      final state = t.state<HomeScreenState>(find.byType(HomeScreen));
      state.editor.markUnsaved(true);
      unawaited(state.logout());
      await settle();
      await shot('leave_account');
    });
    test('more_back', () async {
      await local();
      await dialog(
        (ctx) => Navigator.push(
          ctx,
          TimetableEditorScreen.route('w', initialTimetable: week()),
        ),
      );
      t
          .state<HomeScreenState>(find.byType(HomeScreen))
          .editor
          .markUnsaved(true);
      await settle();
      await t.state<NavigatorState>(find.byType(Navigator).first).maybePop();
      await settle();
      await shot('leave_editor');
    });
    test('more_week', () async {
      await local();
      await editorPage();
      unawaited(
        t.state<WeekToolsState>(find.byType(WeekTools)).slot(DayOfWeek.M, 1),
      );
      signed();
      await settle();
      await shot('free_hour');
      await hit(find.byTooltip('Add weekly event'));
      expect(find.text('8:00 AM – 9:00 AM'), findsOneWidget);
      await shot('weekly_event');
    });
    test('more_library', () async {
      await local();
      await open(const TimetablesScreen());
      await hit('Import');
      await hit('Paste text');
      await shot('library_import');
      await hit('Cancel');
      await hit(find.byTooltip('More timetable actions'));
      await hit('Clear all plans');
      await shot('library_clear');
    });
    test('more_offline', () async {
      await dialog(
        (ctx) => chooseOfflineTimetable(ctx, [
          week(),
          week(id: 'b', name: 'Backup week'),
        ]),
      );
      await shot('offline_picker');
    });
    test('more_migration', () async {
      await local();
      signed();
      await db
          .collection('users')
          .doc(AuthService().userDocId!)
          .collection('timetables')
          .doc('existing')
          .set({'timetableData': week(id: 'existing').toJson()});
      await t.runAsync(() async {
        await TimetableService().getAllTimetables();
      });
      await open(const TimetablesScreen());
      await shot('library_migration');
      expect(find.text('Bring your timetables along?'), findsOneWidget);
    });
    test('more_sample', () async {
      await local();
      final courses = week().availableCourses.take(4).toList();
      final constraints = TimetableConstraints(
        mandatoryCourses: codes.take(4).toList(),
      );
      await open(
        SampleTimetablesScreen(
          initialPick: AutoLoadCDCResult(primaryBranch: 'A7', semester: '1-1'),
          courseLoader: () async => courses,
          sampleBuilder:
              (_, courses) async => SampleTimetables(
                codes: codes.take(4).toList(),
                samples:
                    TimetableRanker.rank(
                      await TimetableGenerator.generateTimetables(
                        courses,
                        constraints,
                      ),
                      constraints,
                      courses,
                    ).ranked,
              ),
        ),
      );
      await shot('sample_success');
      await t.tap(find.text('Use this').hitTestable().first);
      await settle();
      await shot('sample_use');
      await hit('Overwrite…');
      await shot('sample_targets');
      await hit(week().name);
      await shot('sample_overwrite');
    });
    test('more_labs', () async {
      await generatorPage(week().availableCourses);
      await hit('Class times');
      await hit(find.text('Add').last);
      expect(find.text('Lab times to avoid'), findsOneWidget);
      await shot('avoid_labs');
    });
    test('more_instructors', () async {
      await generatorPage(week().availableCourses);
      await hit('Instructors');
      await hit('Add');
      await shot('avoid_instructors');
      await hit(find.text('Prof. Sudarshan Subramanian'));
      await shot('selected_instructor');
    });
    test('more_no_fit', () async {
      await generatorPage([makeCourse(), makeCourse(courseCode: 'CS F333')]);
      await hit('Generate Timetables');
      await shot('generator_clash');
      expect(find.text('No timetable fits'), findsOneWidget);
    });
    test('more_basis', () async {
      await generatorPage([
        ...week().availableCourses,
        makeCourse(courseCode: 'H F111', totalCreditHours: 10, totalCredits: 0),
      ]);
      await hit('Credit hours');
      await shot('switch_basis');
      expect(find.text('Switch'), findsOneWidget);
    });
    test('presets', () async {
      await open(
        Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: week().availableCourses,
            currentCourses: codes.take(4).toSet(),
            onTimetableSelected: (_) {},
          ),
        ),
      );
      await hit('Generator presets');
      await shot('presets');
      await hit('Save current preferences');
      await shot('save_preset');
      await t.enterText(
        find.byType(TextField).last,
        'Keep Tuesday afternoons free for laboratory work',
      );
      await hit('Save');
      await shot('saved_preset');
      await hit(find.byTooltip('Delete preset'));
      await shot('delete_preset');
    });
    test('generator_results', () async {
      await open(
        Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: week().availableCourses,
            currentCourses: codes.take(4).toSet(),
            onTimetableSelected: (_) {},
          ),
        ),
      );
      await hit(find.textContaining('Use my timetable'));
      await hit('Generate Timetables');
      await shot('generated');
      await hit('Less packed');
      await shot('refined');
    });
    test('import_valid', () async {
      signed();
      await TimetableSharingService().publish(
        week().copyWith(shareId: () => '10000000-0000-4000-8000-000000000000'),
      );
      await dialog(
        (ctx) => ImportTimetableDialog.show(
          ctx,
          initialCode: '10000000-0000-4000-8000-000000000000',
        ),
      );
      await shot('shared_import');
    });
    test('no_times', () async {
      await t.runAsync(() => BranchStructureService().getAvailableBranches());
      await open(
        SampleTimetablesScreen(
          initialPick: AutoLoadCDCResult(primaryBranch: 'A7', semester: '2-1'),
          courseLoader: () async => week().availableCourses,
          sampleBuilder:
              (_, _) async =>
                  SampleTimetables(codes: [], leftOut: codes, samples: []),
        ),
      );
      await shot('missing_times');
    });
    test('restore_error', () async {
      signed();
      await db
          .collection('users')
          .doc(AuthService().userDocId!)
          .collection('archivedTimetables')
          .doc('old')
          .set({
            'timetables': ['unreadable'],
          });
      await open(
        ArchivedTimetablesScreen(
          semester: ArchivedSemester(
            id: 'old',
            academicYear: '2025–26',
            semester: 2,
            archivedAt: DateTime.now(),
            timetableCount: 1,
          ),
        ),
      );
      await shot('archive_error');
    });
    test('oneplan', () async {
      await open(TimetableComparisonScreen(presetTimetables: [week()]));
      await shot('one_plan');
    });
    test('loading', () async {
      final wait = Completer<List<Course>>();
      await open(
        SampleTimetablesScreen(courseLoader: () => wait.future),
        loading: true,
      );
      await t.pump();
      await shot('loading');
      wait.completeError(StateError('offline'));
      await settle();
      await shot('offline');
    });
    test('privacy', () async {
      await dialog((ctx) => chooseShare(ctx, week()));
      await shot('privacy');
      await hit('30 days');
      await shot('expiry');
      await hit('Full timetable');
      await shot('privacy_full');
    });
    test('published', () async {
      await dialog(
        (ctx) => ShareTimetableDialog.show(
          ctx,
          week().copyWith(shareId: () => 'example-code'),
          onNewCode: (_) async {},
        ),
      );
      await shot('published');
      await hit('Make a new link');
      await shot('replace');
      await hit(find.text('Make a new link').last);
      await shot('replacement_url');
    });
    test('group_prompt', () async {
      await local();
      await open(const FreeSlotFinderScreen());
      await hit('Add schedule');
      await hit('Availability link');
      await shot('availability_paste');
    });
    test('importtext', () async {
      await local();
      await dialog(
        (ctx) => AppDialog.open(
          context: ctx,
          builder: (_) => const ReadWeekDialog(),
        ),
      );
      await t.enterText(find.byType(TextField), 'WRONG CODE');
      await hit('Check sections');
      await shot('no_match');
      await t.enterText(
        find.byType(TextField),
        'CS F363 L1\nCS F999 L1\nCS F364 L1\nMATH F211 L2\nCS F363 L1',
      );
      await hit('Check sections');
      expect(find.text('No match · 1'), findsOneWidget);
      expect(find.text('Duplicates ignored · 1'), findsOneWidget);
      await shot('partial');
      await hit(find.byType(CheckboxListTile));
      await shot('unchecked');
    });
    test('emptyarchive', () async {
      await open(
        ArchivedTimetablesScreen(
          semester: ArchivedSemester(
            id: 'old',
            academicYear: '2025–26',
            semester: 2,
            archivedAt: DateTime.now(),
            timetableCount: 0,
          ),
        ),
      );
      await shot('no_archives');
    });
    test('recovery_empty', () async {
      await open(const PlanHistoryScreen());
      await shot('no_recovery');
    });
    test('hours', () async {
      await open(
        Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: week().availableCourses,
            currentCourses: codes.take(4).toSet(),
            onTimetableSelected: (_) {},
          ),
        ),
      );
      await hit(find.textContaining('Use my timetable'));
      await shot('preselected');
      await hit('Instructors');
      await shot('instructors');
      await hit('Rank');
      await shot('ranking');
    });
    test('preferences', () async {
      await open(
        HomeScreen(
          timetable: week(),
          timetableService: TimetableService(),
          onUnsavedChangesChanged: (_) {},
        ),
      );
      await hit(find.byTooltip('Editor menu'));
      await hit('Week preferences');
      await shot('week_preferences');
    });
    test('import', () async {
      signed();
      await dialog((ctx) => ImportTimetableDialog.show(ctx));
      await t.enterText(
        find.byType(TextField),
        'https://example.test/wrong/path',
      );
      await settle();
      await hit('Find it');
      await shot('invalid_url');
      await t.enterText(find.byType(TextField), 'missing');
      await settle();
      await hit('Find it');
      await shot('unknown_code');
    });
    test('export', () async {
      await dialog(
        (ctx) => ExportOptionsDialog.show(
          ctx,
          example: TimetableSlot(
            day: DayOfWeek.T,
            hours: [2],
            courseCode: 'BIOT F422',
            courseTitle: 'Advanced Topics in Computer Science and Engineering',
            sectionId: 'L1',
            instructor: 'Professor Subramanian',
            room: 'Lecture Theatre 401',
          ),
        ),
      );
      for (final title in ['Course name', 'Course code']) {
        final f = find.ancestor(
          of: find.text(title),
          matching: find.byType(FilterChip),
        );
        if (t.widget<FilterChip>(f).selected) await hit(title);
      }
      await shot('unnamed');
      await hit('Course code');
      await hit('Exam dates');
      await shot('export');
    });
    test('calendar', () async {
      await dialog((ctx) => ExportOptionsDialog.show(ctx, image: false));
      await hit('Instructor');
      await shot('calendar');
    });
    test('groups', () async {
      await local();
      await open(const FreeSlotFinderScreen());
      await shot('free');
      await hit('Add schedule');
      await shot('add_menu');
      await hit('Second alternative');
      await shot('two_plans');
      await hit('Study groups');
      await shot('group_empty');
      await hit('Save selection');
      await shot('group_name');
      await t.enterText(
        find.byType(TextField),
        'Machine Learning lab and project discussion group',
      );
      await hit('Continue');
      await hit('Study groups');
      await shot('group_saved');
      await hit('Close');
      await hit(find.byType(ActionChip));
      await shot('slot');
      await hit('Create event');
      await shot('event');
      await hit('Add to Calendar');
      expect(find.text('Enter an event title.'), findsOneWidget);
      await shot('blank_submit');
    });
    test('archive', () async {
      signed();
      await db
          .collection('users')
          .doc(AuthService().userDocId!)
          .collection('archivedTimetables')
          .doc('old')
          .set({
            'timetables': [
              week().toJson(),
              week(id: 'y', name: 'Computer Networks backup').toJson(),
            ],
          });
      await open(
        ArchivedTimetablesScreen(
          semester: ArchivedSemester(
            id: 'old',
            academicYear: '2025–26',
            semester: 2,
            archivedAt: DateTime.now(),
            timetableCount: 2,
          ),
        ),
      );
      await shot('archive');
      await hit(week().name);
      await shot('archived_detail');
    });
    test('history', () async {
      final tt = week();
      final editor = TimetableEditorController(
        service: _Service(),
        onUnsavedChanged: (_) {},
        onCourseAdded: (_) {},
        onError: (_) {},
      )..currentTimetable = tt;
      addTearDown(editor.dispose);
      await editor.journal.keep(
        week(offset: 1),
        'Before the last registration round',
      );
      await open(PlanHistoryScreen(editor: editor));
      await hit('Save checkpoint');
      await shot('checkpoint');
      await hit('Cancel');
      await hit('Before the last registration round');
      await shot('history');
      await hit('View sections');
      await shot('sections');
      editor.markUnsaved(true);
      await hit('Restore in editor');
      await shot('restore');
    });
    test('recovery', () async {
      await PlanJournal(
        StudentStore.current(),
        '',
      ).keep(week(), 'Offline conflict', kind: 'trash');
      await open(const PlanHistoryScreen());
      await hit(week().name);
      await hit('View sections');
      await shot('recover');
    });
    test('editor', () async {
      await open(
        HomeScreen(
          timetable: week(),
          timetableService: TimetableService(),
          onUnsavedChangesChanged: (_) {},
        ),
      );
      await hit(find.byTooltip('Editor menu'));
      await shot('editor');
      if (device != 'desktop') {
        await hit('Rules');
        await t.ensureVisible(find.text('Rules'));
        await settle();
        await shot('rules');
        await hit('Allow exam clashes');
        await shot('override');
      }
      await hit('Clear timetable');
      await shot('clear');
    });
    test('compare', () async {
      await open(
        TimetableComparisonScreen(
          presetTimetables: [
            week(),
            week(
              id: 'y',
              name: 'Registration preference with afternoon classes',
              offset: 1,
            ),
          ],
        ),
      );
      await hit(find.byTooltip('Swap sides'));
      await shot('swap_sides');
      await hit('All week stats');
      await shot('statistics');
    });
    test('library', () async {
      await local();
      await open(const TimetablesScreen());
      await shot('library');
      await hit('New timetable');
      await shot('create');
      await hit('Cancel');
      await hit(find.byTooltip('Plan actions'));
      await shot('plan_menu');
      await hit('Rename');
      await shot('rename');
      await hit('Cancel');
      await hit(find.byTooltip('Plan actions'));
      await hit('Delete');
      await shot('delete');
      await hit('Cancel');
    });
    test('trim', () async {
      final tt = makeTimetable(courses: week().availableCourses);
      await open(
        TrimTimetableScreen(
          link: TimetableSelectionLink(
            selectedSections: tt.selectedSections,
            availableCourses: tt.availableCourses,
            onSectionToggle: (_, _, _) {},
            revision: ValueNotifier(0),
            timetableName: tt.name,
          ),
        ),
      );
      await shot('trim');
      await hit('Keep these');
      await shot('trim_confirmation');
      await hit('Cancel');
      await hit('Pinned courses · 0');
      await hit(find.byType(CheckboxListTile));
      await shot('pin');
      await hit('Apply');
      await hit('Tune');
      await shot('tune');
      await hit('Class times');
      await shot('tune_times');
    });
    test('sample', () async {
      await t.runAsync(() => BranchStructureService().getAvailableBranches());
      await open(
        SampleTimetablesScreen(
          initialPick: AutoLoadCDCResult(primaryBranch: 'A7', semester: '2-1'),
          courseLoader: () async => week().availableCourses,
          sampleBuilder:
              (_, _) async => SampleTimetables(codes: codes, samples: []),
        ),
      );
      await shot('sample');
      await hit('Pick another semester');
      expect(find.text('Generate samples'), findsOneWidget);
      await shot('change_semester');
    });
    test('add', () async {
      final tt = week();
      await open(
        AddSwapScreen(
          timetable: tt,
          onSectionToggle: (_, _, _) {},
          undoRedo: UndoRedoService(),
          onUndo: () {},
          revision: ValueNotifier(0),
          allowSectionClash: () => false,
          onReplace: (_) => true,
        ),
      );
      await t.enterText(find.byType(TextField).first, 'CS F363');
      await t.pump(const Duration(milliseconds: 500));
      await settle();
      await hit(find.byIcon(Icons.expand_more_rounded));
      await shot('expanded');
      await t.ensureVisible(find.text('L1').first);
      await settle();
      await shot('add_sections');
      await hit('Replace one');
      await shot('replace_mode');
      await hit(find.textContaining('BIOT F422'));
      await shot('replacement');
      await hit('What should stay the same?');
      await shot('locks');
      await hit('What should stay the same?');
      await hit('Mark full');
      await shot('no_fit');
      await hit('Course');
      await shot('other_courses');
    });
    test('trim_empty', () async {
      await open(const TrimTimetableScreen());
      await shot('trim_empty');
    });
    test('draft', () async {
      final tt = week();
      final editor = TimetableEditorController(
        service: _Service(),
        onUnsavedChanged: (_) {},
        onCourseAdded: (_) {},
        onError: (_) {},
      )..currentTimetable = tt;
      addTearDown(editor.dispose);
      await editor.journal.keep(
        week(offset: 1),
        'Before registration',
        kind: 'draft',
      );
      await open(PlanHistoryScreen(editor: editor));
      await hit('Before registration');
      await hit('Remove draft');
      await shot('discard');
    });
    test('generator', () async {
      await open(
        Scaffold(
          body: TimetableGeneratorWidget(
            availableCourses: week().availableCourses,
            currentCourses: codes.take(4).toSet(),
            onTimetableSelected: (_) {},
          ),
        ),
      );
      await shot('generator');
      await hit('Exam slots');
      await shot('exam_slots');
      await hit('Class times');
      await shot('class_times');
      await hit(find.text('Add'));
      await shot('avoid');
    });
    if (device == 'desktop') {
      test('more_guest', () async {
        await local();
        await AuthService().signInAsGuest();
        AppRoutes.pendingShareCode = 'fixture';
        addTearDown(() {
          AppRoutes.pendingShareCode = null;
        });
        await open(const HomeScreen());
        await shot('guest_shared');
        expect(find.text('Sign in to open this timetable'), findsOneWidget);
      });
    }
  }
}

import 'dart:io';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
// Comes with firebase_core; only its test mocks are used.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/widgets/registration_practice.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_constraints.dart' show ConstraintSelectedSection, GeneratedTimetable;
import 'package:timetable_maker/screens/generator_screen.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/screens/timetable_editor_screen.dart';
import 'package:timetable_maker/screens/plan_history_screen.dart';
import 'package:timetable_maker/screens/registration_screen.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import 'package:timetable_maker/services/data/registration_access.dart';
import 'package:timetable_maker/services/data/section_availability.dart';
import 'package:timetable_maker/services/data/data_freshness_service.dart';
import 'package:timetable_maker/services/data/student_plan_sync.dart';
import 'package:timetable_maker/utils/guide_content.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/export_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/widgets/auto_load_cdc_dialog.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import 'package:timetable_maker/widgets/campus_selector_widget.dart';
import 'package:timetable_maker/widgets/export_options_dialog.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';

import '../helpers/day_tab.dart';
import '../helpers/fake_path_provider.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import '../helpers/test_data.dart';
import '../helpers/preview_harness.dart';
import 'package:timetable_maker/screens/timetables_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/timetable/editor_parts.dart';
import 'package:timetable_maker/utils/demo_data.dart';

class _HistoryEditor extends Mock implements TimetableEditorController {}
class _Auth extends Mock implements FirebaseAuth {}

// The timetable library's Connect AI button listens to AdminService.
class _CoreWithStorage extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    apps.single.options.storageBucket = 'demo-test.appspot.com';
    return apps;
  }
}

void main() {
  final service = TimetableService();
  late FakeFirebaseFirestore db;

  // Some services take FirebaseFirestore.instance as they are created.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestFirebaseCoreHostApi.setUp(_CoreWithStorage());
    await Firebase.initializeApp();
  });
  setUp(() async {
    installFakePathProvider('home_screen');
    SharedPreferences.setMockInitialValues({});
    ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) {};
    db = FakeFirebaseFirestore();
    for (final c in Campus.values) {
      await CampusService.metadataDocRef(db, c.code).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
      await CampusService.timetableRef(db, c.code).doc('CS_F211').set({
        'course_title': 'DSA',
        'sections': [makeSection().toJson()],
      });
    }
    CourseDataService()
      ..firestoreForTest = db
      ..clearCache();
    CoursesMasterService().firestoreForTest = db;
    AuthService().authForTest = _Auth();
    await CampusService.setCampus(Campus.hyderabad);
    service.invalidateCache();
    // Keeps the tour from opening over the page.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  });
  tearDown(() {
    ToastService.presenter = null;
    CourseDataService().firestoreForTest = null;
    CoursesMasterService().firestoreForTest = null;
    AuthService().authForTest = null;
  });

  void desktop(WidgetTester tester) {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// Files are read in real time, everything else in the test's.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 25; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  HomeScreenState editor(WidgetTester tester) =>
      tester.state<HomeScreenState>(find.byType(HomeScreen));

  Future<void> switchTo(WidgetTester tester, Campus campus) async {
    await tester.tap(find.byType(CampusSelectorWidget));
    await settle(tester);
    await tester.tap(find.text(campus.displayName).last);
    await settle(tester);
    await tester.tap(find.text('Clear and switch'));
    await settle(tester);
  }

  /// A saved timetable whose room has since changed in the official one.
  Future<Timetable> savedWithOldRoom() async {
    await AuthService().signInAsGuest();
    final tt = await service.createNewTimetable('Plan');
    tt.selectedSections.add(SelectedSection(
      courseCode: 'CS F211', sectionId: 'L1', section: makeSection(room: 'OLD'),
    ));
    await service.saveTimetable(tt);
    return tt;
  }

  testWidgets('a new timetable counts the way the student registers', (tester) async {
    addTearDown(() => studentBatchForTest = null);
    await tester.runAsync(() async {
      await AuthService().signInAsGuest();
      await CampusService.timetableRef(db, 'hyderabad').doc('CHEM_U101').set({
        'course_title': 'CHEMISTRY', 'total_credit_hours': 7, 'sections': [makeSection().toJson()],
      });
      for (final (year, basis) in [
        (2026, CreditBasis.hours),
        (2025, CreditBasis.units),
        (null, CreditBasis.units),
      ]) {
        studentBatchForTest = year;
        expect((await service.createNewTimetable('Plan')).creditBasis, basis);
      }
      studentBatchForTest = 2026;
      expect((await service.createNewTimetable('Plan', creditBasis: CreditBasis.units)).creditBasis,
          CreditBasis.units, reason: 'an import keeps its own');
    });
  });

  testWidgets('the list shows what opening a timetable updated', (tester) async {
    await tester.runAsync(() async {
      final tt = await savedWithOldRoom();
      Future<String> listed() async => (await service.getAllTimetables())
          .firstWhere((t) => t.id == tt.id).selectedSections.single.section.room;
      expect(await listed(), 'OLD');
      expect((await service.getTimetableById(tt.id))!.reconciliation!.updatedCount, 1);
      expect(await listed(), makeSection().room);
    });
  });

  testWidgets('a save made while a timetable is still opening is kept', (tester) async {
    await tester.runAsync(() async {
      final tt = await savedWithOldRoom();
      CourseDataService().clearCache();
      final opening = service.getTimetableById(tt.id);
      tt.selectedSections.clear();
      // Opening has read the saved copy, and waits for the courses.
      await Future<void>.delayed(Duration.zero);
      await service.saveTimetable(tt);
      await opening;
      service.invalidateCache();
      expect((await service.getAllTimetables()).firstWhere((t) => t.id == tt.id).selectedSections, isEmpty);
    });
  });

  testWidgets('a guest can save, and changing campus starts an empty timetable there', (tester) async {
    desktop(tester);
    await AuthService().signInAsGuest();
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);

    final old = editor(tester).currentTimetable!;
    editor(tester).addSection('CS F211', 'L1');
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('editor-save')));
    await settle(tester);
    expect(editor(tester).hasUnsavedChanges, isFalse);

    await switchTo(tester, Campus.pilani);
    final now = editor(tester).currentTimetable!;
    expect(CampusService.currentCampus, Campus.pilani);
    expect((now.campus, now.selectedSections.length), (Campus.pilani, 0));
    expect(now.availableCourses, isNotEmpty);

    final all = (await tester.runAsync(service.getAllTimetables))!;
    final kept = all.firstWhere((t) => t.id == old.id);
    expect((kept.campus, kept.selectedSections.length), (Campus.hyderabad, 1));

    // Opened again, it stays on the new campus.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    expect(editor(tester).currentTimetable!.id, now.id);
  });

  for (final phone in [false, true]) {
    testWidgets('the course browser names the booklet its courses came from, phone $phone', (tester) async {
      usePreviewSurface(tester, phone ? const Size(780, 1688) : const Size(2560, 1600));
      await tester.runAsync(loadPreviewFont);
      await CampusService.metadataDocRef(db, 'hyderabad').set({
        'version': 'v1', 'lastUpdated': '2027-01-02T10:21:56Z', 'uploadedAt': '2027-01-02T10:21:56Z',
        'sourceFile': 'TIMETABLE II SEMESTER 2026 - 27.pdf',
      });
      // From before names were kept.
      await CampusService.metadataDocRef(db, 'pilani').set({'version': 'v1', 'lastUpdated': '2026-12-18T17:13:13Z', 'uploadedAt': '2026-12-18T17:13:13Z'});
      await AuthService().signInAsGuest();
      const frame = ValueKey('booklet');
      await tester.pumpWidget(RepaintBoundary(key: frame, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: const HomeScreen(),
      )));
      await settle(tester);
      if (phone) {
        tester.widget<MobileEditorDock>(find.byType(MobileEditorDock)).onCourses();
        await settle(tester);
      }
      expect(find.text('TIMETABLE II SEMESTER 2026 - 27.pdf'), findsOneWidget);
      expect(find.text(' · 2 Jan'), findsOneWidget);
      await capturePreview(tester, 'booklet_${phone ? 'phone' : 'desktop'}', boundaryFinder: find.byKey(frame));
      if (phone) return;
      await switchTo(tester, Campus.pilani);
      expect(find.textContaining('.pdf'), findsNothing);
      expect(find.text('Uploaded 18 Dec'), findsOneWidget);
    });
  }

  testWidgets('exports ask before they start, and stop when told to', (tester) async {
    desktop(tester);
    final said = <String>[];
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction, onNever}) => said.add(message);
    await AuthService().signInAsGuest();
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    Future<void> export(String what) async {
      await tester.tap(find.byTooltip('Export & calendar sync'));
      await settle(tester);
      await tester.tap(find.text(what));
      await settle(tester);
    }

    for (final what in ['Export calendar (.ics)', 'Export image (.png)', 'Export .tt file']) {
      await export(what);
      expect(find.byType(Dialog), findsNothing);
      expect(said.removeLast(), 'Add courses to your timetable before exporting.');
    }

    // Its tutorial is still missing.
    editor(tester).currentTimetable!.availableCourses.add(
      makeCourse(
        courseCode: 'CS F212',
        sections: [
          makeSection(),
          makeSection(sectionId: 'T1', type: SectionType.T, days: [DayOfWeek.T]),
        ],
      ),
    );
    editor(tester).addSection('CS F212', 'L1');
    await settle(tester);
    said.clear();
    await export('Export image (.png)');
    // Said, not asked.
    expect(said.removeLast(), contains('The image shows what you have so far'));
    expect(find.byType(ExportOptionsDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);

    await export('Export calendar (.ics)');
    expect(find.byType(ExportOptionsDialog), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(said, isEmpty);
  });

  testWidgets('changing campus leaves no unused timetable behind', (tester) async {
    desktop(tester);
    await AuthService().signInAsGuest();
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    await switchTo(tester, Campus.pilani);
    await switchTo(tester, Campus.goa);
    final all = (await tester.runAsync(service.getAllTimetables))!;
    expect([for (final t in all) t.campus], [Campus.goa]);
    expect(editor(tester).currentTimetable!.id, all.single.id);
  });

  testWidgets('a guest\'s imported file opens on its own campus, with nothing to undo', (tester) async {
    desktop(tester);
    final dir = Directory.systemTemp.createTempSync('tt_import').path;
    final file = makeTimetable(name: 'Mine', campus: Campus.goa, selectedSections: [makeSelectedSection(courseCode: 'CS F211')]);
    await tester.runAsync(() => ExportService.exportToTT(file, customPath: dir));
    FilePicker.platform = _Picker('$dir/timetable.tt');
    await AuthService().signInAsGuest();
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await settle(tester);
    editor(tester).addSection('CS F211', 'L1');

    editor(tester).importFromTT();
    await settle(tester);
    await tester.tap(find.text('Import'));
    await settle(tester);
    final now = editor(tester).currentTimetable!;
    expect((now.name, now.campus, now.selectedSections.length), ('Mine', Campus.goa, 1));
    expect(CampusService.currentCampus, Campus.goa);
    expect(now.availableCourses.single.courseCode, 'CS F211');
    expect(editor(tester).undoRedoService.canUndo, isFalse);
  });

  testWidgets('a refresh does not put the old timetable back over an imported one', (tester) async {
    desktop(tester);
    final dir = Directory.systemTemp.createTempSync('tt_import').path;
    final file = makeTimetable(name: 'Mine', selectedSections: [makeSelectedSection(courseCode: 'CS F211')]);
    await tester.runAsync(() => ExportService.exportToTT(file, customPath: dir));
    FilePicker.platform = _Picker('$dir/timetable.tt');
    await AuthService().signInAsGuest();
    final card = makeTimetable(id: 'old', name: 'Old', courses: [makeCourse()]);
    await tester.runAsync(() => service.saveTimetable(card));
    await tester.pumpWidget(MaterialApp(
      home: TimetableEditorScreen(timetableId: card.id, initialTimetable: card),
    ));
    await tester.pump();
    // Edited while its first refresh runs, so another one waits for the edits to go.
    editor(tester).removeSection('CS F111', 'L1');
    await settle(tester);
    editor(tester).importFromTT();
    await settle(tester);
    await tester.tap(find.text('Import'));
    await settle(tester);
    await settle(tester);
    expect(editor(tester).currentTimetable!.name, 'Mine');
    // Its own page, so a reload or a copied address is about this one.
    final page = tester.widget<TimetableEditorScreen>(find.byType(TimetableEditorScreen));
    expect(page.timetableId, editor(tester).currentTimetable!.id);
    expect(ModalRoute.of(tester.element(find.byType(HomeScreen)))!.settings.name,
        AppRoutes.timetablePath(page.timetableId));
  });

  testWidgets('changing campus in the editor keeps what it counts in, but not the share link', (tester) async {
    desktop(tester);
    final tt = makeTimetable(courses: [makeCourse()]).copyWith(creditBasis: CreditBasis.hours, shareId: () => 'old');
    await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt)));
    await settle(tester);
    await switchTo(tester, Campus.goa);
    final now = editor(tester).currentTimetable!;
    expect((now.campus, now.selectedSections.length, now.creditBasis, now.shareId),
        (Campus.goa, 0, CreditBasis.hours, null));
  });

  testWidgets('edits in the editor do not reach the timetable it was opened from', (tester) async {
    desktop(tester);
    final card = makeTimetable(courses: [makeCourse()]);
    await tester.pumpWidget(MaterialApp(
      home: TimetableEditorScreen(timetableId: card.id, initialTimetable: card),
    ));
    await tester.pump();
    editor(tester).removeSection('CS F111', 'L1');
    expect(editor(tester).currentTimetable!.selectedSections, isEmpty);
    expect(card.selectedSections, hasLength(1));
    await settle(tester);
  });

  for (final phone in [false, true]) {
    testWidgets('Registration respects student switches, deep links and admin changes, phone $phone', (tester) async {
      phone ? usePreviewSurface(tester, const Size(780, 1688)) : desktop(tester);
      await AuthService().signInAsGuest();
      final access = RegistrationAccess.instance;
      addTearDown(() {
        access.setAdmin(false);
        access.apply(null);
      });
      access.apply({'registration_off': true, 'erp_enabled': true});
      final week = makeTimetable(courses: [makeCourse()]);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: week, openRegistration: true)));
      await settle(tester);
      final action = find.text(phone ? 'Register' : 'Registration');
      expect(action, findsNothing);
      AppRoutes.openRegistration!();
      await settle(tester);
      expect(find.byType(RegistrationScreen), findsNothing);

      access.setAdmin(true);
      await settle(tester);
      expect(action, findsOneWidget);
      await tester.tap(action);
      await settle(tester);
      expect(find.byType(RegistrationScreen), findsOneWidget);
      expect(find.text('Got it on ERP'), findsWidgets);
      access.setAdmin(false);
      await settle(tester);
      expect(find.text('Registration mode is temporarily off.'), findsOneWidget);
      expect(find.text('Got it on ERP'), findsNothing);
      await tester.pageBack();
      await settle(tester);
      expect(action, findsNothing);
      access.apply({'registration_off': false});
      await settle(tester);
      expect(action, findsOneWidget);
      expect(editor(tester).currentTimetable!.selectedSections, hasLength(1));
    });
  }

  testWidgets('shared reports fit beside personal registration marks on a phone', (tester) async {
    usePreviewSurface(tester, const Size(720, 1480));
    await tester.runAsync(loadPreviewFont);
    await AuthService().signInAsGuest();
    final week = DemoData.timetable;
    DataFreshnessService.firestoreForTest = db;
    addTearDown(() => DataFreshnessService.firestoreForTest = null);
    final access = RegistrationAccess()
      ..setAccount('uid','f20231234@hyderabad.bits-pilani.ac.in')
      ..apply({'availability_hyderabad_enabled':true,'current_term':week.term??'2026-2027_sem2'});
    final controller = TimetableEditorController(
      service: service, onUnsavedChanged: (_) {}, onCourseAdded: (_) {}, onError: fail,
    )..currentTimetable = week;
    addTearDown(controller.dispose);
    final now = DateTime.now();
    var reads = 0;
    await tester.pumpWidget(MaterialApp(
      theme:ThemeService().getLightThemeData(AppTheme.tabulr),
      home: RegistrationScreen(editor:controller,availabilityFactory: (tt) => SectionAvailability(
        campus:tt.campus.code, term:tt.term, plan:tt.id, access:access, clock:()=>now,
        versions:Stream.value('v1'), call:(args)async{
          expect(args['action'],'read');
          reads++;
          return {'version':'v1','now':now.millisecondsSinceEpoch,'until':now.millisecondsSinceEpoch+900000,
            'rows':{'CS F211 P1':{'at':now.millisecondsSinceEpoch-480000,'status':'Closed'}}};
        },
      )),
    ));
    await tester.pumpAndSettle();
    final report=find.text('Reported Closed · 8 min ago');
    expect(report,findsOneWidget);
    expect(find.text('0 / 7'),findsOneWidget);
    expect(find.text('Mark full').at(1).hitTestable(),findsOneWidget);
    await tester.tap(find.text('Auto · 15 min'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckedPopupMenuItem<String>));
    await tester.pumpAndSettle();
    expect(find.text('Manual'),findsOneWidget);
    await tester.tap(find.text('Got it on ERP').at(1));
    await tester.pumpAndSettle();
    expect(report,findsOneWidget);
    expect(find.text('1 / 7'),findsOneWidget);
    expect(reads,1);
    expect(tester.takeException(),isNull);
    await tester.pumpWidget(const SizedBox());
    access.dispose();
  });

  testWidgets('a refresh does not cut an open Registration page off from the timetable', (tester) async {
    desktop(tester);
    await AuthService().signInAsGuest();
    final card = makeTimetable(
      courses: [
        makeCourse(courseCode: 'CS F211', sections: [makeSection(), makeSection(sectionId: 'L2', hours: [2])]),
      ],
    );
    await tester.runAsync(() => service.saveTimetable(card));
    await tester.pumpWidget(MaterialApp(
      home: TimetableEditorScreen(timetableId: card.id, initialTimetable: card),
    ));
    await tester.pump();
    final home = editor(tester);
    final opened = home.currentTimetable;
    // The refresh is still on its way when the student goes on.
    Navigator.push(
      tester.element(find.byType(HomeScreen)),
      MaterialPageRoute<void>(builder: (_) => RegistrationScreen(editor: home.editor)),
    );
    await settle(tester);
    expect(home.currentTimetable, same(opened));

    await tester.tap(find.text('Full'));
    await settle(tester);
    await tester.tap(find.text('Use this week'));
    await settle(tester);
    expect(home.currentTimetable!.selectedSections.single.sectionId, 'L2');

    // It is applied once the student is back and has saved.
    await tester.tap(find.text('Save current plan'));
    await settle(tester);
    expect(find.byType(RegistrationScreen), findsOneWidget, reason: 'there is more to mark');
    Navigator.pop(tester.element(find.byType(RegistrationScreen)));
    await settle(tester);
    expect(home.currentTimetable, isNot(same(opened)));
    expect(home.currentTimetable!.selectedSections.single.sectionId, 'L2');
  });

  testWidgets('practice, backups and review stay available without moving the checklist', (tester) async {
    await AuthService().signInAsGuest();
    await tester.runAsync(() => UserSettingsService().initializeSettings(force: true));
    final s = Registration(makeTimetable(courses: [makeCourse()]));
    late StateSetter refresh;
    var asked = 0;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(builder: (_, set) {
      refresh = set;
      return Column(children: [
        RegistrationPrepare(s, onBackups: () async => asked++),
        const Text('below'),
      ]);
    }))));
    expect(find.text('Practise'), findsOneWidget);
    expect(find.text('Review'), findsOneWidget);
    final below = tester.getTopLeft(find.text('below'));
    refresh(() => s.mark('CS F111 L1', 'registered'));
    await tester.pump();
    expect(find.text('First time here?'), findsNothing);
    expect(find.text('Review'), findsOneWidget);
    expect(tester.getTopLeft(find.text('below')), below);
    refresh(() => s.mark('CS F111 L1', 'open'));
    await tester.pump();
    // Having practised, it is backups next.
    await tester.runAsync(() => UserSettingsService().markTutorialCompleted('registration_practice'));
    await tester.pump();
    expect(find.text('Backups'), findsOneWidget);
    await tester.runAsync(() => tester.tap(find.text('Backups')));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(find.text('Practise'), findsOneWidget);
  });

  testWidgets('a full course is swapped for its backup in one tap, and the swap can be undone', (tester) async {
    desktop(tester);
    await AuthService().signInAsGuest();
    await tester.runAsync(() => UserSettingsService().initializeSettings(force: true));
    await tester.runAsync(() => UserSettingsService().setElectiveBackups('CS F211', ['HSS F222', 'HSS F235']));
    addTearDown(() => UserSettingsService().setElectiveBackups('CS F211', const []));
    addTearDown(() => UserSettingsService().setElectiveBackups('HSS F222', const []));
    final courses = [
      makeCourse(courseCode: 'CS F211', sections: [makeSection()]),
      makeCourse(courseCode: 'HSS F222', sections: [makeSection(hours: [3])]),
      makeCourse(courseCode: 'HSS F235', sections: [makeSection(hours: [4])]),
    ];
    await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: makeTimetable(courses: courses, selectedSections: [
      makeSelectedSection(courseCode: 'CS F211', sectionId: 'L1', section: courses.first.sections.first),
    ]))));
    await tester.pump();
    final home = editor(tester);
    Navigator.push(
      tester.element(find.byType(HomeScreen)),
      MaterialPageRoute<void>(builder: (_) => RegistrationScreen(editor: home.editor)),
    );
    await settle(tester);
    expect(find.text('Backups · HSS\u00a0F222 → HSS\u00a0F235'), findsOneWidget);
    expect(find.text('No other section fits · HSS F222 is ready'), findsOneWidget);
    await tester.tap(find.text('Full'));
    await settle(tester);
    await tester.tap(find.bySemanticsLabel('Swap to HSS F222'));
    await settle(tester);
    expect(home.currentTimetable!.selectedSections.single.courseCode, 'HSS F222');
    expect(UserSettingsService().electiveBackups['HSS F222'], ['HSS F235'], reason: 'the next one stands in now');
    await tester.tap(find.text('Undo').first);
    await settle(tester);
    expect(home.currentTimetable!.selectedSections.single.courseCode, 'CS F211');

    // Undo takes back the latest thing, swap or mark.
    await tester.tap(find.bySemanticsLabel('Swap to HSS F222'));
    await settle(tester);
    await tester.tap(find.text('Got it on ERP'));
    await settle(tester);
    expect(find.text('Tabulr won’t move this'), findsOneWidget);
    await tester.tap(find.text('Undo').first);
    await settle(tester);
    expect(find.text('Tabulr won’t move this'), findsNothing);
    expect(home.currentTimetable!.selectedSections.single.courseCode, 'HSS F222', reason: 'the swap stays');
  });

  for (final narrow in [false, true]) {
    testWidgets('Registration buttons hold still while the course list and backups arrive, phone $narrow', (tester) async {
      narrow ? usePreviewSurface(tester, const Size(780, 3600)) : desktop(tester);
      await AuthService().signInAsGuest();
      final courses = [
        for (final (i, code) in ['CS F211', 'CS F212', 'CS F213'].indexed)
          makeCourse(courseCode: code, sections: [
            makeSection(hours: [i + 1]),
            makeSection(sectionId: 'L2', hours: [i + 5]),
          ]),
      ];
      final week = makeTimetable(courses: [], selectedSections: [
        for (final c in courses) makeSelectedSection(courseCode: c.courseCode, sectionId: 'L1', section: c.sections.first),
      ]);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: week)));
      await tester.pump();
      final home = editor(tester);
      Navigator.push(
        tester.element(find.byType(HomeScreen)),
        MaterialPageRoute<void>(builder: (_) => RegistrationScreen(editor: home.editor)),
      );
      await settle(tester);
      expect(find.text('Loading sections…'), findsNWidgets(3));
      expect(find.text('No backup found'), findsNothing);

      List<Offset> places(String label) => [
        for (var i = 0; i < 3; i++) tester.getCenter(find.text(label).at(i)),
      ];
      final [selected, full] = [places('Got it on ERP'), places('Full')];
      Future<void> holdsStill() async {
        for (var i = 0; i < 60; i++) {
          await tester.pump(const Duration(milliseconds: 5));
          expect(places('Got it on ERP'), selected, reason: 'frame $i');
          expect(places('Full'), full, reason: 'frame $i');
        }
      }

      home.editor.addCourses(courses);
      await holdsStill();
      expect(find.text('1 direct backup found'), findsNWidgets(3));

      // A mark works the backups out again. The last row, so the first two
      // still have both buttons.
      await tester.tap(find.text('Got it on ERP').last);
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 5));
        expect(places('Got it on ERP').take(2), selected.take(2), reason: 'frame $i');
      }
      expect(find.text('Tabulr won’t move this'), findsOneWidget);
      await settle(tester);
    });
  }

  testWidgets('only a guest is not offered to save a generated timetable as a new one', (tester) async {
    desktop(tester);
    final week = GeneratedTimetable(
      id: 'A. Any', pros: const [], cons: const [], hoursPerDay: const {},
      sections: <ConstraintSelectedSection>[],
    );
    await tester.pumpWidget(const MaterialApp(home: GeneratorScreen()));
    await settle(tester);
    // The test font is too wide for one of the generator's headings.
    tester.takeException();
    void use() => tester.widget<TimetableGeneratorWidget>(find.byType(TimetableGeneratorWidget)).onTimetableSelected(week);

    await AuthService().signInAsGuest();
    use();
    await tester.pumpAndSettle();
    expect(find.text('Save as new'), findsNothing);
    expect(find.textContaining('Guests have one timetable'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final user = _User();
    when(() => (AuthService().authForTest! as _Auth).currentUser).thenReturn(user);
    use();
    await tester.pumpAndSettle();
    expect(find.text('Save as new'), findsOneWidget);
  });

  testWidgets('editor and generator match compulsory semesters to campus offerings', (tester) async {
    desktop(tester);
    await AuthService().signInAsGuest();
    final branches = BranchStructureService();
    final db = FakeFirebaseFirestore();
    addTearDown(() {
      branches..clearCache()..firestoreForTest = null;
    });
    await tester.runAsync(() async {
      await db.doc('reference/branches/data/A7').set({
        'branch_code': 'A7',
        'cdcs': {
          '1-1': ['CS F111'], '1-2': ['MATH F112'],
          '2-1': ['CS F211'], '2-2': ['CS F212'],
        },
      });
      branches..clearCache()..firestoreForTest = db;
      await branches.getAvailableBranches();
    });

    void expectSemesters(List<String> expected) {
      final dropdown = tester.widgetList<AppDropdown<String>>(
        find.descendant(of: find.byType(AutoLoadCDCSelector), matching: find.byType(AppDropdown<String>)),
      ).singleWhere((field) => field.decoration?.hintText == 'Select semester');
      expect(dropdown.items.map((item) => item.value), expected);
    }

    final week = makeTimetable(courses: [makeCourse()], selectedSections: []);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: week)));
    await settle(tester);
    final dialog = editor(tester).autoLoadCDCs();
    await tester.pumpAndSettle();
    expectSemesters(['1-1', '2-1']);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await dialog;

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: TimetableGeneratorWidget(
      availableCourses: [makeCourse(courseCode: 'CS F212')],
      onTimetableSelected: (_) {},
    ))));
    await tester.pumpAndSettle();
    final add = find.text('Add my core courses');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expectSemesters(['1-2', '2-2']);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    // The unrestricted picker used for past grades must keep both terms.
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: AutoLoadCDCDialog())));
    await tester.pumpAndSettle();
    expectSemesters(['1-1', '1-2', '2-1', '2-2', '3-1', '3-2', '4-1', '4-2']);
  });

  testWidgets('versions combines healthy sync states and identifies the record to retry', (tester) async {
    usePreviewSurface(tester, const Size(2560, 1700));
    await tester.runAsync(loadPreviewFont);
    final sync = StudentPlanSync('user', 'student', database: FakeFirebaseFirestore(),
        isCurrent: () => true);
    addTearDown(sync.close);
    final week = DemoData.timetable.copyWith(name: 'Pilani loader');
    final store = StudentStore('test.', sync: sync, campus: week.campus.code);
    final journal = PlanJournal(store, week.id);
    final editor = _HistoryEditor();
    when(() => editor.currentTimetable).thenReturn(week);
    when(() => editor.saveStatus).thenReturn('Saved');
    when(() => editor.journal).thenReturn(journal);
    const key = ValueKey('versions-synced');
    await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
      home: PlanHistoryScreen(editor: editor),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Synced'), findsOneWidget);
    expect(find.text('Retry'), findsNothing);
    await capturePreview(tester, 'versions_synced', boundaryFinder: find.byKey(key));
    journal.syncedDraft!.state.value = PlanSyncState.offline;
    await tester.pumpAndSettle();
    expect(find.text('Drafts · Sync pending'), findsOneWidget);
    expect(find.text('Checkpoints · Synced'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
  });

  for (final narrow in [true, false]) {
    testWidgets('checkpoint preview and guide, phone $narrow', (tester) async {
      usePreviewSurface(tester, narrow ? const Size(780, 1688) : const Size(2560, 1700));
      await tester.runAsync(loadPreviewFont);
      await AuthService().signInAsGuest();
      final editor = TimetableEditorController(
        service: service,
        onUnsavedChanged: (_) {},
        onCourseAdded: (_) {},
        onError: fail,
      )..currentTimetable = DemoData.timetable;
      addTearDown(editor.dispose);
      const key = ValueKey('versions-preview');
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: PlanHistoryScreen(editor: editor),
      )));
      await tester.pumpAndSettle();
      expect(find.text('No versions yet'), findsOneWidget);
      final name = narrow ? 'versions_phone' : 'versions_desktop';
      await capturePreview(tester, '${name}_empty', boundaryFinder: find.byKey(key));
      await tester.tap(find.text('Save checkpoint'));
      await tester.pumpAndSettle();
      // Already filled in: an empty name used to save nothing, silently.
      await tester.tap(find.text('Keep'));
      await tester.pumpAndSettle();
      expect(find.text('Checkpoints (1)'), findsOneWidget);
      expect(find.text('Same as the open week'), findsOneWidget);
      // Left without saving, a class short and one switched.
      final open = DemoData.timetable;
      final before = [...open.selectedSections];
      await editor.journal.draft(open.copyWith(selectedSections: before.skip(1).toList()));
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: PlanHistoryScreen(key: const ValueKey('again'), editor: editor),
      )));
      await tester.pumpAndSettle();
      expect(find.text('Not saved (1)'), findsOneWidget);
      expect(find.text('Removes ${before.first.courseCode} ${before.first.sectionId}'), findsOneWidget);
      await capturePreview(tester, '${name}_rows', boundaryFinder: find.byKey(key));
      await tester.tap(find.text('View').first);
      await tester.pumpAndSettle();
      await capturePreview(tester, '${name}_view', boundaryFinder: find.byKey(key));
      if (narrow) {
        // It opens on today, which may not be a day the missing class is on.
        await tester.tap(dayTab(before.first.section.schedule.first.days.first));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('here in the open week'), findsWidgets);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      // Gone at once, and back with Undo.
      VoidCallback? undo;
      ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) => undo = onAction;
      await tester.tap(find.byTooltip('More for this version').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove draft'));
      await tester.pumpAndSettle();
      expect(find.text('Not saved (1)'), findsNothing);
      undo!();
      await tester.pumpAndSettle();
      expect(find.text('Not saved (1)'), findsOneWidget);

      final tells = find.text('Tell me about changes I didn’t save');
      await tester.ensureVisible(tells);
      await tester.tap(tells);
      await tester.pumpAndSettle();
      expect(await editor.journal.tellsOfDrafts(), isFalse);
      await editor.journal.tellOfDrafts(true);
      expect(tester.takeException(), isNull);
      await capturePreview(tester, name, boundaryFinder: find.byKey(key));
      await tester.tap(find.byTooltip('Page info'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Read the guide'));
      await tester.pumpAndSettle();
      expect(find.text(guideTopicAt('versions')!.lead), findsOneWidget);
    });

    testWidgets('registration opens directly from the editor and filters remaining sections, phone $narrow', (tester) async {
      usePreviewSurface(tester, narrow ? const Size(780, 1688) : const Size(2560, 1700));
      await tester.runAsync(loadPreviewFont);
      await AuthService().signInAsGuest();
      const key = ValueKey('registration-preview');
      final week = DemoData.timetable;
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: HomeScreen(timetable: week),
      )));
      await settle(tester);
      final name = narrow ? 'register_phone' : 'register_desktop';
      await capturePreview(tester, '${name}_entry', boundaryFinder: find.byKey(key));
      await tester.tap(find.text(narrow ? 'Register' : 'Registration'));
      await tester.pumpAndSettle();
      final firstCourse = find.byKey(const ValueKey('registration-course-CS F211'));
      expect(firstCourse, findsOneWidget);
      expect(find.descendant(of: firstCourse, matching: find.text('CS F211')), findsOneWidget);
      expect(find.descendant(of: firstCourse, matching: find.textContaining('Lecture')), findsOneWidget);
      expect(find.descendant(of: firstCourse, matching: find.textContaining('Lab')), findsOneWidget);
      expect(find.text('on ERP'), findsOneWidget);
      expect(find.textContaining(RegExp('registered', caseSensitive: false)), findsNothing);
      await tester.tap(find.text('Got it on ERP').first);
      await tester.pumpAndSettle();
      expect(find.text('1 / ${week.selectedSections.length}'), findsOneWidget);
      await capturePreview(tester, name, boundaryFinder: find.byKey(key));
      await tester.tap(find.textContaining('Remaining ('));
      await tester.pumpAndSettle();
      expect(find.descendant(of: firstCourse, matching: find.textContaining('Lecture')), findsNothing);
      expect(find.descendant(of: firstCourse, matching: find.textContaining('Lab')), findsOneWidget);
      expect(find.text('Tabulr won’t move this'), findsNothing);
      final backup = find.descendant(of: firstCourse,matching:find.text('Find backup'));
      expect(backup,findsOneWidget);
      await tester.ensureVisible(backup);
      await tester.tap(backup);
      await tester.pumpAndSettle();
      expect(find.text('Course code or name'), findsOneWidget);
      expect(find.text('End rehearsal'), findsNothing);
      expect(find.text('Use this week'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('library menus keep secondary and destructive actions out of the list, phone $narrow', (tester) async {
      usePreviewSurface(tester, narrow ? const Size(780, 1688) : const Size(2240, 1410));
      when(() => (AuthService().authForTest! as _Auth).authStateChanges())
          .thenAnswer((_) => const Stream<User?>.empty());
      await tester.runAsync(() async {
        await loadPreviewFont();
        await savedWithOldRoom();
      });
      const key = ValueKey('library');
      await tester.pumpWidget(RepaintBoundary(key: key, child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: const TimetablesScreen(),
      )));
      await settle(tester);
      expect(find.text('Clear all plans'), findsNothing);
      expect(find.text('Deleted plans & conflicts'), findsNothing);
      final name = narrow ? 'library_phone' : 'library_desktop';
      await capturePreview(tester, name, boundaryFinder: find.byKey(key));
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(find.text('Share code or link'), findsOneWidget);
      expect(find.text('Paste text'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More timetable actions'));
      await tester.pumpAndSettle();
      expect(find.text('Deleted plans & conflicts'), findsOneWidget);
      await capturePreview(tester, '${name}_menu', boundaryFinder: find.byKey(key));
      await tester.tap(find.text('Clear all plans'));
      await tester.pumpAndSettle();
      expect(find.text('Clear all timetables'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Plan'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _User extends Mock implements User {}

class _Picker extends FilePicker {
  _Picker(this.path);

  final String path;

  @override
  Future<FilePickerResult?> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    dynamic Function(FilePickerStatus)? onFileLoading,
    bool allowCompression = false,
    int compressionQuality = 0,
    bool allowMultiple = false,
    bool withData = false,
    bool withReadStream = false,
    bool lockParentWindow = false,
    bool readSequential = false,
  }) async => FilePickerResult([PlatformFile(name: 'timetable.tt', size: 1, path: path)]);
}

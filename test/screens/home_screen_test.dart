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
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_constraints.dart' show ConstraintSelectedSection, GeneratedTimetable;
import 'package:timetable_maker/screens/generator_screen.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/screens/timetable_editor_screen.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/export_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/campus_selector_widget.dart';
import 'package:timetable_maker/widgets/export_options_dialog.dart';
import 'package:timetable_maker/widgets/timetable_generator_widget.dart';

import '../helpers/fake_path_provider.dart';
import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}

void main() {
  final service = TimetableService();

  // Some services take FirebaseFirestore.instance as they are created.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  setUp(() async {
    installFakePathProvider('home_screen');
    SharedPreferences.setMockInitialValues({});
    ToastService.presenter = ({required message, required type, actionLabel, onAction}) {};
    final db = FakeFirebaseFirestore();
    for (final c in Campus.values) {
      await CampusService.metadataDocRef(db, c.code).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
      await CampusService.timetableRef(db, c.code).doc('CS_F211').set({
        'course_title': 'DSA',
        'sections': [makeSection().toJson()],
      });
    }
    CourseDataService()
      ..firestoreForTest = db
      ..isAdminForTest = false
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
    CourseDataService()
      ..firestoreForTest = null
      ..isAdminForTest = null;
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

  testWidgets('exports ask before they start, and stop when told to', (tester) async {
    desktop(tester);
    final said = <String>[];
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction}) => said.add(message);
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
    expect(find.text('Incomplete course selections'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await settle(tester);
    expect(find.byType(Dialog), findsNothing);

    await export('Export image (.png)');
    await tester.tap(find.text('Continue'));
    await settle(tester);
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

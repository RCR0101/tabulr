import 'dart:async';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// Comes with firebase_core; only its test mocks are used.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/mixins/timetable_editor_mixin.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/generator_screen.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';

import '../helpers/test_data.dart';

/// What editing and saving a timetable does, whatever the page around it.
void main() {
  late List<({String message, ToastType type, VoidCallback? action})> toasts;

  setUpAll(() async {
    registerFallbackValue(makeTimetable());
    // Some services take FirebaseFirestore.instance as they are created.
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthService().authForTest = _Auth();
    // Keeps the tour from opening over the page.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
    toasts = [];
    ToastService.presenter = ({required message, required type, actionLabel, onAction}) =>
        toasts.add((message: message, type: type, action: onAction));
  });
  tearDown(() {
    ToastService.presenter = null;
    AuthService().authForTest = null;
  });

  // A and B share a class hour, A and C an exam slot. BIG takes 23 units.
  final exam = makeExam(date: DateTime(2026, 3, 10), timeSlot: TimeSlot.MS1);
  List<Course> courses() => [
    makeCourse(courseCode: 'A F111', midSemExam: exam, sections: [
      makeSection(days: [DayOfWeek.M], hours: [1]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.M], hours: [2]),
    ]),
    makeCourse(courseCode: 'B F111', sections: [makeSection(days: [DayOfWeek.M], hours: [1])]),
    makeCourse(courseCode: 'C F111', midSemExam: exam, sections: [makeSection(days: [DayOfWeek.T], hours: [4])]),
    makeCourse(courseCode: 'BIG F111', lectureCredits: 23, practicalCredits: 0, sections: [makeSection(days: [DayOfWeek.F], hours: [6])]),
  ];

  Future<({TimetableEditorMixin editor, Timetable tt, _Service service, List<bool> dirty})> open(
    WidgetTester tester,
  ) async {
    final tt = makeTimetable(courses: courses(), selectedSections: []);
    final service = _Service();
    final dirty = <bool>[];
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(timetable: tt, timetableService: service, onUnsavedChangesChanged: dirty.add),
    ));
    final editor = tester.state(find.byType(HomeScreen)) as TimetableEditorMixin;
    return (editor: editor, tt: tt, service: service, dirty: dirty);
  }

  List<String> on(Timetable tt) => [for (final s in tt.selectedSections) '${s.courseCode} ${s.sectionId}'];

  testWidgets('adding, switching and removing a section, undone and redone in single steps', (tester) async {
    final e = await open(tester);
    var changes = 0;
    e.editor.selectionLink!.revision.addListener(() => changes++);

    e.editor.addSection('A F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(e.dirty, [true]);

    e.editor.addSection('A F111', 'L2');
    expect(on(e.tt), ['A F111 L2']);
    expect(e.editor.undoRedoService.undoDescription, 'Switch A F111 L1 to L2');

    e.editor.undo();
    expect(on(e.tt), ['A F111 L1']);
    e.editor.redo();
    expect(on(e.tt), ['A F111 L2']);

    e.editor.removeSection('A F111', 'L2');
    expect(on(e.tt), isEmpty);
    e.editor.undo();
    expect(on(e.tt), ['A F111 L2']);
    expect(changes, 6);
    await tester.pump();
  });

  testWidgets('a class clash is refused, and leaves nothing to undo', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('B F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.single.type, ToastType.error);
    expect(toasts.single.action, isNull);
    e.editor.undo();
    expect(on(e.tt), isEmpty);
    expect(e.editor.undoRedoService.canUndo, isFalse);

    // Allowed once the student says so, with a warning.
    e.editor.redo();
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, true), isTrue);
    e.editor.addSection('B F111', 'L1');
    expect(on(e.tt), ['A F111 L1', 'B F111 L1']);
    expect(toasts.last.type, ToastType.warning);
    // It can't be switched off with the clash still there.
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, false), isFalse);
    expect(e.editor.allowSectionClash, isTrue);
    e.editor.removeSection('B F111', 'L1');
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, false), isTrue);
    expect(e.editor.allowSectionClash, isFalse);
    await tester.pump();
  });

  testWidgets('an exam clash offers an override', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('C F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    toasts.single.action!();
    expect(on(e.tt), ['A F111 L1', 'C F111 L1']);
    expect(e.editor.undoRedoService.undoDescription, 'Add C F111 L1 (exam clash overridden)');
    expect(e.editor.allowExamClash, isTrue);
    await tester.pump();
  });

  testWidgets('a refused switch puts the old section back', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L2');
    e.editor.addSection('B F111', 'L1');
    e.editor.addSection('A F111', 'L1');
    expect(on(e.tt), unorderedEquals(['A F111 L2', 'B F111 L1']));
    await tester.pump();
  });

  testWidgets('the credit limit holds for adding and for swapping', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('BIG F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.single.message, contains('exceed the 25 units limit'));

    final big = makeSelectedSection(courseCode: 'BIG F111', section: courses().last.sections.single);
    expect(e.editor.sectionShuffle([...e.tt.selectedSections, big]), isFalse);
    expect(e.editor.sectionShuffle([big]), isTrue);
    expect(on(e.tt), ['BIG F111 L1']);
    e.editor.undo();
    expect(on(e.tt), ['A F111 L1']);

    e.editor.setBypassAllowed(TimetableBypass.creditLimit, true);
    e.editor.addSection('BIG F111', 'L1');
    expect(on(e.tt), ['A F111 L1', 'BIG F111 L1']);
    await tester.pump();
  });

  testWidgets('clearing asks first, and can be undone', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final cleared = e.editor.clearTimetable();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear All'));
    await tester.pumpAndSettle();
    await cleared;
    expect(on(e.tt), isEmpty);
    e.editor.undo();
    expect(on(e.tt), ['A F111 L1']);
    await tester.pump();
  });

  testWidgets('a save clears the unsaved mark, unless something changed meanwhile', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final first = e.editor.saveTimetable();
    expect(e.editor.isSaving, isTrue);
    expect(await e.editor.saveTimetable(), isFalse, reason: 'one save at a time');
    e.service.finish(TimetableSaveOutcome.synced);
    expect(await first, isTrue);
    expect(e.editor.hasUnsavedChanges, isFalse);
    expect(e.dirty.last, isFalse);

    e.editor.removeSection('A F111', 'L1');
    final second = e.editor.saveTimetable();
    e.editor.undo();
    e.service.finish(TimetableSaveOutcome.synced);
    expect(await second, isFalse);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(e.dirty.last, isTrue);
    expect(e.editor.isSaving, isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a save that only reached this device stays unsaved, and says so', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final save = e.editor.saveTimetable();
    e.service.finish(TimetableSaveOutcome.savedLocallyAfterCloudFailure);
    expect(await save, isTrue, reason: 'the work is kept, so leaving is safe');
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(toasts.last.message, contains('Saved on this device'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a clash override pressed after leaving does nothing', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('C F111', 'L1');
    await tester.pumpWidget(const SizedBox());
    toasts.single.action!();
    expect(on(e.tt), ['A F111 L1']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compulsory courses report what did not fit', (tester) async {
    final e = await open(tester);
    SelectedSection pick(String code) => makeSelectedSection(courseCode: code);
    e.editor.editor.addCompulsory([pick('A F111'), pick('B F111')]);
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.last.type, ToastType.warning);
    expect(toasts.last.message, startsWith("Added 1 compulsory course. Couldn't add B F111: "));
    e.editor.undo();
    expect(on(e.tt), isEmpty);

    // Nothing added leaves nothing to undo.
    e.editor.addSection('B F111', 'L1');
    e.editor.editor.addCompulsory([pick('A F111'), pick('B F111')]);
    expect(on(e.tt), ['B F111 L1']);
    expect(e.editor.undoRedoService.undoDescription, 'Add B F111 L1');
    await tester.pump();
  });

  testWidgets('compulsory courses counted in hours set an empty timetable to hours', (tester) async {
    final e = await open(tester);
    e.tt.availableCourses.add(Course(
      courseCode: 'H F111', courseTitle: 'H', lectureCredits: 0, practicalCredits: 0, totalCredits: 0,
      sections: [makeSection(days: [DayOfWeek.S])],
      variants: const [CourseVariant(comCode: 7, credits: 0, creditHours: 12)],
    ));
    final hours = [makeSelectedSection(courseCode: 'H F111')];
    e.editor.editor.addCompulsory(hours);
    expect((e.editor.creditBasis, e.tt.selectedSections.single.comCode), (CreditBasis.hours, 7));
    e.editor.undo();
    expect(e.editor.creditBasis, CreditBasis.units);

    e.editor.addSection('A F111', 'L1');
    e.editor.editor.addCompulsory(hours);
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.last.message, contains('H F111 is not offered in units'));
    await tester.pump();
  });

  testWidgets('a generated timetable keeps projects, and one toast says how it was saved', (tester) async {
    final e = await open(tester);
    final db = FakeFirebaseFirestore();
    CourseDataService().firestoreForTest = db;
    addTearDown(() => CourseDataService().firestoreForTest = null);
    e.tt.availableCourses.add(makeCourse(courseCode: 'P F266', sections: const []));
    e.editor.addSection('P F266', Section.unlistedId);
    e.editor.addSection('B F111', 'L1');

    Future<void> apply(TimetableSaveOutcome outcome) async {
      toasts.clear();
      final done = e.editor.openGenerator();
      await tester.pump();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop(GeneratorSelection(
        sections: [makeSelectedSection(courseCode: 'A F111')],
        mode: GeneratorApplyMode.applyToCurrent,
        suggestedName: '',
      ));
      await tester.pump(const Duration(seconds: 1));
      e.service.finish(outcome);
      await done;
    }

    await apply(TimetableSaveOutcome.savedLocallyAfterCloudFailure);
    expect(on(e.tt), ['A F111 L1', 'P F266 TBA']);
    expect(toasts.single.message, contains('will sync'));
    await apply(TimetableSaveOutcome.synced);
    expect(toasts.single.message, 'Timetable applied');
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('Ctrl+Z in a text box is left to the text box', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    await tester.pumpAndSettle();
    Future<void> undoKeys() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await tester.enterText(find.byType(TextField).first, 'biology');
    await undoKeys();
    expect(on(e.tt), ['A F111 L1']);
    Focus.of(tester.element(find.byType(Scaffold).first)).requestFocus();
    await tester.pump();
    await undoKeys();
    expect(on(e.tt), isEmpty);
  });

  testWidgets('a failed save keeps the changes and can be tried again', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final save = e.editor.saveTimetable();
    e.service.fail();
    expect(await save, isFalse);
    expect(e.editor.isSaving, isFalse);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(on(e.tt), ['A F111 L1']);
    await tester.pumpAndSettle();
  });
}

/// The real rules for adding and removing, with a save the test finishes.
class _Service extends Mock implements TimetableService {
  Completer<TimetableSaveOutcome>? _save;

  void finish(TimetableSaveOutcome outcome) => _save!.complete(outcome);
  void fail() => _save!.completeError(StateError('disk full'));

  @override
  Future<TimetableSaveOutcome> saveTimetable(Timetable timetable) => (_save = Completer()).future;

  @override
  AddSectionCheck addSectionWithoutSaving(
    String courseCode,
    String sectionId,
    Timetable timetable, {
    bool allowExamClash = false,
    bool allowSectionClash = false,
  }) => TimetableService().addSectionWithoutSaving(
    courseCode,
    sectionId,
    timetable,
    allowExamClash: allowExamClash,
    allowSectionClash: allowSectionClash,
  );

  @override
  void removeSectionWithoutSaving(String courseCode, String sectionId, Timetable timetable) =>
      TimetableService().removeSectionWithoutSaving(courseCode, sectionId, timetable);

  @override
  List<TimetableSlot> generateTimetableSlots(List<SelectedSection> selected, List<Course> courses, {Campus? campus}) =>
      TimetableService().generateTimetableSlots(selected, courses);

  @override
  List<String> getIncompleteSelectionWarnings(List<SelectedSection> selected, List<Course> courses) =>
      TimetableService().getIncompleteSelectionWarnings(selected, courses);
}

class _Auth extends Mock implements FirebaseAuth {}

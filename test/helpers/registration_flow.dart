import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/take_lite.dart';
import 'test_data.dart';

class _Guest extends Mock implements FirebaseAuth {}

typedef Measure =
    Future<void> Function(String name, Future<void> Function() action);

/// Exercise the real editor with a local catalogue, without credentials or
/// device storage. Shared by the device profile and the fast CI smoke test.
Future<void> registrationFlow(WidgetTester t, Measure measure) async {
  SharedPreferences.setMockInitialValues({});
  setupFirebaseCoreMocks();
  await Firebase.initializeApp();
  AuthService().authForTest = _Guest();
  addTearDown(() {
    AuthService().authForTest = null;
    CoursesMasterService().resetForTest();
    CommandPaletteActions.resetForTest();
  });
  await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  const title = 'Database Systems';
  CoursesMasterService().seedForTest([
    for (int i = 0; i < 2800; i++)
      CourseMasterEntry(
        courseCode: 'TEST F$i',
        title: 'Topics in Engineering $i',
        credits: 3,
        type: 'Normal',
      ),
    CourseMasterEntry(
      courseCode: 'CS F212',
      title: title,
      credits: 4,
      type: 'Normal',
    ),
  ]);
  final course = makeCourse(
    courseCode: 'CS F212',
    courseTitle: title,
    sections: [
      makeSection(),
      for (int i = 1; i <= 2; i++)
        makeSection(
          sectionId: 'P$i',
          type: SectionType.P,
          days: [DayOfWeek.T],
          hours: [i + 1],
        ),
    ],
  );
  final week = makeTimetable(
    courses: [course],
    selectedSections: [
      for (final s in course.sections.take(2))
        makeSelectedSection(
          courseCode: course.courseCode,
          sectionId: s.sectionId,
          section: s,
        ),
    ],
  );
  List<String> picks() =>
      week.selectedSections.map((s) => s.sectionId).toList();
  final original = picks();
  await t.pumpWidget(MaterialApp(home: HomeScreen(timetable: week)));
  await t.pumpAndSettle();
  final input = find.descendant(
    of: find.byType(CommandPalette),
    matching: find.byType(TextField),
  );
  Future<void> key(LogicalKeyboardKey k) async {
    // Profile builds strip the debug names used to infer physical keys.
    await t.sendKeyEvent(
      k,
      physicalKey:
          k == LogicalKeyboardKey.enter
              ? PhysicalKeyboardKey.enter
              : PhysicalKeyboardKey.escape,
    );
    await t.pumpAndSettle();
  }

  Future<void> open() async {
    await t.sendKeyDownEvent(
      LogicalKeyboardKey.controlLeft,
      physicalKey: PhysicalKeyboardKey.controlLeft,
    );
    await t.sendKeyEvent(
      LogicalKeyboardKey.keyK,
      physicalKey: PhysicalKeyboardKey.keyK,
    );
    await t.sendKeyUpEvent(
      LogicalKeyboardKey.controlLeft,
      physicalKey: PhysicalKeyboardKey.controlLeft,
    );
    await t.pumpAndSettle();
    expect(input, findsOneWidget);
  }

  Future<void> query(String value) async {
    await t.enterText(input, value);
    await t.pumpAndSettle(const Duration(milliseconds: 16));
  }

  await measure('palette', () async {
    await open();
    for (final value in [
      'd',
      'db',
      'dbm',
      'dbms',
      'dbms pyq',
      'databse systems',
      'csf212',
    ]) {
      await query(value);
      if (value == 'databse systems' || value == 'dbms' || value == 'csf212') {
        expect(find.text('CS F212 · $title'), findsOneWidget, reason: value);
      }
    }
  });
  await measure('repair', () async {
    await query('dbms p1 full');
    await key(LogicalKeyboardKey.enter);
    final apply = find.text('Use this week');
    expect(apply, findsOneWidget);
    expect(picks(), original);
    await key(LogicalKeyboardKey.escape);
    expect(find.text('dbms p1 full'), findsOneWidget);
    await key(LogicalKeyboardKey.enter);
    await t.ensureVisible(apply);
    await t.tap(apply);
    await t.pumpAndSettle();
    expect(picks(), ['L1', 'P2']);
    t.state<HomeScreenState>(find.byType(HomeScreen)).undo();
    await t.pumpAndSettle();
    expect(picks(), original);
  });
  await measure('registration', () async {
    await open();
    await query('registration mode');
    await key(LogicalKeyboardKey.enter);
    expect(find.text('Registration'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowDown, physicalKey: PhysicalKeyboardKey.arrowDown);
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.keyS, physicalKey: PhysicalKeyboardKey.keyS);
    await t.pumpAndSettle();
    expect(find.text('Tabulr won’t move this'), findsOneWidget);
    final compactUndo = find.byTooltip('Undo');
    final undo = compactUndo.evaluate().isNotEmpty ? compactUndo : find.text('Undo');
    await t.ensureVisible(undo);
    await t.tap(undo);
    await t.pumpAndSettle();
    expect(find.text('Tabulr won’t move this'), findsNothing);
    expect(picks(), original);
    final lock = find.text('Got it on ERP').first;
    await t.ensureVisible(lock);
    await t.tap(lock);
    await t.pumpAndSettle();
    final simulate = find.descendant(
      of: find.byKey(const ValueKey('CS F212 P1')),
      matching: find.textContaining(RegExp(r'^(What if full\?|Find backup)$')),
    );
    await t.ensureVisible(simulate);
    await t.tap(simulate);
    await t.pumpAndSettle();
    expect(find.textContaining('If CS F212 P1 filled up'), findsOneWidget);
    expect(find.text('Use this week'), findsNothing);
    expect(picks(), original);
    await t.pageBack();
    await t.pumpAndSettle();
  });
  await measure('take_lite', () async {
    await open();
    await query('take lite');
    await key(LogicalKeyboardKey.enter);
    expect(find.byType(TakeLite), findsOneWidget);
    final replay = find.byTooltip('Replay animation');
    if (!MediaQuery.disableAnimationsOf(t.element(find.byType(TakeLite)))) {
      await t.tap(replay);
      await t.pumpAndSettle();
    }
    final bunk = find.text('Bunk this class');
    await t.ensureVisible(bunk);
    await t.tap(bunk);
    await t.pumpAndSettle();
    expect(find.byType(TakeLite), findsNothing);
    expect(picks(), original);
  });
}

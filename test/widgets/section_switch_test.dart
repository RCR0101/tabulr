import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';

import '../helpers/test_data.dart';

class _Auth extends Mock implements FirebaseAuth {}

/// Switching a class in the editor: at once, whatever is locked, with a way
/// back. It only asks when something else would have to move.
void main() {
  late List<({String message, VoidCallback? undo})> said;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    said = [];
    ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) =>
        said.add((message: message, undo: actionLabel == 'Undo' ? onAction : null));
    addTearDown(() => ToastService.presenter = null);
    AuthService().authForTest = _Auth();
    addTearDown(() => AuthService().authForTest = null);
    await AuthService().signInAsGuest();
    // Or the welcome tour opens over the question, when this runs first.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  });

  Section at(String id, DayOfWeek day, int hour) => makeSection(sectionId: id, days: [day], hours: [hour]);
  final offered = [
    makeCourse(courseCode: 'A F111', sections: [at('L1', DayOfWeek.M, 2), at('L2', DayOfWeek.T, 3), at('L3', DayOfWeek.W, 4)]),
    makeCourse(courseCode: 'B F111', sections: [at('L1', DayOfWeek.W, 4), at('L2', DayOfWeek.Th, 5)]),
    makeCourse(courseCode: 'C F111', sections: [at('L1', DayOfWeek.T, 3)]),
  ];

  Future<({HomeScreenState editor, Timetable tt})> open(WidgetTester tester, List<String> codes, {Map<String, String> marks = const {}}) async {
    final tt = makeTimetable(courses: offered, selectedSections: [
      for (final c in offered)
        if (codes.contains(c.courseCode)) makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
    ]);
    final reg = Registration(tt);
    marks.forEach(reg.mark);
    await tester.runAsync(reg.save);
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt)));
    await tester.pumpAndSettle();
    said.clear();
    return (editor: tester.state<HomeScreenState>(find.byType(HomeScreen)), tt: tt);
  }

  List<String> on(Timetable tt) => [for (final s in tt.selectedSections) '${s.courseCode} ${s.sectionId}'];

  testWidgets('a switch that moves nothing else happens at once', (tester) async {
    final e = await open(tester, ['A F111', 'B F111']);
    await e.editor.weekTools.currentState!.swap('A F111', 'L1', 'L2');
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(on(e.tt), ['A F111 L2', 'B F111 L1']);
    expect(said.single.message, 'Switched to A F111 L2');
    said.single.undo!();
    await tester.pumpAndSettle();
    expect(on(e.tt), ['A F111 L1', 'B F111 L1']);
  });

  testWidgets('a locked class can be switched: it says so, and Undo locks it again', (tester) async {
    final e = await open(tester, ['A F111', 'B F111'], marks: {'A F111 L1': 'registered', 'A F111 L2': 'full'});
    await e.editor.weekTools.currentState!.swap('A F111', 'L1', 'L2');
    await tester.pumpAndSettle();
    expect(on(e.tt), contains('A F111 L2'));
    expect(said.last.message, 'You had marked A F111 L1 as got on ERP. L2 isn’t marked yet.');
    final tools = e.editor.weekTools.currentState!;
    expect(tools.registration!.locked, isEmpty);
    said.last.undo!();
    await tester.pumpAndSettle();
    expect(on(e.tt), contains('A F111 L1'));
    expect(tools.registration!.locked, {'A F111 L1'});

    e.editor.clearTimetable();
    await tester.pumpAndSettle();
    expect(said.last.message, 'You had marked A F111 L1 as got on ERP. It is off this timetable now.');
  });

  testWidgets('it asks when another class has to move, and not past a lock on that one', (tester) async {
    final e = await open(tester, ['A F111', 'B F111']);
    final asked = e.editor.weekTools.currentState!.swap('A F111', 'L1', 'L3');
    await tester.pumpAndSettle();
    expect(find.text('Move another class too?'), findsOneWidget);
    await tester.tap(find.text('Switch'));
    await tester.pumpAndSettle();
    await asked;
    expect(on(e.tt), ['A F111 L3', 'B F111 L2']);

    await tester.pumpWidget(const SizedBox());
    final locked = await open(tester, ['A F111', 'B F111'], marks: {'B F111 L1': 'registered'});
    await locked.editor.weekTools.currentState!.swap('A F111', 'L1', 'L3');
    await tester.pumpAndSettle();
    expect(on(locked.tt), ['A F111 L1', 'B F111 L1']);
    expect(said.single.message, 'L3 clashes with B F111 L1, and nothing else can move to fit it.');
  });
}

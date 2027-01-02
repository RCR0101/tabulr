import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/models/calendar_event.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/professor_service.dart';
import 'package:timetable_maker/widgets/calendar/add_event_dialog.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';

class _Professors extends Mock with ChangeNotifier implements ProfessorService {
  final loaded = Completer<void>();
  int loads = 0;

  @override
  List<Professor> cachedProfessors = [];
  @override
  bool get isLoading => loads > 0 && !loaded.isCompleted;
  @override
  String? error;
  @override
  Future<void> loadProfessors({bool forceRefresh = false}) {
    loads++;
    return loaded.future;
  }

  void arrive(List<Professor> professors) {
    cachedProfessors = professors;
    loaded.complete();
    notifyListeners();
  }
}

Widget _dialog(_Professors professors, {CalendarEvent? editing}) => MaterialApp(
  home: Scaffold(
    body: SingleChildScrollView(
      child: AddEventDialog(
        professorService: professors,
        initialDay: DayOfWeek.W,
        editing: editing,
        existingEvents: const <CalendarEvent>[],
      ),
    ),
  ),
);

void main() {
  test('an event takes up every hour it touches', () {
    int span(int h1, int m1, int h2, int m2) =>
        slotSpanFromTimes(TimeOfDay(hour: h1, minute: m1), TimeOfDay(hour: h2, minute: m2));
    expect(span(9, 0, 9, 50), 1);
    expect(span(9, 0, 10, 0), 1);
    expect(span(9, 30, 10, 30), 2);
    expect(span(14, 0, 15, 30), 2);
  });

  testWidgets('opens on the day it was asked for', (tester) async {
    final professors = _Professors();
    await tester.pumpWidget(_dialog(professors));
    expect(tester.takeException(), isNull);
    expect(find.text('Wednesday'), findsOneWidget);

    VoidCallback? add() => tester.widget<AppButton>(find.widgetWithText(AppButton, 'Add')).onTap;
    expect(add(), isNull);
    await tester.enterText(find.byKey(const ValueKey('title')), 'Gym');
    await tester.pump();
    expect(add(), isNotNull);

    // 363 reads: only for someone who wants a professor.
    expect(professors.loads, 0);
    await tester.tap(find.text('Meet a professor'));
    await tester.pumpAndSettle();
    expect(professors.loads, 1);
    expect(tester.takeException(), isNull);
    expect(add(), isNull); // the title is cleared for the professor's name
  });

  final asha = Professor(id: 'a', name: 'Asha Rao', chamber: 'D-207', schedule: const [], createdAt: DateTime(2027), updatedAt: DateTime(2027));

  testWidgets('a name typed while the faculty list loads is answered when it arrives', (tester) async {
    final professors = _Professors();
    await tester.pumpWidget(_dialog(professors));
    await tester.tap(find.text('Meet a professor'));
    await tester.pumpAndSettle();
    expect(find.text('Loading faculty…'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('professor')), 'asha');
    await tester.pump();
    expect(find.text('Asha Rao'), findsNothing);

    professors.arrive([asha]);
    await tester.pumpAndSettle();
    expect(find.text('Loading faculty…'), findsNothing);
    await tester.tap(find.text('Asha Rao'));
    await tester.pumpAndSettle();
    expect(find.text('Meeting with Asha Rao'), findsOneWidget);

    // A later refresh leaves the choice alone.
    professors.notifyListeners();
    await tester.pumpAndSettle();
    expect(find.text('Asha Rao'), findsOneWidget);
  });

  testWidgets('editing a meeting finds its professor once the list arrives', (tester) async {
    final professors = _Professors();
    await tester.pumpWidget(_dialog(
      professors,
      editing: CalendarEvent(
        id: 'e', title: 'Meeting with Asha Rao', day: DayOfWeek.W, hour: 3,
        type: 'prof_meeting', professorId: 'a', professorName: 'Asha Rao',
      ),
    ));
    await tester.pump();
    expect(professors.loads, 1);
    professors.arrive([asha]);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Asha Rao has no classes on Wednesday'), findsOneWidget);
  });

  testWidgets('says so when the faculty list cannot be loaded', (tester) async {
    final professors = _Professors()..error = 'No connection';
    await tester.pumpWidget(_dialog(professors));
    await tester.tap(find.text('Meet a professor'));
    professors.arrive([]);
    await tester.pumpAndSettle();
    expect(find.text('No connection'), findsOneWidget);
  });
}

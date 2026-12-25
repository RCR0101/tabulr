import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:timetable_maker/models/calendar_event.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/professor_service.dart';
import 'package:timetable_maker/widgets/calendar/add_event_dialog.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';

class _Professors extends Mock implements ProfessorService {}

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
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AddEventDialog(
          professorService: _Professors(),
          initialDay: DayOfWeek.W,
          existingEvents: const <CalendarEvent>[],
        ),
      ),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Wednesday'), findsOneWidget);

    VoidCallback? add() => tester.widget<AppButton>(find.widgetWithText(AppButton, 'Add')).onTap;
    expect(add(), isNull);
    await tester.enterText(find.byKey(const ValueKey('title')), 'Gym');
    await tester.pump();
    expect(add(), isNotNull);

    await tester.tap(find.text('Meet a professor'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(add(), isNull); // the title is cleared for the professor's name
  });
}

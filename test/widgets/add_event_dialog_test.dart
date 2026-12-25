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

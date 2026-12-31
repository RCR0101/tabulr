import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/exam_seating_service.dart';
import 'package:timetable_maker/screens/exam_seating_screen.dart';

/// Rooms belong to the ID they were looked up for. Editing the ID used to leave
/// the old rooms on screen under the new ID.
void main() {
  setUp(() {
    // Same keyboard-visibility stub the exam seating preview uses.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
          const EventChannel('flutter_keyboard_visibility'),
          MockStreamHandler.inline(onListen: (_, events) => events.success(0)),
        );
  });

  testWidgets('changing the ID clears the previous ID\'s rooms', (tester) async {
    tester.view.physicalSize = const Size(2400, 1500);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final exams = [
      ExamSeating(
        courseCode: 'CS F211',
        courseTitle: 'Data Structures and Algorithms',
        examDate: '09 March 27 - 09:30 AM to 11:00 AM',
        rooms: [
          ExamRoom(roomNo: 'C-101', idFrom: '2022A7PS0001H', idTo: '2022A7PS0999H'),
        ],
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      home: ExamSeatingScreen(
        initialExams: exams,
        initialSelectedCourses: exams,
        initialStudentId: '2022A7PS0042H',
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Find rooms'));
    await tester.pumpAndSettle();
    expect(find.textContaining('C-101'), findsWidgets);

    // Someone else types their ID: the first student's room must go.
    final idField = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == '2022A7PS0042H',
    );
    await tester.enterText(idField, '2023B5PS0007H');
    await tester.pumpAndSettle();
    expect(find.textContaining('C-101'), findsNothing);
    await tester.tap(find.text('Find rooms'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No room found for 2023B5PS0007H across 1 course.'), findsOneWidget);
  });
}

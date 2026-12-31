import 'package:timetable_maker/services/data/student_features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/exam_seating_screen.dart';
import 'package:timetable_maker/services/data/exam_seating_service.dart';

void main() {
  final exam = ExamSeating(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures and Algorithms',
    examDate: '09 March 27 - 09:30 AM to 11:00 AM',
    rooms: [ExamRoom(roomNo: 'C-101', idFrom: '2022A7PS0001H', idTo: '2022A7PS0999H')],
  );

  for (final size in [const Size(1200, 800), const Size(390, 844), const Size(360, 640)]) {
    testWidgets('exam dashboard works at ${size.width}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          home: ExamSeatingScreen(
            initialExams: [exam],
            initialSelectedCourses: [exam],
            initialStudentId: '2022A7PS0042H',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Find your seat'), findsOneWidget);
      expect(find.text('Your exam plan'), findsOneWidget);
      if (size.height > 640) expect(find.text('CS F211'), findsOneWidget);
      await tester.tap(find.text('Find rooms'));
      await tester.pumpAndSettle();

      expect(find.text('Room C-101'), findsOneWidget);
      expect(find.text('IDs 2022A7PS0001H to 2022A7PS0999H'), findsOneWidget);
      if (size.width < 600) {
        expect(tester.getBottomLeft(find.text('Room C-101')).dy, lessThan(size.height));
        await tester.tap(find.text('Edit courses or ID'));
        await tester.pumpAndSettle();
        expect(find.text('Find rooms'), findsOneWidget);
        await tester.tap(find.text('Find rooms'));
        await tester.pumpAndSettle();
      }
      final access = StudentFeatures.instance;
      addTearDown(() => access.apply(null));
      access.apply({'seating_goa_off': true});
      await tester.pumpAndSettle();
      expect(find.text('Room C-101'), findsOneWidget);
      access.apply({'seating_hyderabad_off': true});
      await tester.pumpAndSettle();
      expect(find.text('Room C-101'), findsNothing);
      expect(find.textContaining('official seating notice'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

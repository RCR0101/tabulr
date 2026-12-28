import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/registration.dart';
import '../helpers/test_data.dart';

void main() {
  test(
    'companion sends the checklist used by the browser, including live updates',
    () {
      final expected = jsonDecode(
        File('test/fixtures/registration_companion.json').readAsStringSync(),
      );
      final codes = ['MATH F112', 'CS F213'];
      final sections = [
        for (final (i, id) in ['P1', 'L2'].indexed)
          makeSection(
            sectionId: id,
            instructor: 'A. Kumar',
            days: [DayOfWeek.M, DayOfWeek.W],
            hours: [3 + i],
          ),
      ];
      final week = makeTimetable(
        name: 'Week A',
        courses: [
          for (final (i, code) in codes.indexed)
            makeCourse(
              courseCode: code,
              courseTitle: ['Mathematics', 'Programming'][i],
              sections: [sections[i]],
            ),
        ],
        selectedSections: [
          for (final (i, s) in sections.indexed)
            SelectedSection(
              courseCode: codes[i],
              section: s,
              sectionId: s.sectionId,
              comCode: 1234 + i,
            ),
        ],
      );
      final session = Registration(week);
      Map<String, dynamic> data({String? undo}) => session.companionData(
        busy: false,
        undo: undo,
        sync: 'Synced',
        theme: Map<String, String>.from(expected['theme']),
      );
      expect(data(), expected);
      session.apply(['+MATH F112 P1', '-CS F213 L2']);
      expect(data()['rows'][0]['state'], 'registered');
      expect(data()['rows'][1]['state'], 'full');
      expect(data(undo: 'CS F213 L2')['undo'], 'CS F213 L2');
      week.selectedSections.removeLast();
      expect(data(undo: 'CS F213 L2')['undo'], isNull);
    },
  );
}

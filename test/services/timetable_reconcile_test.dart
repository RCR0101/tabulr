import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';

import '../helpers/test_data.dart';

/// Throughout: `courses` is the "fresh catalogue" and `selectedSections` is
/// what the student had saved.
void main() {
  group('reconcileSelections', () {
    test('no changes when saved section matches the catalogue', () {
      final section = makeSection(sectionId: 'L1', room: 'F101');
      final tt = makeTimetable(
        courses: [makeCourse(sections: [section])],
        selectedSections: [
          makeSelectedSection(sectionId: 'L1', section: section),
        ],
      );

      final report = TimetableService.reconcileSelections(tt);

      expect(report.hasChanges, isFalse);
      expect(report.changes, isEmpty);
    });

    test('detects a room change and rewrites the embedded section in place', () {
      final saved = makeSection(sectionId: 'L1', room: 'F101');
      final fresh = makeSection(sectionId: 'L1', room: 'G201');
      final tt = makeTimetable(
        courses: [makeCourse(sections: [fresh])],
        selectedSections: [
          makeSelectedSection(sectionId: 'L1', section: saved),
        ],
      );

      final report = TimetableService.reconcileSelections(tt);

      expect(report.updatedCount, 1);
      expect(report.removedCount, 0);
      expect(report.changes.single.changedFields, ['Room']);
      // The selection now carries the corrected room.
      expect(tt.selectedSections.single.section.room, 'G201');
    });

    test('a corrected section stays registered under the same row', () {
      final tt = makeTimetable(
        courses: [makeCourse(sections: [makeSection(room: 'G201')])],
        selectedSections: [
          makeSelectedSection(section: makeSection(room: 'F101'))
              .withComCode(5123),
        ],
      );

      expect(TimetableService.reconcileSelections(tt).updatedCount, 1);
      expect(tt.selectedSections.single.comCode, 5123);
    });

    test('detects instructor and timing changes together', () {
      final saved = makeSection(
        sectionId: 'L1',
        instructor: 'Prof A',
        days: [DayOfWeek.M],
        hours: [1],
      );
      final fresh = makeSection(
        sectionId: 'L1',
        instructor: 'Prof B',
        days: [DayOfWeek.T],
        hours: [3],
      );
      final tt = makeTimetable(
        courses: [makeCourse(sections: [fresh])],
        selectedSections: [
          makeSelectedSection(sectionId: 'L1', section: saved),
        ],
      );

      final report = TimetableService.reconcileSelections(tt);

      expect(report.changes.single.changedFields,
          containsAll(['Instructor', 'Timing']));
    });

    test('timing compare is order-insensitive across schedule entries', () {
      final saved = Section(
        sectionId: 'L1',
        type: SectionType.L,
        instructor: 'Prof A',
        room: 'F101',
        schedule: [
          ScheduleEntry(days: [DayOfWeek.M], hours: [1]),
          ScheduleEntry(days: [DayOfWeek.W], hours: [2]),
        ],
      );
      // Same (day, hour) slots, expressed as one merged entry in a new order.
      final fresh = Section(
        sectionId: 'L1',
        type: SectionType.L,
        instructor: 'Prof A',
        room: 'F101',
        schedule: [
          ScheduleEntry(days: [DayOfWeek.W], hours: [2]),
          ScheduleEntry(days: [DayOfWeek.M], hours: [1]),
        ],
      );
      final tt = makeTimetable(
        courses: [makeCourse(sections: [fresh])],
        selectedSections: [
          makeSelectedSection(sectionId: 'L1', section: saved),
        ],
      );

      expect(TimetableService.reconcileSelections(tt).hasChanges, isFalse);
    });

    test('flags a removed section but keeps the selection', () {
      final saved = makeSection(sectionId: 'L1');
      // Catalogue now only offers L2 for this course.
      final tt = makeTimetable(
        courses: [
          makeCourse(sections: [makeSection(sectionId: 'L2')]),
        ],
        selectedSections: [
          makeSelectedSection(sectionId: 'L1', section: saved),
        ],
      );

      final report = TimetableService.reconcileSelections(tt);

      expect(report.removedCount, 1);
      expect(report.changes.single.isRemoved, isTrue);
      // The course still runs, so the student picks another section.
      expect(tt.selectedSections, hasLength(1));
    });

    Timetable oneGone() => makeTimetable(
      courses: [
        makeCourse(
          courseCode: 'MATH F111',
          sections: [makeSection(sectionId: 'L1')],
        ),
      ],
      selectedSections: [
        makeSelectedSection(
          courseCode: 'MATH F111',
          sectionId: 'L1',
          section: makeSection(sectionId: 'L1'),
        ),
        makeSelectedSection(courseCode: 'CS F111', sectionId: 'L1'),
        makeSelectedSection(courseCode: 'CS F111', sectionId: 'T1'),
      ],
    );

    test('takes a course that is not offered off the timetable', () {
      final tt = oneGone();
      final report = TimetableService.reconcileSelections(tt);
      expect(report.droppedCourses, {'CS F111'});
      expect(report.changes, hasLength(2));
      expect(tt.selectedSections.single.courseCode, 'MATH F111');
    });

    test('drops nothing until the current term is known', () {
      final tt = oneGone();
      final report =
          TimetableService.reconcileSelections(tt, dropMissing: false);
      expect(report.droppedCourses, isEmpty);
      expect(report.removedCount, 2);
      expect(tt.selectedSections, hasLength(3));
    });

    test('never empties a timetable that shares no course with the catalogue', () {
      final tt = makeTimetable(
        courses: [makeCourse(courseCode: 'MATH F111')],
        selectedSections: [
          makeSelectedSection(courseCode: 'CS F111', sectionId: 'L1'),
        ],
      );

      final report = TimetableService.reconcileSelections(tt);

      expect(report.removedCount, 1);
      expect(report.changes.single.courseCode, 'CS F111');
      expect(report.droppedCourses, isEmpty);
      expect(tt.selectedSections, hasLength(1));
    });
  });
}

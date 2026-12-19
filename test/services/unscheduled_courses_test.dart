import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/utils/course_utils.dart';

import '../helpers/test_data.dart';

/// Projects are listed with no sections, and are added without one.
void main() {
  Course project(int i) => makeCourse(
        courseCode: 'CS F26$i',
        courseTitle: 'STUDY PROJECT',
        sections: const [],
      );
  final projects = [for (var i = 0; i < 4; i++) project(i)];
  final lecture = makeCourse(courseCode: 'MATH F211');

  test('projects are listed by default, other section-less courses are not', () {
    final idle = makeCourse(courseCode: 'CS F300', courseTitle: 'Projective Geometry', sections: const []);
    expect(CourseUtils.filterOutSectionless([projects[0], idle, lecture]), [projects[0], lecture]);
  });

  test('three can be added, a fourth is refused, and classes still fit', () {
    final all = [...projects, lecture];
    final tt = makeTimetable(courses: all, selectedSections: []);
    AddSectionCheck add(Course c) {
      final pick = makeSelectedSection(
        courseCode: c.courseCode,
        sectionId: c.addableSections.first.sectionId,
        section: c.addableSections.first,
      );
      final check = ClashDetector.evaluateAdd(pick, tt.selectedSections, all);
      if (check.isAllowed) tt.selectedSections.add(pick);
      return check;
    }

    for (final p in projects.take(3)) {
      expect(add(p).isAllowed, isTrue);
    }
    final fourth = add(projects[3]);
    expect(fourth.blockedBy, AddBlockReason.tooManyUnscheduled);
    expect(fourth.message, contains('up to 3'));
    expect(add(lecture).isAllowed, isTrue);
    expect(tt.selectedSections.length, 4);
    expect(ClashDetector.detectClashes(tt.selectedSections, all), isEmpty);
  });

  test('reopening a saved timetable does not report the project as removed', () {
    final tt = makeTimetable(courses: [projects[0]], selectedSections: [
      makeSelectedSection(courseCode: projects[0].courseCode, sectionId: Section.unlistedId, section: Section.unlisted()),
    ]);
    expect(TimetableService.reconcileSelections(tt).hasChanges, isFalse);
  });
}

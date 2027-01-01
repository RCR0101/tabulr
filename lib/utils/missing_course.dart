import 'package:flutter/foundation.dart' show VoidCallback;

import '../models/course.dart';
import '../models/elective_pool.dart';
import '../services/data/courses_master_service.dart';
import 'course_filters.dart';
import 'course_utils.dart';

/// Why the course browser came up empty, in words, and what would help.
typedef NoCourses = ({String title, String detail, bool filtersHide, bool sectionlessHide, CreditBasis? countIn});

/// [everyCourse] is the whole catalogue, running this semester or not.
NoCourses explainNoCourses({
  required String query,
  required CourseFilters filters,
  required List<Course> running,
  required CreditBasis basis,
  required ElectivePools pools,
  required Iterable<Course> everyCourse,
  bool Function(Course)? fits,
}) {
  final typed = CourseUtils.searchCourses(running, query);
  String some(List<Course> found) => found.length == 1
      ? '${found.single.courseCode} ${found.single.courseTitle}'
      : '${found.length} courses';
  NoCourses because(String title, String detail, {bool filters = false, bool sectionless = false, CreditBasis? countIn}) =>
      (title: title, detail: detail, filtersHide: filters, sectionlessHide: sectionless, countIn: countIn);

  if (typed.isEmpty) {
    final elsewhere = CourseUtils.searchCourses(everyCourse.toList(), query);
    if (query.trim().isEmpty || elsewhere.isEmpty) {
      return because('No courses found', 'Check the spelling, or search by code.');
    }
    return because(
      'Not running this semester',
      elsewhere.length == 1
          ? '${some(elsewhere)} is a course, but it has no classes now.'
          : '${elsewhere.length} courses match, but none has classes now.',
    );
  }
  final shown = filters.apply(running, query, pools, fits: fits);
  if (shown.isEmpty) {
    return because('Hidden by your filters', '${some(typed)} would match without them.', filters: true);
  }
  final counted = [for (final c in shown) if (c.offersBasis(basis)) c];
  if (counted.isEmpty) {
    final other = basis == CreditBasis.units ? CreditBasis.hours : CreditBasis.units;
    return because(
      'Counted in ${other.label}',
      '${some(shown)} can only join a timetable counted in ${other.label}. This one is in ${basis.label}.',
      countIn: other,
    );
  }
  return because('No sections listed yet', '${some(counted)} has no class times this semester.', sectionless: true);
}

/// [explainNoCourses] with the button that helps, for the course browser.
typedef WhenNoCourses = ({String title, String detail, String? action, VoidCallback? onAction});

WhenNoCourses whenNoCourses({
  required String query,
  required CourseFilters filters,
  required List<Course> running,
  required CreditBasis basis,
  required ElectivePools pools,
  bool Function(Course)? fits,
  void Function(CourseFilters filters)? show,

  /// Counts the timetable the other way. Null when courses on it forbid that.
  void Function(CreditBasis basis)? count,
}) {
  final why = explainNoCourses(
    query: query,
    filters: filters,
    running: running,
    basis: basis,
    pools: pools,
    fits: fits,
    everyCourse: [
      for (final e in CoursesMasterService().allCourses)
        Course(
          courseCode: e.courseCode,
          courseTitle: e.title,
          lectureCredits: 0,
          practicalCredits: 0,
          totalCredits: 0,
          sections: const [],
        ),
    ],
  );
  final counts = count != null && why.countIn != null;
  return (
    title: why.title,
    detail: why.detail,
    action: show != null && why.filtersHide ? 'Clear filters' : show != null && why.sectionlessHide ? 'Show it anyway' : counts ? 'Count in ${why.countIn!.label}' : null,
    onAction: show != null && why.filtersHide
        ? () => show(const CourseFilters())
        : show != null && why.sectionlessHide
        ? () => show(filters.copyWith(includeSectionless: true))
        : counts
        ? () => count(why.countIn!)
        : null,
  );
}

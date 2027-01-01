import 'course_search.dart';
import 'name_utils.dart';
import '../models/course.dart';

/// Units as an int when whole, so 3.0 shows as "3" and Firestore keeps its ints.
num wholeOrDecimal(num v) => v == v.roundToDouble() ? v.toInt() : v;

/// A CGPA or SGPA to two places. 0 means nothing is graded yet, as an E is 2.
String gradeAverage(double v) => v > 0 ? v.toStringAsFixed(2) : '—';

class CourseUtils {
  /// The first name in capitals, which is how the booklet marks who runs the
  /// course, or else the first name. Empty when nobody is named yet.
  static String getInstructorInCharge(Course course) {
    final names = [
      for (final section in course.sections)
        for (final name in section.listedInstructor.split(',').map((n) => n.trim()))
          if (name.isNotEmpty && !isPlaceholderName(name)) name,
    ];
    return titleCaseName(
      names.where((n) => n == n.toUpperCase()).firstOrNull ??
          names.firstOrNull ??
          '',
    );
  }

  /// As [courseMatches], instructors included, or the nearest spellings when
  /// that finds nothing. Code matches come first because callers cap the list.
  static List<Course> searchCourses(List<Course> courses, String query) {
    if (query.trim().isEmpty) return courses;
    final flatQuery = searchTerms(query).join();
    final hits = <({int rank, int order, Course course})>[];
    for (final (i, course) in courses.indexed) {
      if (!courseMatches(
        course.courseCode,
        course.courseTitle,
        query,
        also: () => course.sections.map((s) => s.instructor).join(' '),
      )) {
        continue;
      }
      final flatCode = course.courseCode.toLowerCase().replaceAll(' ', '');
      hits.add((
        rank: flatCode == flatQuery
            ? 0
            : flatCode.startsWith(flatQuery)
                ? 1
                : 2,
        order: i,
        course: course,
      ));
    }
    if (hits.isEmpty) {
      return [
        for (final c in courses)
          if (courseNearlyMatches(c.courseCode, c.courseTitle, query)) c,
      ];
    }

    // List.sort isn't stable, so `order` carries the caller's ordering
    // (alphabetical by code) through as the tie-break within a rank.
    hits.sort((a, b) =>
        a.rank != b.rank ? a.rank.compareTo(b.rank) : a.order.compareTo(b.order));
    return [for (final h in hits) h.course];
  }

  /// Drops courses with no sections, keeping projects, which never have any.
  static List<Course> filterOutSectionless(List<Course> courses) =>
      courses.where((c) => c.sections.isNotEmpty || c.isProject).toList();
}

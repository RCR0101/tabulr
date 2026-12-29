import '../constants/course_nicknames.dart';
import 'name_utils.dart';
import '../models/course.dart';
import '../models/elective_pool.dart';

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
        for (final name in section.instructor.split(',').map((n) => n.trim()))
          if (name.isNotEmpty && !isPlaceholderName(name)) name,
    ];
    return names.where((n) => n == n.toUpperCase()).firstOrNull ??
        names.firstOrNull ??
        '';
  }

  /// Matches each word separately, so "programming computer" finds "Computer
  /// Programming". Code matches come first because callers cap the list.
  static List<Course> searchCourses(List<Course> courses, String query) {
    final terms = query
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    if (terms.isEmpty) return courses;

    final flatQuery = terms.join();
    // "ml" and "dsa": what students call them.
    final nicknamed = courseNicknames[terms.join(' ')];
    final hits = <({int rank, int order, Course course})>[];

    for (var i = 0; i < courses.length; i++) {
      final course = courses[i];
      final code = course.courseCode.toLowerCase();
      // Includes the code without its space, so "csf111" matches. Instructors
      // are only checked when needed.
      final flatCode = code.replaceAll(' ', '');
      final title = course.courseTitle.toLowerCase();
      final quickHaystack = '$code $flatCode $title';
      if (!terms.every(quickHaystack.contains) &&
          !(nicknamed?.containsKey(course.courseCode) ?? false)) {
        final fullHaystack =
            '$quickHaystack ${course.sections.map((s) => s.instructor.toLowerCase()).join(' ')}';
        if (!terms.every(fullHaystack.contains)) continue;
      }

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

    // List.sort isn't stable, so `order` carries the caller's ordering
    // (alphabetical by code) through as the tie-break within a rank.
    hits.sort((a, b) =>
        a.rank != b.rank ? a.rank.compareTo(b.rank) : a.order.compareTo(b.order));
    return [for (final h in hits) h.course];
  }

  static List<Course> filterByInstructor(List<Course> courses, String instructorName) {
    if (instructorName.isEmpty) return courses;
    
    final lowercaseInstructor = instructorName.toLowerCase();
    
    return courses.where((course) {
      return course.sections.any((section) =>
          section.instructor.toLowerCase().contains(lowercaseInstructor));
    }).toList();
  }

  static List<Course> filterByCourseCode(List<Course> courses, String courseCode) {
    if (courseCode.isEmpty) return courses;
    
    final lowercaseCourseCode = courseCode.toLowerCase();
    
    return courses.where((course) {
      return course.courseCode.toLowerCase().contains(lowercaseCourseCode);
    }).toList();
  }

  static List<Course> filterByExamDate(List<Course> courses, DateTime? examDate, bool isMidSem) {
    if (examDate == null) return courses;
    
    return courses.where((course) {
      final exam = isMidSem ? course.midSemExam : course.endSemExam;
      if (exam == null) return false;
      
      return exam.date.day == examDate.day &&
             exam.date.month == examDate.month &&
             exam.date.year == examDate.year;
    }).toList();
  }

  static List<Course> filterByCredits(List<Course> courses, int? minCredits, int? maxCredits) {
    return courses.where((course) {
      // The course's own number: a credit-hours course has no units.
      final amount = course.variants.first.amount;
      if (minCredits != null && amount < minCredits) return false;
      if (maxCredits != null && amount > maxCredits) return false;
      return true;
    }).toList();
  }

  static List<Course> filterByDays(List<Course> courses, List<DayOfWeek> selectedDays) {
    if (selectedDays.isEmpty) return courses;

    return courses.where((course) {
      return course.sections.any((section) =>
          section.schedule.any((scheduleEntry) =>
              scheduleEntry.days.any((day) => selectedDays.contains(day))));
    }).toList();
  }

  static List<Course> filterByHours(List<Course> courses, List<int> selectedHours) {
    if (selectedHours.isEmpty) return courses;

    return courses.where((course) {
      return course.sections.any((section) =>
          section.schedule.any((scheduleEntry) =>
              scheduleEntry.hours.any((hour) => selectedHours.contains(hour))));
    }).toList();
  }

  /// Drops courses with no sections, keeping projects, which never have any.
  static List<Course> filterOutSectionless(List<Course> courses) =>
      courses.where((c) => c.sections.isNotEmpty || c.isProject).toList();
}

/// What is chosen in the course browser's filters. Anything left alone lets
/// every course through.
class CourseFilters {
  const CourseFilters({
    this.courseCode = '',
    this.instructor = '',
    this.minCredits,
    this.maxCredits,
    this.days = const [],
    this.hours = const [],
    this.midSemDate,
    this.endSemDate,
    this.electivePools = const {},
    this.includeSectionless = false,
  });

  final String courseCode;
  final String instructor;
  final int? minCredits;
  final int? maxCredits;
  final List<DayOfWeek> days;
  final List<int> hours;
  final DateTime? midSemDate;
  final DateTime? endSemDate;
  final Set<ElectivePool> electivePools;

  /// Not used by [apply]: the course list drops those itself.
  final bool includeSectionless;

  /// [pools] is empty when they never loaded, and then sorts nothing out.
  List<Course> apply(List<Course> courses, String query, ElectivePools pools) {
    var found = CourseUtils.searchCourses(courses, query);
    found = CourseUtils.filterByCourseCode(found, courseCode);
    found = CourseUtils.filterByInstructor(found, instructor);
    found = CourseUtils.filterByCredits(found, minCredits, maxCredits);
    found = CourseUtils.filterByDays(found, days);
    found = CourseUtils.filterByHours(found, hours);
    found = CourseUtils.filterByExamDate(found, midSemDate, true);
    found = CourseUtils.filterByExamDate(found, endSemDate, false);
    return pools.isEmpty
        ? found
        : [
          for (final c in found)
            if (pools.matchesAny(electivePools, c.courseCode)) c,
        ];
  }
}

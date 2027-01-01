import '../models/course.dart';
import '../models/elective_pool.dart';
import '../services/core/week_options.dart';
import 'course_utils.dart';

/// What is chosen in the course browser's filters. Anything left alone lets
/// every course through.
class CourseFilters {
  const CourseFilters({
    this.fitsWeek = false,
    this.closedHours = const {},
    this.units = const {},
    this.midSemDate,
    this.endSemDate,
    this.electivePools = const {},
    this.includeSectionless = true,
  });

  /// Only what can be added to the timetable as it is, exams included.
  final bool fitsWeek;

  /// Hours the student doesn't want a class in.
  final Set<(DayOfWeek, int)> closedHours;

  /// Units, or hours for a course that is counted in them.
  final Set<double> units;
  final DateTime? midSemDate;
  final DateTime? endSemDate;
  final Set<ElectivePool> electivePools;

  /// Not used by [apply]: the course list drops those itself.
  final bool includeSectionless;

  CourseFilters copyWith({
    bool? fitsWeek,
    Set<(DayOfWeek, int)>? closedHours,
    Set<double>? units,
    DateTime? Function()? midSemDate,
    DateTime? Function()? endSemDate,
    Set<ElectivePool>? electivePools,
    bool? includeSectionless,
  }) => CourseFilters(
    fitsWeek: fitsWeek ?? this.fitsWeek,
    closedHours: closedHours ?? this.closedHours,
    units: units ?? this.units,
    midSemDate: midSemDate == null ? this.midSemDate : midSemDate(),
    endSemDate: endSemDate == null ? this.endSemDate : endSemDate(),
    electivePools: electivePools ?? this.electivePools,
    includeSectionless: includeSectionless ?? this.includeSectionless,
  );

  /// How many of them are set.
  int get count => [
    fitsWeek,
    closedHours.isNotEmpty,
    units.isNotEmpty,
    midSemDate != null,
    endSemDate != null,
    electivePools.isNotEmpty,
    !includeSectionless,
  ].where((on) => on).length;

  static double amountOf(Course course) => course.variants.first.amount.toDouble();

  /// Whether [course] can be taken without a class in [closedHours]: a lecture,
  /// a tutorial and a lab, where it has them, each with a section clear of them.
  /// One with no class times at all can't be told, so it isn't.
  bool isClearOfClosed(Course course) {
    if (course.isUnscheduled) return false;
    bool clear(Section s) => !WeekShape.slotsOf(s).any(closedHours.contains);
    return {for (final s in course.sections) s.type}.every(
      (type) => course.sections.any((s) => s.type == type && clear(s)),
    );
  }

  static bool _on(DateTime day, ExamSchedule? exam) =>
      exam != null &&
      exam.date.year == day.year &&
      exam.date.month == day.month &&
      exam.date.day == day.day;

  /// [pools] is empty when they never loaded, and then sorts nothing out.
  /// [fits] answers [fitsWeek].
  List<Course> apply(
    List<Course> courses,
    String query,
    ElectivePools pools, {
    bool Function(Course)? fits,
  }) => [
    for (final c in CourseUtils.searchCourses(courses, query))
      if ((units.isEmpty || units.contains(amountOf(c))) &&
          (closedHours.isEmpty || isClearOfClosed(c)) &&
          (midSemDate == null || _on(midSemDate!, c.midSemExam)) &&
          (endSemDate == null || _on(endSemDate!, c.endSemExam)) &&
          (pools.isEmpty || pools.matchesAny(electivePools, c.courseCode)) &&
          (!fitsWeek || fits == null || fits(c)))
        c,
  ];
}

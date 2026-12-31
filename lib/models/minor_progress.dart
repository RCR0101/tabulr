import 'dart:math' show max;

import 'academic_record.dart';
import 'minor_programme.dart';

/// How far along one group of a minor is, such as "2 of 3 core done".
class MinorGroupProgress {
  const MinorGroupProgress({
    required this.name,
    required this.required,
    required this.cleared,
    required this.listed,
  });

  final String name;

  /// Null when the Bulletin gives no minimum for this group on its own.
  final int? required;
  final int cleared;
  final int listed;

  /// Null when [required] is unknown — "can't tell", not "no".
  bool? get isSatisfied => required == null ? null : cleared >= required!;

  /// Places still reserved for this group in the overall course count.
  int get remaining => max(0, (required ?? 0) - cleared);
}

/// How far a student is through one minor, measured against their CGPA record.
class MinorProgress {
  /// Courses of this minor cleared with a letter grade other than E.
  final List<MinorCourse> cleared;

  /// Courses attempted but not cleared (grade E). Kept apart from [cleared]
  /// because they still need repeating.
  final List<MinorCourse> failed;

  /// Those of [cleared] the student's degree already makes compulsory. Only
  /// some of them count: see [uncounted].
  final List<MinorCourse> compulsory;

  /// Cleared, but over the Bulletin's limit on [compulsory] courses.
  final List<MinorCourse> uncounted;

  /// Units the minor asks for, or null if the Bulletin gives none.
  final int? requiredUnits;

  /// Units from the courses that count. Courses with no unit count in the
  /// Bulletin contribute nothing, so this can understate — see
  /// [unitsAreComplete].
  final int clearedUnits;

  /// False when any cleared course had no unit count to add up, meaning
  /// [clearedUnits] is a floor rather than an exact figure.
  final bool unitsAreComplete;

  /// CGPA across the cleared courses — the figure clause 5.02(iv) puts a 4.50
  /// floor on. Null when nothing is graded yet.
  final double? cgpaInMinor;

  /// Courses the minor needs, per the Bulletin. Falls back to the count of
  /// listed courses when the Bulletin gives no explicit minimum.
  final int requiredCourses;

  /// Per-group breakdown, in the minor's own group order.
  final List<MinorGroupProgress> groups;

  const MinorProgress({
    required this.cleared,
    required this.failed,
    required this.clearedUnits,
    required this.unitsAreComplete,
    required this.cgpaInMinor,
    required this.requiredCourses,
    this.groups = const [],
    this.compulsory = const [],
    this.uncounted = const [],
    this.requiredUnits,
  });

  static const MinorProgress none = MinorProgress(
    cleared: [],
    failed: [],
    clearedUnits: 0,
    unitsAreComplete: true,
    cgpaInMinor: null,
    requiredCourses: 0,
  );

  /// The BITS-wide minimum for a minor (clause 5.02(iv)).
  static const double minimumCgpa = 4.5;

  /// How much of a minor can come from the degree's compulsory courses
  /// (Bulletin Part IV, "Overlap in requirements").
  static const int maxCompulsoryCourses = 2;
  static const int maxCompulsoryUnits = 6;

  int get clearedCount => cleared.length;

  bool get hasStarted => cleared.isNotEmpty || failed.isNotEmpty;

  /// Whether another compulsory course of the degree would no longer count.
  bool get compulsoryLimitReached =>
      uncounted.isNotEmpty ||
      compulsory.length - uncounted.length >= maxCompulsoryCourses;

  int get _eligible => clearedCount - uncounted.length;
  int get _reserved =>
      groups.fold<int>(0, (sum, group) => sum + group.remaining);

  /// Courses still to take. Extra electives can fill free choices, but cannot
  /// replace missing core courses or any other group's minimum.
  int get coursesLeft => max(max(0, requiredCourses - _eligible), _reserved);

  /// Of [coursesLeft], those not owed to one group, so any course here will do.
  int get choicesLeft => coursesLeft - _reserved;

  int get countedCourses => max(0, requiredCourses - coursesLeft);

  /// Units still missing once every course is done, as light courses can leave.
  int get unitsLeft =>
      unitsAreComplete ? max(0, (requiredUnits ?? 0) - clearedUnits) : 0;

  double get fraction {
    if (requiredCourses <= 0) return 0;
    return countedCourses / requiredCourses;
  }

  bool get meetsCourseCount =>
      requiredCourses > 0 && _eligible >= requiredCourses;

  /// Every group with a stated minimum is satisfied. Clearing enough courses
  /// overall is not the same thing — the core ones are not optional.
  bool get meetsGroups =>
      groups.every((g) => g.isSatisfied ?? true);

  /// The coursework is done: enough courses and units overall, and none of them
  /// standing in for a core course it cannot replace.
  bool get meetsCoursework =>
      meetsCourseCount && meetsGroups && unitsLeft == 0;

  /// Null when nothing is graded yet — "unknown", not "below".
  bool? get meetsCgpa =>
      cgpaInMinor == null ? null : cgpaInMinor! >= minimumCgpa;

  /// [degreeCodes] are the courses the student's degree makes compulsory,
  /// normalized. Without them every cleared course counts.
  static MinorProgress of(
    MinorProgramme minor,
    AcademicRecord record, {
    Set<String> degreeCodes = const {},
  }) {
    if (record.isEmpty) return none;

    final cleared = <MinorCourse>[];
    final failed = <MinorCourse>[];
    // What the student took, which may be an alternative to the listed code.
    final clearedCodes = <String>[];
    final groups = <MinorGroupProgress>[];
    final compulsory = <MinorCourse>[];
    final unitsOf = <MinorCourse, int?>{};

    for (final group in minor.groups) {
      var clearedHere = 0;
      for (final course in group.courses) {
        final passed = course.codes.where(record.hasPassed).toList();
        if (passed.isNotEmpty) {
          cleared.add(course);
          clearedCodes.add(passed.first);
          clearedHere++;
          unitsOf[course] = _unitsTaken(course, passed.first, record);
          if (passed.any(
            (c) => degreeCodes.contains(AcademicRecord.normalizeCode(c)),
          )) {
            compulsory.add(course);
          }
        } else if (course.codes.any(record.hasFailed)) {
          failed.add(course);
        }
      }
      groups.add(MinorGroupProgress(
        name: group.name,
        required: group.required,
        cleared: clearedHere,
        listed: group.courses.length,
      ));
    }

    // Lightest first, so that as many as possible count.
    final uncounted = <MinorCourse>[];
    var allowed = 0, allowedUnits = 0;
    for (final course in [...compulsory]
      ..sort((a, b) => (unitsOf[a] ?? 3).compareTo(unitsOf[b] ?? 3))) {
      final units = unitsOf[course] ?? 3;
      if (allowed == maxCompulsoryCourses ||
          allowedUnits + units > maxCompulsoryUnits) {
        uncounted.add(course);
      } else {
        allowed++;
        allowedUnits += units;
      }
    }
    final counted = cleared.where((c) => !uncounted.contains(c));

    return MinorProgress(
      cleared: cleared,
      failed: failed,
      compulsory: compulsory,
      uncounted: uncounted,
      requiredUnits: minor.minUnits,
      clearedUnits: counted.fold(0, (sum, c) => sum + (unitsOf[c] ?? 0)),
      unitsAreComplete: counted.every((c) => unitsOf[c] != null),
      cgpaInMinor: record.cgpaAcross(clearedCodes),
      requiredCourses: minor.minCourses ?? minor.courseCount,
      groups: groups,
    );
  }

  /// An alternative can weigh differently from the course listed first.
  static int? _unitsTaken(
    MinorCourse course,
    String passed,
    AcademicRecord record,
  ) {
    if (passed == course.code) return course.units;
    final entry = record.attemptFor(passed)?.entry;
    return entry == null || entry.isInCreditHours || entry.credits <= 0
        ? course.units
        : entry.credits.round();
  }
}

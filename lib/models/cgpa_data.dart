import '../constants/app_constants.dart';
import '../utils/course_code.dart';
import 'course_type.dart';

class CourseEntry {
  final String courseCode;
  final String courseTitle;

  /// What the grade is weighted by — units, or contact hours where the booklet
  /// publishes no units. [isInCreditHours] says which.
  final double credits;

  /// Whether [credits] is contact hours. Persisted so a record does not change
  /// meaning when the catalogue does, and false on everything saved before
  /// 2026-27.
  final bool isInCreditHours;
  final CourseType courseType;
  String? grade;

  CourseEntry({
    required this.courseCode,
    required this.courseTitle,
    required this.credits,
    this.isInCreditHours = false,
    required this.courseType,
    this.grade,
  });

  double get gradePoints {
    if (courseType == CourseType.atc) return 0.0;
    return GradeConstants.pointsFor(grade ?? '');
  }

  /// Whether this attempt counts toward SGPA/CGPA.
  ///
  /// Only graded (non-ATC) courses carrying a *letter* grade do. An NC — like
  /// any other report — is excluded from both the grade points and the units
  /// (Academic Regulations 4.21).
  bool get countsTowardCgpa =>
      courseType == CourseType.normal && GradeConstants.isLetterGrade(grade);

  double get totalGradePoints => credits * gradePoints;

  Map<String, dynamic> toJson() {
    return {
      'courseCode': courseCode,
      'courseTitle': courseTitle,
      'credits': credits,
      if (isInCreditHours) 'isInCreditHours': true,
      'courseType': courseType.toJson(),
      'grade': grade,
    };
  }

  factory CourseEntry.fromJson(Map<String, dynamic> json) {
    return CourseEntry(
      courseCode: json['courseCode'] as String,
      courseTitle: json['courseTitle'] as String,
      credits: (json['credits'] as num).toDouble(),
      isInCreditHours: json['isInCreditHours'] as bool? ?? false,
      courseType: CourseType.fromJson(json['courseType'] as String),
      grade: json['grade'] as String?,
    );
  }

  CourseEntry copyWith({
    String? courseCode,
    String? courseTitle,
    double? credits,
    bool? isInCreditHours,
    CourseType? courseType,
    String? grade,
  }) {
    return CourseEntry(
      courseCode: courseCode ?? this.courseCode,
      courseTitle: courseTitle ?? this.courseTitle,
      credits: credits ?? this.credits,
      isInCreditHours: isInCreditHours ?? this.isInCreditHours,
      courseType: courseType ?? this.courseType,
      grade: grade ?? this.grade,
    );
  }
}

// Model representing a single semester
class SemesterData {
  final String semesterName;
  final List<CourseEntry> courses;

  SemesterData({required this.semesterName, List<CourseEntry>? courses})
    : courses = courses ?? [];

  /// The courses in this semester that count toward a grade average — normal
  /// courses carrying a letter grade. Reports (NC) and ATC courses are out.
  Iterable<CourseEntry> get _gradedCourses =>
      courses.where((c) => c.countsTowardCgpa);

  // Calculate SGPA for this semester
  double get sgpa {
    final graded = _gradedCourses;
    if (graded.isEmpty) return 0.0;
    final credits = totalCredits;
    return credits > 0 ? totalGradePoints / credits : 0.0;
  }

  // Get total credits for this semester (only Normal courses)
  double get totalCredits =>
      _gradedCourses.fold<double>(0.0, (sum, course) => sum + course.credits);

  // Get total grade points for this semester (only Normal courses)
  double get totalGradePoints => _gradedCourses.fold<double>(
      0.0, (sum, course) => sum + course.totalGradePoints);

  /// True when this semester weights some grades by units and others by contact
  /// hours.
  ///
  /// SGPA is a weighted average, so the two weights have to be the same
  /// quantity for it to mean anything: a 3-unit course and a 9-hour one are
  /// comparable loads that would count 1:3 against each other. Nothing here
  /// refuses the mix — a student may legitimately be mid-transition — but the
  /// screen has to say the number is unreliable rather than print it plainly.
  bool get mixesCreditBasis {
    final graded = _gradedCourses.toList();
    if (graded.length < 2) return false;
    final first = graded.first.isInCreditHours;
    return graded.any((c) => c.isInCreditHours != first);
  }

  Map<String, dynamic> toJson() {
    return {
      'semesterName': semesterName,
      'courses': courses.map((c) => c.toJson()).toList(),
    };
  }

  factory SemesterData.fromJson(Map<String, dynamic> json) {
    return SemesterData(
      semesterName: json['semesterName'] as String,
      courses:
          (json['courses'] as List<dynamic>)
              .map((c) => CourseEntry.fromJson(c as Map<String, dynamic>))
              .toList(),
    );
  }

  SemesterData copyWith({String? semesterName, List<CourseEntry>? courses}) {
    return SemesterData(
      semesterName: semesterName ?? this.semesterName,
      courses: courses ?? this.courses,
    );
  }
}

/// A course's most recent attempt and the semester it was taken in.
typedef CourseAttempt = ({String semester, CourseEntry entry});

/// A named, separate CGPA record on the same account. The main record has no
/// profile; these sit beside it (`users/{id}/cgpa_profiles/{id}`).
typedef CgpaProfile = ({String id, String name});

/// One point on the CGPA trajectory: a semester's SGPA and the cumulative CGPA
/// standing after it.
typedef CgpaTrajectoryPoint = ({
  String semester,
  double sgpa,
  double cumulativeCgpa,
  double credits,
});

// Model representing the complete CGPA data
class CGPAData {
  final Map<String, SemesterData> semesters;
  final DateTime lastUpdated;

  /// Semesters that are saved but could not be read this time. Never written
  /// back: whatever is on screen for them is not what the student saved.
  final Set<String> unreadable;

  CGPAData({
    Map<String, SemesterData>? semesters,
    DateTime? lastUpdated,
    this.unreadable = const {},
  }) : semesters = semesters ?? {},
      lastUpdated = lastUpdated ?? DateTime.now();

  /// What this whole record is counted in, or null while it is empty.
  ///
  /// A student is in one batch and registers one way, so a record is units or
  /// contact hours throughout — never both. Read from the first entry found;
  /// [SemesterData.mixesCreditBasis] is what catches a record that predates the
  /// check and already holds both.
  bool? get isInCreditHours {
    for (final semester in semesters.values) {
      if (semester.courses.isNotEmpty) {
        return semester.courses.first.isInCreditHours;
      }
    }
    return null;
  }

  static final RegExp _revisedCode = RegExp(r'^[A-Z]+ U\d', caseSensitive: false);

  /// Whether [courseCode] belongs to the 2026 curriculum, which is graded in
  /// credit hours.
  static bool isRevisedCode(String courseCode) =>
      _revisedCode.hasMatch(courseCode.trim());

  Iterable<CourseEntry> get _allEntries =>
      semesters.values.expand((s) => s.courses);

  /// The courses counted the other way from most of the record. Always empty
  /// for a record built since every import was checked; older ones may hold some,
  /// and their CGPA averages two different quantities until these are removed.
  List<String> get oddlyCounted {
    final hours = [for (final c in _allEntries) if (c.isInCreditHours) c.courseCode];
    final units = [for (final c in _allEntries) if (!c.isInCreditHours) c.courseCode];
    return hours.length < units.length ? hours : units;
  }

  /// This record with every course in credit hours, or null if [hoursOf] one
  /// of them is unknown (0).
  CGPAData? inCreditHours(double Function(String courseCode) hoursOf) {
    if (_allEntries.any((c) => !c.isInCreditHours && hoursOf(c.courseCode) <= 0)) {
      return null;
    }
    return copyWith(
      semesters: semesters.map(
        (name, s) => MapEntry(
          name,
          s.copyWith(
            courses: [
              for (final c in s.courses)
                c.isInCreditHours
                    ? c
                    : c.copyWith(
                      credits: hoursOf(c.courseCode),
                      isInCreditHours: true,
                    ),
            ],
          ),
        ),
      ),
    );
  }

  /// Whether this is a 2026-batch record still holding courses in units.
  /// Hyderabad's catalogue gave that batch units until December 2026, and some
  /// imports lost the label everywhere.
  bool get needsCreditHours =>
      _allEntries.any((c) => isRevisedCode(c.courseCode)) &&
      _allEntries.any((c) => !c.isInCreditHours);

  /// [inCreditHours] where [needsCreditHours] and it can be done, else this. An
  /// earlier batch's record has courses with no hours, so it stays in units.
  CGPAData restatedInHours(double Function(String courseCode) hoursOf) =>
      needsCreditHours ? inCreditHours(hoursOf) ?? this : this;

  // Calculate overall CGPA (only counts the latest attempt for repeated courses)
  double get cgpa {
    if (semesters.isEmpty) return 0.0;

    final effectiveCourses = _deduplicatedCourses();
    final totalGradePoints = effectiveCourses.fold<double>(
      0.0, (sum, c) => sum + c.totalGradePoints);
    final totalCredits = effectiveCourses.fold<double>(
      0.0, (sum, c) => sum + c.credits);

    return totalCredits > 0 ? totalGradePoints / totalCredits : 0.0;
  }

  /// Semesters in chronological order, paired with their name.
  ///
  /// The backing map's iteration order cannot be trusted: it comes from
  /// Firestore, which returns documents sorted lexicographically by ID, so
  /// 'ST 1' lands after '5-2' rather than after '2-2'. Ordering by
  /// [SemesterConstants.all] (the same list the calculator screen uses) is what
  /// makes "latest attempt" actually mean latest. Semesters with names outside
  /// that list keep their map order and sort last.
  Iterable<MapEntry<String, SemesterData>> get _chronologicalSemesters {
    final known = SemesterConstants.all.toSet();
    return [
      for (final name in SemesterConstants.all)
        if (semesters[name] != null) MapEntry(name, semesters[name]!),
      for (final entry in semesters.entries)
        if (!known.contains(entry.key)) entry,
    ];
  }

  /// The most recent *letter-graded* attempt of every course, keyed by code.
  ///
  /// Academic Regulations 4.21: a new grade "will replace the earlier one in
  /// the calculation of CGPA", but where "merely a report emerges, this event
  /// by itself will not alter the CGPA". So a later NC does not displace an
  /// earlier letter grade — it is skipped, and the earlier grade stands.
  ///
  /// Shared by CGPA, Grade Planner and CG Booster so all three agree on which
  /// attempt is current. Pass [excludingSemester] to get the standing *before*
  /// a semester, which is what the planner projects from.
  Map<String, CourseAttempt> latestAttempts({String? excludingSemester}) {
    final latest = <String, CourseAttempt>{};
    for (final entry in _chronologicalSemesters) {
      if (excludingSemester != null && entry.key == excludingSemester) continue;
      for (final course in entry.value.courses) {
        if (!course.countsTowardCgpa) continue;
        latest[normalizeCourseCode(course.courseCode)] =
            (semester: entry.key, entry: course);
      }
    }
    // One entry per course however its code was spaced ("CS F111", "CSF111"),
    // listed under the latest attempt's own spelling.
    return {for (final a in latest.values) a.entry.courseCode: a};
  }

  /// The attempt that decides whether each course is *cleared*, which is a
  /// wider question than [latestAttempts]: an ATC course graded GD, PR or SA
  /// has no grade points but is done. A later NC, US or E never undoes a pass.
  Map<String, CourseAttempt> completionAttempts() {
    final out = <String, CourseAttempt>{};
    for (final entry in _chronologicalSemesters) {
      for (final course in entry.value.courses) {
        final grade = course.grade;
        final cleared = GradeConstants.clearingReports.contains(grade);
        if (!cleared && !GradeConstants.failingReports.contains(grade)) continue;
        final key = normalizeCourseCode(course.courseCode);
        final earlier = out[key]?.entry.grade;
        if (!cleared && GradeConstants.clearingReports.contains(earlier)) continue;
        out[key] = (semester: entry.key, entry: course);
      }
    }
    for (final e in latestAttempts().entries) {
      final key = normalizeCourseCode(e.key);
      final earlier = out[key]?.entry.grade;
      if (e.value.entry.grade == 'E' &&
          GradeConstants.clearingReports.contains(earlier)) {
        continue;
      }
      out[key] = e.value;
    }
    return out;
  }

  /// A course may be repeated at most this many times (taken 1 + this).
  /// House rule from current BITS practice; the 2023 regulations (3.25 II)
  /// state no cap.
  static const maxRepeats = 2;

  /// Every semester each course was registered in, oldest first. W and RC
  /// entries are left out: the regulations ignore them when reading a course's
  /// history. An ungraded entry counts, since it is a repeat in progress.
  Map<String, List<String>> attemptHistory() {
    final history = <String, List<String>>{};
    final spelling = <String, String>{};
    for (final entry in _chronologicalSemesters) {
      for (final course in entry.value.courses) {
        if (course.grade == 'W' || course.grade == 'RC') continue;
        final key = normalizeCourseCode(course.courseCode);
        (history[key] ??= []).add(entry.key);
        if (course.countsTowardCgpa || !spelling.containsKey(key)) {
          spelling[key] = course.courseCode;
        }
      }
    }
    return {
      for (final e in history.entries) spelling[e.key]!: e.value,
    };
  }

  // Returns one CourseEntry per course code, keeping only the latest semester's attempt.
  List<CourseEntry> _deduplicatedCourses() =>
      latestAttempts().values.map((a) => a.entry).toList();

  /// Credits + grade points already standing, for projecting a future semester.
  ///
  /// Excludes [semester] (the one being planned) and any course in
  /// [replacedCodes] — a course you plan to retake supersedes its earlier
  /// attempt (Reg 4.21), so counting the old grade *and* the projected one would
  /// double-count its credits. Foundation for the Grade Planner and P3.
  ({double credits, double gradePoints}) standingBefore({
    String? semester,
    Set<String> replacedCodes = const {},
  }) {
    final replaced = replacedCodes.map(normalizeCourseCode).toSet();
    double credits = 0, gradePoints = 0;
    for (final a in latestAttempts(excludingSemester: semester).values) {
      if (replaced.contains(normalizeCourseCode(a.entry.courseCode))) continue;
      credits += a.entry.credits;
      gradePoints += a.entry.totalGradePoints;
    }
    return (credits: credits, gradePoints: gradePoints);
  }

  int get uniqueCourseCount => _deduplicatedCourses().length;

  double get effectiveTotalCredits {
    return _deduplicatedCourses().fold<double>(0.0, (sum, c) => sum + c.credits);
  }

  double get effectiveTotalGradePoints {
    return _deduplicatedCourses().fold<double>(0.0, (sum, c) => sum + c.totalGradePoints);
  }

  /// Semesters in chronological order (public view of the internal ordering).
  List<MapEntry<String, SemesterData>> get orderedSemesters =>
      _chronologicalSemesters.toList();

  /// Per-semester SGPA paired with the running CGPA *after* that semester, in
  /// chronological order. Semesters with no graded course are skipped (they add
  /// no point) but still contribute nothing to the running total. This is the
  /// series behind the trajectory chart.
  List<CgpaTrajectoryPoint> trajectory() {
    final points = <CgpaTrajectoryPoint>[];
    final running = <String, SemesterData>{};
    for (final entry in _chronologicalSemesters) {
      running[entry.key] = entry.value;
      if (entry.value.totalCredits <= 0) continue;
      final cumulative = CGPAData(semesters: Map.of(running)).cgpa;
      points.add((
        semester: entry.key,
        sgpa: entry.value.sgpa,
        cumulativeCgpa: cumulative,
        credits: entry.value.totalCredits,
      ));
    }
    return points;
  }

  /// How many of each letter grade the student holds, counting only the latest
  /// attempt of every course. Keyed by grade ('A', 'A-', …).
  Map<String, int> gradeDistribution() {
    final dist = <String, int>{};
    for (final attempt in latestAttempts().values) {
      final g = attempt.entry.grade;
      if (GradeConstants.isLetterGrade(g)) {
        dist[g!] = (dist[g] ?? 0) + 1;
      }
    }
    return dist;
  }

  /// The SGPA a future semester of [nextCredits] credits must average to lift the
  /// CGPA to [targetCgpa], given the current standing. May exceed 10 (target
  /// unreachable in one semester) or go negative (already past target) — callers
  /// present those cases rather than clamping silently.
  double requiredSgpa({required double targetCgpa, required double nextCredits}) {
    if (nextCredits <= 0) return 0.0;
    final curCredits = effectiveTotalCredits;
    final curPoints = effectiveTotalGradePoints;
    return (targetCgpa * (curCredits + nextCredits) - curPoints) / nextCredits;
  }

  Map<String, dynamic> toJson() {
    return {
      'semesters': semesters.map((key, value) => MapEntry(key, value.toJson())),
      'lastUpdated': lastUpdated.toIso8601String(),
    };
  }

  factory CGPAData.fromJson(Map<String, dynamic> json) {
    final semestersMap = (json['semesters'] as Map<String, dynamic>).map(
      (key, value) =>
          MapEntry(key, SemesterData.fromJson(value as Map<String, dynamic>)),
    );

    return CGPAData(
      semesters: semestersMap,
      lastUpdated: DateTime.parse(json['lastUpdated'] as String),
    );
  }

  CGPAData copyWith({
    Map<String, SemesterData>? semesters,
    DateTime? lastUpdated,
  }) {
    return CGPAData(
      semesters: semesters ?? this.semesters,
      lastUpdated: lastUpdated ?? this.lastUpdated,
      unreadable: unreadable,
    );
  }
}

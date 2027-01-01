import '../utils/name_utils.dart';
import '../constants/app_constants.dart';
import '../utils/course_code.dart';
import 'course.dart' show Course;
import 'course_type.dart';

class CourseEntry {
  final String courseCode;
  final String courseTitle;

  /// What the grade is weighted by — units, or contact hours where the booklet
  /// publishes no units. [isInCreditHours] says which.
  final double credits;

  /// Whether [credits] is contact hours. False on everything saved before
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

  /// Whether this attempt counts toward SGPA/CGPA: a non-ATC course with a
  /// letter grade (regulation 4.21).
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
      courseTitle: readableTitle(json['courseTitle'] as String),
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

  double get sgpa {
    final graded = _gradedCourses;
    if (graded.isEmpty) return 0.0;
    final credits = totalCredits;
    return credits > 0 ? totalGradePoints / credits : 0.0;
  }

  double get totalCredits =>
      _gradedCourses.fold<double>(0.0, (sum, course) => sum + course.credits);

  // Get total grade points for this semester (only Normal courses)
  double get totalGradePoints => _gradedCourses.fold<double>(
      0.0, (sum, course) => sum + course.totalGradePoints);

  /// Whether this semester weights some grades by units and others by contact
  /// hours, which makes its SGPA unreliable.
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

  /// What this record is counted in, or null while it is empty. Read from the
  /// first entry; [SemesterData.mixesCreditBasis] catches mixed ones.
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

  /// Courses counted the other way from most of the record. Only older records
  /// have any.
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

  static bool _unnamed(CourseEntry c) =>
      c.credits == 0 && Course.usableTitle(c.courseCode, c.courseTitle) == null;

  /// Whether a course was saved as its bare code with no units.
  bool get hasUnnamed => _allEntries.any(_unnamed);

  /// The record with those courses filled in from the catalogue. Until then
  /// their grades count for nothing.
  CGPAData named(({String title, double credits, bool inHours})? Function(String code) find) {
    CourseEntry fill(CourseEntry c) => switch (_unnamed(c) ? find(c.courseCode) : null) {
      final found? => c.copyWith(
        courseTitle: readableTitle(found.title),
        credits: found.credits,
        isInCreditHours: found.inHours,
      ),
      null => c,
    };
    if (!hasUnnamed) return this;
    return CGPAData(
      unreadable: unreadable,
      semesters: {
        for (final MapEntry(:key, :value) in semesters.entries)
          key: SemesterData(semesterName: value.semesterName, courses: [for (final c in value.courses) fill(c)]),
      },
    );
  }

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

  /// Semesters in chronological order. Firestore returns them sorted by id,
  /// which puts 'ST 1' after '5-2'. Unknown names sort last.
  Iterable<MapEntry<String, SemesterData>> get _chronologicalSemesters =>
      semesters.entries.toList()
        ..sort((a, b) => SemesterConstants.compare(a.key, b.key));

  /// The latest letter-graded attempt of every course, keyed by code. A later
  /// NC doesn't replace an earlier grade (regulation 4.21). Pass
  /// [excludingSemester] for the standing before that semester.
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

  /// Credits and grade points already standing, for projecting [semester].
  /// Leaves out that semester and any course in [replacedCodes], whose retake
  /// supersedes the earlier attempt.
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

  /// Each graded semester's SGPA with the running CGPA after it, in order.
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

  /// The SGPA the next [nextCredits] credits must average to reach
  /// [targetCgpa]. Can be above 10 (out of reach) or negative (already past
  /// it).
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

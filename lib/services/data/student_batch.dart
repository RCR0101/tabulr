import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../models/course.dart';
import 'auth_service.dart';
import 'profile_service.dart';

/// The year a BITS id or email starts with: 2023 for `f20230001H`,
/// `f20230001@hyderabad.bits-pilani.ac.in` or `2023A7PS0123H`.
int? batchFromId(String? id) {
  final match = RegExp(
    r'^[a-z]?(20\d{2})',
    caseSensitive: false,
  ).firstMatch(id?.trim() ?? '');
  return match == null ? null : int.parse(match.group(1)!);
}

@visibleForTesting
int? studentBatchForTest;

/// Supported curriculum bands for BITS degree charts.
const Map<int, String> curriculumBatchLabels = {
  2026: '2026 onwards',
  2025: '2025',
  2024: '2024 and earlier',
};

/// The signed-in student's batch clamped to [curriculumBatchLabels], or null
/// when it isn't known.
int? clampedStudentBatch() => currentStudentBatch()?.clamp(2024, 2026);

/// The year the signed-in student joined, which decides their curriculum: the one
/// picked in Profile, or else the one in their BITS ID. Null for guests, and for
/// other accounts with neither.
int? currentStudentBatch() {
  if (studentBatchForTest != null) return studentBatchForTest;
  try {
    return ProfileService().cached.joinYear ??
        batchFromBitsId(ProfileService().cached.studentId);
  } catch (_) {
    return null; // Firebase isn't up: previews and tests
  }
}

/// The year in the signed-in student's email, or else in [typedId].
int? batchFromBitsId(String typedId) =>
    batchFromId(AuthService().bitsDocId) ?? batchFromId(typedId);

/// What a new timetable starts counting in: credit hours for a student who
/// joined in 2026 or later, units for everyone else and wherever none of
/// [courses] is offered in hours. Worked out on the device from the year alone.
CreditBasis studentBasis(Iterable<Course> courses) =>
    (currentStudentBatch() ?? 0) >= 2026 &&
            (courses.isEmpty || courses.any((c) => c.offersBasis(CreditBasis.hours)))
        ? CreditBasis.hours
        : CreditBasis.units;

/// The semester a student of [batch] is in during [term], such as "1-2" for the
/// 2026 batch in "2026-2027_sem2". Null when either isn't known.
String? likelySemester(int? batch, String term) {
  final match = RegExp(r'^(\d{4})-\d{4}_sem([12])$').firstMatch(term);
  if (batch == null || match == null) return null;
  final year = int.parse(match[1]!) - batch + 1;
  return year < 1 || year > 5 ? null : '$year-${match[2]}';
}

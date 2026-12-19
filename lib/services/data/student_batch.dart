import 'package:flutter/foundation.dart' show visibleForTesting;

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
/// when no BITS ID is known.
int? clampedStudentBatch() => currentStudentBatch()?.clamp(2024, 2026);

/// The year the signed-in student joined, which decides their curriculum. Null
/// for guests and other accounts, unless their profile has a BITS ID.
int? currentStudentBatch() {
  if (studentBatchForTest != null) return studentBatchForTest;
  try {
    return batchFromId(AuthService().bitsDocId) ??
        batchFromId(ProfileService().cached.studentId);
  } catch (_) {
    return null; // Firebase isn't up: previews and tests
  }
}

/// Canonical form for comparing course codes: sources write "CS F320", "CSF320"
/// and "CS  F320".
String normalizeCourseCode(String code) =>
    code.replaceAll(_spaces, '').toUpperCase();

final _spaces = RegExp(r'\s+');

/// Firestore document id for a course code: `"CS F211"` -> `"CS_F211"`.
/// Reversed by [docIdToCourseCode].
String courseCodeToDocId(String courseCode) => courseCode.replaceAll(' ', '_');

/// Inverse of [courseCodeToDocId]: `"CS_F211"` -> `"CS F211"`.
String docIdToCourseCode(String docId) => docId.replaceAll('_', ' ');

/// The courses inside a combined exam code, in order: "CS F407-CS U407",
/// "ECE-EEE F211" (shared number) or "MATH F424-U424" (shared prefix).
List<String> examCourseCodes(String code) {
  final parts = code
      .toUpperCase()
      .split(RegExp(r'[-/]'))
      .map((p) => RegExp(r'^\s*([A-Z]+(?=\s|$))?\s*([A-Z]?\d{3}[A-Z]?)?\s*$').firstMatch(p))
      .toList();
  if (parts.any((m) => m == null)) return [code.trim()];

  String? near(Iterable<RegExpMatch?> ms, int group) =>
      ms.map((m) => m!.group(group)).firstWhere((g) => g != null, orElse: () => null);

  final codes = <String>[];
  for (var i = 0; i < parts.length; i++) {
    final prefix = parts[i]!.group(1) ?? near(parts.take(i).toList().reversed, 1);
    final number = parts[i]!.group(2) ?? near(parts.skip(i + 1), 2);
    if (prefix != null && number != null) codes.add('$prefix $number');
  }
  return codes.isEmpty ? [code.trim()] : codes;
}

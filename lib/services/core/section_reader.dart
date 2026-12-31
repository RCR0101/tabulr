import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/course_code.dart';

/// Conservative OCR matching. Never infer a section from the course alone.
List<SelectedSection> readSections(String text, List<Course> catalog) =>
    inspectSections(text, catalog).matches;

({List<SelectedSection> matches, Set<String> unmatched, Set<String> duplicates})
inspectSections(String text, List<Course> catalog) {
  final unmatched = <String>{};
  final duplicates = <String>{};
  final byCode = {
    for (final course in catalog)
      normalizeCourseCode(course.courseCode): course,
  };
  final seen = <String>{};
  final matches = <SelectedSection>[];
  final pattern = RegExp(
    r'\b([A-Z]{2,5}\s*[A-Z]\s*\d{3}[A-Z]?)\b[ \t:,(\/\-\n]{1,8}([LPT])\s*[-:]?\s*(\d{1,3})\b',
  );
  for (final m in pattern.allMatches(text.toUpperCase())) {
    final c = byCode[normalizeCourseCode(m[1]!)];
    final id = '${m[2]}${m[3]}';
    final section =
        c?.sections
            .where((s) => s.sectionId.toUpperCase().replaceAll(' ', '') == id)
            .firstOrNull;
    final candidate =
        '${c?.courseCode ?? m[1]!.replaceAll(RegExp(r'\s+'), ' ')} $id';
    if (!seen.add('${normalizeCourseCode(m[1]!)}:$id')) {
      duplicates.add(candidate);
      continue;
    }
    if (c == null || section == null) {
      unmatched.add(candidate);
      continue;
    }
    matches.add(
      SelectedSection(
        courseCode: c.courseCode,
        sectionId: section.sectionId,
        section: section,
      ),
    );
  }
  return (matches: matches, unmatched: unmatched, duplicates: duplicates);
}

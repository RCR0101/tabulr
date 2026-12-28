import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/course_code.dart';

/// Conservative OCR matching. Never infer a section from the course alone.
List<SelectedSection> readSections(String text, List<Course> catalog) {
  final byCode = {for (final course in catalog)
    normalizeCourseCode(course.courseCode): course};
  final seen = <String>{};
  final matches = <SelectedSection>[];
  final pattern = RegExp(r'\b([A-Z]{2,5}\s*[A-Z]\s*\d{3}[A-Z]?)\b[ \t:,(\/\-\n]{1,8}([LPT])\s*[-:]?\s*(\d{1,3})\b');
  for (final m in pattern.allMatches(text.toUpperCase())) {
    final c = byCode[normalizeCourseCode(m[1]!)];
    if (c == null) continue;
    final id = '${m[2]}${m[3]}';
    final section = c.sections.where((s) =>
        s.sectionId.toUpperCase().replaceAll(' ', '') == id).firstOrNull;
    if (section == null || !seen.add('${c.courseCode}:$id')) continue;
    matches.add(SelectedSection(courseCode: c.courseCode, sectionId: section.sectionId,
        section: section));
  }
  return matches;
}

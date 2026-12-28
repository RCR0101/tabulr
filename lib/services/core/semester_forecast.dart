import '../../models/academic_record.dart';
import '../../models/prerequisite.dart';
import '../../utils/course_code.dart';

/// An advisory projection. Same-semester courses only satisfy co-requisites.
/// Keep the original codes in the plan so they survive a catalogue refresh.
Map<String, List<String>> forecastRequirements({
  required List<List<String>> terms,
  required AcademicRecord record,
  required Iterable<CoursePrerequisites> prerequisites,
}) {
  final needs = {for (final item in prerequisites)
    normalizeCourseCode(item.courseCode): item.groups};
  final earlier = <String>{};
  final issues = <String,List<String>>{};
  for (final term in terms) {
    final now = term.map(normalizeCourseCode).toSet();
    for (final code in term) {
      final key = normalizeCourseCode(code);
      final warnings = issues.putIfAbsent(code, () => []);
      if (record.hasPassed(code)) warnings.add('Already passed');
      if (earlier.contains(key)) warnings.add('Repeated in plan');
      for (final group in needs[key] ?? const <PrerequisiteGroup>[]) {
        if (group.isEmpty) continue;
        if (group.options.any((o) {
          final id = normalizeCourseCode(o.courseCode);
          return record.hasPassed(id) || earlier.contains(id) ||
              (o.type == 'co/pre' && now.contains(id));
        })) { continue; }
        warnings.add('${switch (group.type) {
          'pre' => 'Check before',
          'co/pre' => 'Before or alongside',
          _ => 'Verify requirement',
        }} · ${group.label}');
      }
    }
    earlier.addAll(now);
  }
  return issues;
}

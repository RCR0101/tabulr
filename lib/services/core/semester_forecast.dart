import 'semester_scenario.dart';
import '../../models/course_history.dart';
import '../data/courses_master_service.dart';
import 'degree_audit_loader.dart';
import 'degree_auditor.dart';
import '../../models/academic_record.dart';
import '../../models/prerequisite.dart';
import '../../utils/course_code.dart';

/// An advisory projection. Same-semester courses only satisfy co-requisites.
/// Keep the original codes in the plan so they survive a catalogue refresh.
Map<String, List<String>> forecastRequirements({
  required List<List<String>> terms,
  required AcademicRecord record,
  required Iterable<CoursePrerequisites> prerequisites,
  Map<String, String> grades = const {},
}) {
  final needs = {
    for (final item in prerequisites)
      normalizeCourseCode(item.courseCode): item.groups,
  };
  bool notCleared(String key) =>
      const {'E', 'NC', 'US', 'W', 'RC'}.contains(grades[key]);
  final earlier = <String>{};
  final failed = <String>{};
  bool passed(String key) => !failed.contains(key) && record.hasPassed(key);
  final issues = <String, List<String>>{};
  for (final term in terms) {
    final now =
        term
            .map(normalizeCourseCode)
            .where((key) => !notCleared(key))
            .toSet();
    for (final code in term) {
      final key = normalizeCourseCode(code);
      final warnings = issues.putIfAbsent(code, () => []);
      if (record.hasPassed(code)) warnings.add('Already passed');
      if (earlier.contains(key)) warnings.add('Repeated in plan');
      for (final group in needs[key] ?? const <PrerequisiteGroup>[]) {
        if (group.isEmpty) continue;
        if (group.options.any((o) {
          final id = normalizeCourseCode(o.courseCode);
          return passed(id) ||
              earlier.contains(id) ||
              (o.type == 'co/pre' && now.contains(id));
        })) {
          continue;
        }
        warnings.add(
          '${switch (group.type) {
            'pre' => 'Check before',
            'co/pre' => 'Before or alongside',
            _ => 'Verify requirement',
          }} · ${group.label}',
        );
      }
    }
    failed.addAll(
      term.map(normalizeCourseCode).where(notCleared),
    );
    earlier.addAll(now);
  }
  return issues;
}

/// Related courses in the plan, including indirect prerequisites. A choice
/// indicates a possible relationship, not that every alternative is required.
class PlanLinks {
  final _before = <String, Set<String>>{};
  final _after = <String, Set<String>>{};
  PlanLinks(
    Iterable<CoursePrerequisites> requirements,
    Iterable<String> planned,
  ) {
    final keys = planned.map(normalizeCourseCode).toSet();
    for (final r in requirements) {
      final to = normalizeCourseCode(r.courseCode);
      if (!keys.contains(to)) continue;
      for (final group in r.groups) {
        for (final option in group.options) {
          final from = normalizeCourseCode(option.courseCode);
          if (!keys.contains(from)) continue;
          (_before[to] ??= {}).add(from);
          (_after[from] ??= {}).add(to);
        }
      }
    }
  }
  Set<String> _walk(String code, Map<String, Set<String>> edges) {
    final start = normalizeCourseCode(code);
    final seen = {start};
    final stack = [start];
    while (stack.isNotEmpty) {
      for (final key in edges[stack.removeLast()] ?? const <String>{}) {
        if (seen.add(key)) stack.add(key);
      }
    }
    return seen..remove(start);
  }

  final _ancestors = <String, Set<String>>{};
  final _descendants = <String, Set<String>>{};
  Set<String> before(String code) =>
      _ancestors.putIfAbsent(code, () => _walk(code, _before));
  Set<String> after(String code) =>
      _descendants.putIfAbsent(code, () => _walk(code, _after));
}

/// Use only recorded semesters of the same half, up to the last four years.
class OfferingForecast {
  final _samples = <int, List<String>>{};
  final _offered = <String, Set<String>>{};
  OfferingForecast(CourseHistory history) {
    for (final half in [1, 2]) {
      _samples[half] =
          history.terms.reversed
              .where((t) => t.endsWith('-$half'))
              .take(4)
              .toList();
    }
    for (final c in history.courses) {
      _offered[normalizeCourseCode(c.courseCode)] =
          c.offerings.map((o) => o.term).toSet();
    }
  }
  bool unlikely(String code, int half) {
    final samples = _samples[half]!;
    final runs = _offered[normalizeCourseCode(code)];
    return samples.length >= 2 && runs != null && !samples.any(runs.contains);
  }

  String? estimate(String code, int half) {
    final samples = _samples[half]!;
    final runs = _offered[normalizeCourseCode(code)];
    if (runs == null || samples.length < 2) return null;
    final hits = samples.where(runs.contains).length;
    final outlook =
        hits * 3 >= samples.length * 2
            ? 'Likely'
            : hits == 0
            ? 'Unlikely'
            : 'Uncertain';
    return '$outlook · ran in $hits of ${samples.length} Sem $half terms';
  }
}

/// Project with pass-only entries on a copy. Unknown credit values and contact
/// hours cannot contribute to unit targets.
DegreeAudit projectCoursework(
  LoadedDegreeAudit data,
  List<List<String>> terms,
  Map<String, CourseMasterEntry> catalogue,
) {
  return SemesterScenario(
    terms: terms,
    courses: catalogue,
    actual: data.record,
    audit: data,
  ).degree!;
}

int? curriculumIndex(String semester, int? batch, int start) {
  final parts = RegExp(r'^(\d+)-([12])$').firstMatch(semester);
  if (batch == null || parts == null) return null;
  return (batch + int.parse(parts[1]!) - 1) * 2 +
      int.parse(parts[2]!) -
      1 -
      start;
}

import 'semester_load.dart';
import '../../constants/app_constants.dart';
import '../../models/academic_record.dart';
import '../../models/prerequisite.dart';
import '../../utils/course_code.dart';
import '../data/courses_master_service.dart';
import 'semester_forecast.dart';

List<List<String>> copyTerms(List<List<String>> terms) => [
  for (final term in terms) [...term],
];

bool placementCourse(String code) => const {
  'BITSF221',
  'BITSF412',
  'BITSF413',
  'BITSF421T',
  'BITSF422T',
  'BITSF423T',
  'BITSF424T',
  'BITSF425T',
}.contains(normalizeCourseCode(code));

/// Greedy descent on squared load. Every accepted move strictly improves
/// spread within one credit system and preserves existing prerequisite checks.
List<List<String>> balancePlan({
  required List<List<String>> terms,
  required Map<String, CourseMasterEntry> courses,
  required AcademicRecord record,
  required List<CoursePrerequisites> requirements,
  required int start,
  OfferingForecast? forecast,
  Set<String> pinned = const {},
}) {
  final work = copyTerms(terms);
  if (requirements.isEmpty) return work;
  final codes = terms.expand((t) => t).map(normalizeCourseCode).toSet();
  final rules =
      requirements
          .where((r) => codes.contains(normalizeCourseCode(r.courseCode)))
          .toList();
  Map<String, List<String>> issues(List<List<String>> t) =>
      forecastRequirements(terms: t, record: record, prerequisites: rules);
  final fixed = pinned.map(normalizeCourseCode).toSet();
  final moved = <String>{};
  for (var step = 0; step < codes.length; step++) {
    final loads = [
      for (final term in work)
        SemesterLoad.of(term.map((c) => courses[normalizeCourseCode(c)])),
    ];
    final blocked = [
      for (final (i, t) in work.indexed)
        loads[i].mixed || loads[i].unknown > 0 || t.any(placementCourse),
    ];
    final baseline = issues(work);
    double best = 0;
    (int, int, String)? choice;
    for (final (i, term) in work.indexed) {
      if (blocked[i]) continue;
      for (final code in term) {
        final key = normalizeCourseCode(code);
        if (fixed.contains(key) ||
            moved.contains(key) ||
            record.hasPassed(code)) {
          continue;
        }
        final entry = courses[key]!;
        final hours = entry.isInCreditHours;
        final cap =
            hours
                ? AppLimits.semesterCreditHourCap
                : AppLimits.semesterCreditCap;
        final from = hours ? loads[i].hours : loads[i].units;
        final amount = entry.effectiveCredits;
        for (final (j, load) in loads.indexed) {
          if (j == i || blocked[j] || (hours ? load.units : load.hours) > 0) {
            continue;
          }
          final to = hours ? load.hours : load.units;
          if (to + amount > cap || from - to <= amount) continue;
          final gain =
              amount * (from - to - amount) / (cap * cap) +
              (loads[i].over ? 1 : 0);
          if (gain <= best) continue;
          if ((i - j).isOdd &&
              forecast?.unlikely(code, (start + j) % 2 + 1) == true) {
            continue;
          }
          final trial = copyTerms(work);
          trial[i].remove(code);
          trial[j].add(code);
          if (issues(trial).entries.any(
            (e) => e.value.any((w) => !baseline[e.key]!.contains(w)),
          )) {
            continue;
          }
          best = gain;
          choice = (i, j, code);
        }
      }
    }
    if (choice == null) break;
    final (from, to, code) = choice;
    work[from].remove(code);
    work[to].add(code);
    moved.add(normalizeCourseCode(code));
  }
  return work;
}

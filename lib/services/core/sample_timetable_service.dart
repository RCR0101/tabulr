import 'package:flutter/foundation.dart' show visibleForTesting;

import '../ui/secure_logger.dart';
import '../../constants/app_constants.dart';
import '../../models/cdc_slot.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../models/timetable_constraints.dart';
import '../data/auto_load_cdc_service.dart';
import '../data/branch_structure_service.dart';
import '../data/config_service.dart';
import 'timetable_generator.dart';
import 'timetable_ranker.dart';
import 'timetable_service.dart';

/// What a sample run found. Keeps "no core courses for that semester" apart
/// from "they can't be timetabled".
class SampleTimetables {
  const SampleTimetables({
    required this.codes,
    required this.samples,
    this.basis = CreditBasis.units,
    this.blocking,
    this.leftOut = const [],
  });

  /// The CDC course codes the package asked for. Empty when the branch has
  /// nothing published for that semester on this campus.
  final List<String> codes;

  /// What the package is counted in, and so what any timetable saved from these
  /// samples has to be stamped with.
  final CreditBasis basis;

  final List<RankedTimetable> samples;

  /// The two courses that clash in every combination of their sections, when
  /// that is why [samples] is empty. Null when nothing so specific was found.
  final (String, String)? blocking;

  /// Core courses with no class times, which no week can place.
  final List<String> leftOut;

  bool get hasPackage => codes.isNotEmpty;
}

abstract final class SampleTimetableService {
  /// The semesters whose core courses [courses] teaches, so 1-2, 2-2 and 3-2
  /// while a second-semester timetable is up. Read off the courses because the
  /// campuses upload theirs at different times.
  static Future<List<String>> semestersFor(List<Course> courses, {String? term}) async {
    final fallback = term == null || term.isEmpty ? ConfigService().currentTerm : term;
    try {
      final service = BranchStructureService();
      final packages = [
        for (final branch in await service.getAvailableBranches())
          (await service.getBranchData(branch)).cdcs,
      ];
      return runningSemesters(packages, {
        for (final c in courses) c.courseCode,
      }, term: fallback);
    } catch (_) {
      return _termSemesters(fallback);
    }
  }

  // A sparse catalogue may not distinguish the two halves. Prefer the
  // timetable stamp then, and keep the picker usable for unstamped weeks.
  static List<String> _termSemesters(String term) {
    final half = RegExp(r'^\d{4}-\d{4}_sem([12])$').firstMatch(term)?[1];
    final semesters = SemesterConstants.yearsOneToFour;
    if (half == null) return semesters;
    return semesters.where((s) => s.endsWith('-$half')).toList();
  }

  @visibleForTesting
  static List<String> runningSemesters(
    List<Map<String, List<String>>> packages,
    Set<String> offered, {
    String term = '',
  }) {
    final semesters = SemesterConstants.yearsOneToFour;
    double running(String half) {
      var found = 0, all = 0;
      for (final package in packages) {
        for (final MapEntry(key: semester, value: slots) in package.entries) {
          if (!semester.endsWith(half) || !semesters.contains(semester)) continue;
          for (final slot in CdcSlot.parseAll(slots)) {
            all++;
            if (slot.options.any((code) => AutoLoadCDCService.offeredCode(code, offered) != null)) {
              found++;
            }
          }
        }
      }
      return all == 0 ? 0 : found / all;
    }

    final first = running('-1'), second = running('-2');
    if (first == second) return _termSemesters(term);
    final half = first > second ? '-1' : '-2';
    return [
      for (final semester in semesters)
        if (semester.endsWith(half) &&
            packages.any((p) => p[semester]?.isNotEmpty ?? false))
          semester,
    ];
  }

  /// The best few arrangements of [semester]'s CDCs. Throws what
  /// [TimetableGenerator.generateTimetables] throws.
  static Future<SampleTimetables> build({
    required String primaryBranch,
    String? secondaryBranch,
    required String semester,
    required List<Course> availableCourses,
    Set<String> chosen = const {},
    int? batch,
    int limit = 20,
  }) async {
    final package = await AutoLoadCDCService().loadCDCCodesForDegree(
      primaryBranch: primaryBranch,
      secondaryBranch: secondaryBranch,
      semester: semester,
      availableCourses: availableCourses,
      chosen: chosen,
      batch: batch,
    );
    final untimed = {
      for (final c in availableCourses)
        if (c.isUnscheduled) c.courseCode,
    };
    final codes = package.where((c) => !untimed.contains(c)).toList();
    final leftOut = package.where(untimed.contains).toList();
    if (codes.isEmpty) {
      return SampleTimetables(
        codes: const [],
        samples: const [],
        leftOut: leftOut,
      );
    }

    final basis = basisFor(codes, availableCourses);
    final constraints = TimetableConstraints(
      mandatoryCourses: codes,
      creditBasis: basis,
    );
    final generated = await TimetableGenerator.generateTimetables(
      availableCourses,
      constraints,
      maxTimetables: limit,
    );
    final ranked = TimetableRanker.rank(generated, constraints, availableCourses)
        .ranked
        .take(limit)
        .toList();

    return SampleTimetables(
      codes: codes,
      samples: ranked,
      leftOut: leftOut,
      basis: basis,
      // Only worth the second search when there is nothing to show: it re-runs
      // the combination builder over every pair of courses.
      blocking: ranked.isEmpty
          ? TimetableGenerator.blockingPair(availableCourses, constraints)
          : null,
    );
  }

  /// What the package is counted in. A 2026 first-year package has 0 units.
  static CreditBasis basisFor(List<String> codes, List<Course> catalog) {
    final wanted = codes.toSet();
    final courses = [
      for (final c in catalog)
        if (wanted.contains(c.courseCode)) c,
    ];
    final hoursOnly = courses.any((c) =>
        c.offersBasis(CreditBasis.hours) && !c.offersBasis(CreditBasis.units));
    return hoursOnly ? CreditBasis.hours : CreditBasis.units;
  }

  /// Saves [sections] as a new timetable and returns it. [basis] is what the
  /// run counted in.
  static Future<Timetable> saveAsNew(
    List<SelectedSection> sections,
    String name, {
    CreditBasis basis = CreditBasis.units,
  }) async {
    final service = TimetableService();
    final tt = await service.createNewTimetable(
        name.trim().isEmpty ? 'Generated timetable' : name.trim(),
        creditBasis: basis);
    try {
      for (final section in sections) {
        service.addSectionWithoutSaving(
            section.courseCode, section.sectionId, tt);
      }
      _keepColours(sections, tt);
      await service.saveTimetable(tt);
    } catch (_) {
      // Or an empty timetable is left in the list each time it is tried.
      await service.deleteTimetable(tt.id).catchError((Object e) {
        SecureLogger.warning('TIMETABLE_SVC', 'Empty timetable left behind', {
          'error': e.toString(),
        });
      });
      rethrow;
    }
    return tt;
  }

  /// Replaces everything on [target] with [sections]. [catalog] is the course
  /// list they came from and becomes the timetable's own.
  static Future<void> overwrite(
    Timetable target,
    List<SelectedSection> sections,
    List<Course> catalog, {
    CreditBasis basis = CreditBasis.units,
  }) async {
    final service = TimetableService();
    for (final existing in List<SelectedSection>.of(target.selectedSections)) {
      service.removeSectionWithoutSaving(
          existing.courseCode, existing.sectionId, target);
    }
    target.availableCourses
      ..clear()
      ..addAll(catalog);
    // Everything the target used to hold is gone, so its old basis is gone with
    // it — it now counts whatever the replacing sections count in.
    target.creditBasis = basis;
    for (final section in sections) {
      service.addSectionWithoutSaving(
          section.courseCode, section.sectionId, target);
    }
    _keepColours(sections, target);
    await service.saveTimetable(target);
  }

  /// Saves the week in the colours it was shown in.
  static void _keepColours(List<SelectedSection> shown, Timetable saved) {
    final swatches = {for (final s in shown) s.courseCode: s.swatch};
    for (final (i, s) in saved.selectedSections.indexed) {
      final swatch = swatches[s.courseCode];
      if (swatch != null) saved.selectedSections[i] = s.withSwatch(swatch);
    }
  }
}

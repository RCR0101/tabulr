import 'dart:math' show max;

import '../../models/course.dart';
import '../../models/credit_mix.dart';
import '../../models/timetable.dart';
import '../../models/timetable_constraints.dart';
import 'timetable_generator.dart';
import 'timetable_ranker.dart';

/// One way to cut an overloaded timetable down to a valid one.
class TrimOption {
  const TrimOption({
    required this.ranked,
    required this.kept,
    required this.dropped,
  });

  final RankedTimetable ranked;

  /// Course codes this option keeps, and the ones it gives up.
  final List<String> kept;
  final List<String> dropped;

  GeneratedTimetable get timetable => ranked.timetable;
}

/// What a trim run found.
class TrimResult {
  const TrimResult({
    required this.options,
    required this.considered,
    this.impossible = const [],
    this.unmetIntents = const [],
  });

  final List<TrimOption> options;

  /// Every course code the run had to work with, pinned ones included.
  final List<String> considered;

  /// Required preferences that couldn't all hold, when that is why there are no
  /// options.
  final List<String> unmetIntents;

  /// Pinned courses that can't be kept together. When set, [options] is empty.
  final List<String> impossible;
}

/// Cuts a clashing timetable down to valid ones. Runs the generator with every
/// course optional unless pinned, and ranks the results the same way.
abstract final class TimetableTrimmer {
  /// [pinned] courses are in every option, and [keepAtMost] caps how many of
  /// the rest come along. [preferences] is the student's tuning; its course
  /// lists are ignored. [keepSections] moves a class only where that saves a
  /// course: without a wish of theirs, which courses go is all that was asked.
  static Future<TrimResult> trim(
    Timetable source, {
    Set<String> pinned = const {},
    int? keepAtMost,
    TimetableConstraints? preferences,
    Map<RankAxis, AxisImportance>? importance,
    bool keepSections = false,
    int limit = 20,
  }) async {
    final byCode = {for (final c in source.availableCourses) c.courseCode: c};
    // One with no class times can't clash, so it stays and only its load counts.
    final untimed = <String>{
      for (final s in source.selectedSections)
        if (byCode[s.courseCode]?.isUnscheduled ?? false) s.courseCode,
    };
    final untimedLoad = untimed.fold(
      0.0,
      (sum, c) =>
          sum + (byCode[c]!.variantOn(source.creditBasis)?.amount ?? 0),
    );
    final codes = <String>{
      for (final s in source.selectedSections)
        if (!untimed.contains(s.courseCode)) s.courseCode,
    }.toList();

    final pinnedInPlay = codes.where(pinned.contains).toList();
    final base = preferences ?? TimetableConstraints();
    final constraints = TimetableConstraints(
      mandatoryCourses: pinnedInPlay,
      // Order is priority order for the greedy pass; the student's own
      // selection order is the only ranking we have and is better than none.
      optionalCourses: codes.where((c) => !pinned.contains(c)).toList(),
      optionalTarget: keepAtMost == null
          ? null
          // The target counts optionals, so the pinned courses come off it
          // first — "keep 5" means five in total, not five plus the pins.
          : (keepAtMost - pinnedInPlay.length).clamp(0, codes.length),
      // The timetable's own basis wins over anything the preference panel is
      // holding: this is that timetable being trimmed, not a fresh run.
      creditBasis: source.creditBasis,
      maxCredits: max(
        0,
        (base.maxCredits ?? capFor(source.creditBasis)) - untimedLoad,
      ),
      avoidTimes: base.avoidTimes,
      avoidLabs: base.avoidLabs,
      maxHoursPerDay: base.maxHoursPerDay,
      preferredInstructors: base.preferredInstructors,
      avoidedInstructors: base.avoidedInstructors,
      avoidBackToBackClasses: base.avoidBackToBackClasses,
      instructorRankings: base.instructorRankings,
      freeDayPreference: base.freeDayPreference,
      minimizeGaps: base.minimizeGaps,
      timeOfDayPreference: base.timeOfDayPreference,
      protectLunchBreak: base.protectLunchBreak,
      earliestStartSlot: base.earliestStartSlot,
      latestEndSlot: base.latestEndSlot,
      requireHoursWindow: base.requireHoursWindow,
      requireFreeDays: base.requireFreeDays,
      requireLunchFree: base.requireLunchFree,
      preferredMidsemSlot: base.preferredMidsemSlot,
      preferredCompreSlot: base.preferredCompreSlot,
    );

    var generated = await TimetableGenerator.generateTimetables(
      source.availableCourses,
      constraints,
      maxTimetables: limit * 3,
    );
    final now = {
      for (final s in source.selectedSections) '${s.courseCode} ${s.sectionId}',
    };
    if (keepSections) {
      // Weeks close to this one may not be among those, so they are tried by
      // themselves: as it is, then with one course free to move.
      for (final free in [null, ...codes]) {
        final near = await TimetableGenerator.generateTimetables(
          [
            for (final code in codes)
              if (byCode[code] case final course?)
                code == free
                    ? course
                    : course.withSections([
                        for (final s in course.sections)
                          if (now.contains('$code ${s.sectionId}')) s,
                      ]),
          ],
          constraints,
          maxTimetables: limit,
        );
        generated = [...near, ...generated];
      }
    }

    // Required preferences exclude a week outright, as on the generator screen.
    if (TimetableRanker.hasHardConstraints(constraints)) {
      final feasible = generated
          .where((tt) => TimetableRanker.meetsHardConstraints(tt, constraints))
          .toList();
      if (feasible.isEmpty) {
        return TrimResult(
          options: const [],
          considered: codes,
          unmetIntents:
              TimetableRanker.hardConflictDiagnosis(generated, constraints),
        );
      }
      generated = feasible;
    }

    if (generated.isEmpty) {
      return TrimResult(
        options: const [],
        considered: codes,
        // Only pinned courses can make a trim impossible.
        impossible: pinnedInPlay.length > 1
            ? _blockingPinned(source.availableCourses, constraints)
            : const [],
      );
    }

    final ranked = TimetableRanker.rank(
      generated,
      constraints,
      source.availableCourses,
      importance: importance,
    ).ranked;

    int stays(RankedTimetable r) => r.timetable.sections
        .where((s) => now.contains('${s.courseCode} ${s.sectionId}'))
        .length;
    // Two options that keep the same courses differ only in section choice,
    // which is not the decision this screen is for. Keep the better-ranked, or
    // the one that moves least.
    final byKept = <String, (RankedTimetable, Set<String>)>{};
    for (final r in ranked) {
      final kept = r.timetable.sections.map((s) => s.courseCode).toSet();
      final key = (kept.toList()..sort()).join('|');
      final best = byKept[key];
      if (best == null || keepSections && stays(r) > stays(best.$1)) {
        byKept[key] = (r, kept);
      }
    }
    final candidates = byKept.values.toList();

    // Drop any option that keeps a strict subset of another's courses.
    final options = <TrimOption>[];
    for (final (r, kept) in candidates) {
      final dominated = candidates.any((other) =>
          other.$2.length > kept.length && kept.every(other.$2.contains));
      if (dominated) continue;
      options.add(TrimOption(
        ranked: r,
        kept: codes.where(kept.contains).toList(),
        dropped: codes.where((c) => !kept.contains(c)).toList(),
      ));
      if (options.length >= limit) break;
    }

    return TrimResult(options: options, considered: codes, impossible: const []);
  }

  static List<String> _blockingPinned(
    List<Course> catalog,
    TimetableConstraints constraints,
  ) {
    final pair = TimetableGenerator.blockingPair(catalog, constraints);
    return pair == null ? const [] : [pair.$1, pair.$2];
  }

  /// The option's sections, to be added through the caller's own add path.
  static List<SelectedSection> sectionsOf(TrimOption option) => [
        for (final s in option.timetable.sections)
          SelectedSection(
            courseCode: s.courseCode,
            sectionId: s.sectionId,
            section: s.section,
          ),
      ];
}

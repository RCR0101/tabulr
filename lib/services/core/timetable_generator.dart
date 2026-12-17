import 'dart:math';
import 'dart:typed_data';
import '../../models/course.dart';
import '../../models/timetable_constraints.dart';
import '../../models/credit_mix.dart';
import '../../constants/app_constants.dart';
import '../../utils/datetime_utils.dart';
import 'timetable_ranker.dart';

/// Generates ranked timetable options from a set of courses and user preferences.
///
/// ## Pipeline
///
/// 1. **Cartesian product** — every clash-free mandatory combination of section
///    *timings* ([_Twins]: sections with the same hours and instructor standing
///    count once), built with per-day hour bitmasks. Thinned evenly to 10 000
///    only as a backstop. Clash-free by construction; mandatory exam clashes
///    are refused up front. See [_generateAllCombinations].
/// 2. **Shortlist** — every combination is scored with the ranker's own
///    measures ([TimetableRanker.closeness]), and the best go on. This used to
///    stop after the first 90 in product order, so the first courses' sections
///    barely varied: on 2026-27 2-1 CS none of the 156 best trade-offs that
///    existed reached the user.
/// 3. **Greedy optional insertion** — on each shortlisted combination, try
///    adding optional courses one at a time (best [_comboFitness] section combo
///    wins), respecting maxCredits. Several shortlists (priority, reverse,
///    leave-one-out) are tried so the results differ in *which* optionals they
///    fit. See [_addOptionalCourses], [_generateOptionalOrderings].
/// 4. **Deduplicate** — a section-key string set prevents identical timetables
///    generated via different orderings.
/// 5. **Prune** — the pool is trimmed to [maxTimetables] by closeness, bucketed
///    by which optionals were fitted so the emptiest weeks can't crowd out the
///    fuller ones. See [_prune].
/// 6. **Real sections** — stand-ins are swapped for real sections, spread
///    across each group so the options show different instructors. Slots
///    the Pareto-best weeks leave over alternate between next-best weeks and
///    other-instructor copies of the best. See [_withRealSections].
/// 7. **Name** — each survivor gets a descriptive name and its pros and cons.
///    The order the user sees is decided later by `TimetableRanker` (Pareto
///    tiers + TOPSIS), not here.
///
/// ## Hook points
///
/// - New user-facing ranking factor: add an axis to `TimetableRanker`, not here.
/// - New generation-time heuristic: extend [_comboFitness].
/// - New section type: extend the L/P/T branching in
///   [_generateAllCombinations].
/// Section choices plus the hours they take: one bitmask per day, bit h set
/// when hour h is taken. Partial timetables point at the partial they extend
/// instead of copying its sections, so building the product copies six ints
/// per step, not a list and a set of "day_hour" strings (which was ~95% of a
/// run: 2.6 s for a 2-1 ECE package under `flutter test`).
class _Placed {
  final _Placed? parent;
  final List<ConstraintSelectedSection> added;
  final Int32List mask;
  const _Placed(this.parent, this.added, this.mask);

  List<ConstraintSelectedSection> get sections {
    final chain = <List<ConstraintSelectedSection>>[];
    for (_Placed? p = this; p != null; p = p.parent) {
      chain.add(p.added);
    }
    return [for (final added in chain.reversed) ...added];
  }

  bool overlaps(Int32List other) {
    for (var d = 0; d < mask.length; d++) {
      if ((mask[d] & other[d]) != 0) return true;
    }
    return false;
  }

  _Placed extend(List<ConstraintSelectedSection> more, Int32List moreMask) {
    final merged = Int32List(mask.length);
    for (var d = 0; d < mask.length; d++) {
      merged[d] = mask[d] | moreMask[d];
    }
    return _Placed(this, more, merged);
  }
}

/// Sections nothing downstream can tell apart: same hours, and the same
/// standing with the user's instructor preferences. The search places one
/// stand-in per group, and [variant] swaps the real sections back in.
///
/// Searching sections directly was hopeless. BITS runs several lecture
/// sections in the same hour and many tutorials and labs in parallel, so 2-1
/// ECE was 4.1 billion section combinations but 1,536 distinct timings. The
/// product hit the 10 000 cap and was sampled. Over timings it is exhaustive,
/// and the ~6,000 options that tied for best became one option each.
class _Twins {
  final TimetableConstraints c;
  final Map<Section, List<Section>> _of = Map.identity();
  _Twins(this.c);

  /// One stand-in per group of [sections] (all one type of one course).
  List<Section> collapse(String courseCode, List<Section> sections) {
    final rankings = c.instructorRankings[courseCode];
    final groups = <String, List<Section>>{};
    for (final s in sections) {
      final who = c.preferredInstructors.contains(s.instructor)
          ? s.instructor // the "isn't available" diagnosis names each one
          : '${c.avoidedInstructors.contains(s.instructor)}'
              '${rankings?.getInstructorRank(s.instructor, s.type) ?? 0}';
      final when = s.schedule.map((e) => '${e.days.map((d) => d.index)}${e.hours}').join();
      (groups['$when|$who'] ??= []).add(s);
    }
    return [
      for (final g in groups.values) (_of[g.first] = g).first,
    ];
  }

  /// The most real sections any one stand-in in [sections] covers.
  int widest(List<ConstraintSelectedSection> sections) =>
      sections.fold(1, (m, s) => max(m, _of[s.section]?.length ?? 1));

  /// [sections] with the k-th real section of each group in place of its
  /// stand-in.
  List<ConstraintSelectedSection> variant(List<ConstraintSelectedSection> sections, int k) => [
        for (final s in sections)
          if (_of[s.section] case final g? when g.length > 1)
            ConstraintSelectedSection(
              courseCode: s.courseCode,
              sectionId: g[k % g.length].sectionId,
              section: g[k % g.length],
            )
          else
            s,
      ];
}

class TimetableGenerator {
  /// Entry point. Returns up to [maxTimetables] clash-free, scored timetables.
  /// Main-isolate budget before yielding to input and rendering. Four
  /// milliseconds leaves useful headroom even at 120/144 Hz, while periodic
  /// elapsed-time checks keep stopwatch overhead negligible.
  static const Duration _mainIsolateBudget = Duration(milliseconds: 4);

  /// Async so the UI can paint between batches. SkWasm can render on worker
  /// threads, but Flutter web does not run Dart application isolates; a custom
  /// JS worker would duplicate this domain engine and its model serialization.
  /// Time-budgeted cooperative yielding keeps one implementation responsive on
  /// web and native, including high-refresh displays.
  static Future<List<GeneratedTimetable>> generateTimetables(
    List<Course> availableCourses,
    TimetableConstraints constraints, {
    int maxTimetables = 50,
    Map<RankAxis, AxisImportance>? importance,
  }) async {
    final mandatoryCourses = availableCourses
        .where((c) => constraints.mandatoryCourses.contains(c.courseCode))
        .toList();

    if (mandatoryCourses.length != constraints.mandatoryCourses.length) {
      throw Exception('Some mandatory courses not found in available courses');
    }

    // Two mandatory courses sharing an exam slot can never produce a valid
    // combination — every candidate is rejected and the run ends in a bare "no
    // timetables found", which reads as a bug in the generator rather than a
    // clash in the offering. Name it instead.
    final examClash = _mandatoryExamClash(mandatoryCourses);
    if (examClash != null) throw Exception(examClash);

    // Chosen on the generator screen, not inferred from what happens to be
    // selected — see TimetableConstraints.creditBasis.
    final basis = constraints.creditBasis;

    final courseByCode = {
      for (final c in availableCourses) c.courseCode: c,
    };

    // Preserve user ranking order for optionals
    final optionalCourses = constraints.optionalCourses
        .map((code) => courseByCode[code])
        .whereType<Course>()
        .where((c) => c.sections.isNotEmpty)
        // A generated timetable a student cannot register for is not a result.
        // Optionals of the other basis are dropped rather than offered and
        // then refused when they try to open one.
        .where((c) => c.offersBasis(basis))
        .toList();

    final twins = _Twins(constraints);
    final allCourses = [...mandatoryCourses, ...optionalCourses];
    final allCourseIndex = {
      for (final c in allCourses) c.courseCode: c,
    };
    final optionalChoices = {
      for (final c in optionalCourses) c: _courseChoices(c, twins),
    };

    final mandatoryCredits = mandatoryCourses.fold(
        0.0, (sum, c) => sum + (c.variantOn(basis)?.amount ?? 0));

    // Every clash-free mandatory combination, scored with the ranker's own
    // measures. Clash-free by construction: the product only joins sections
    // whose hours are free, and mandatory exam clashes threw above.
    final bases = [
      for (final sections in _generateAllCombinations(mandatoryCourses, twins))
        _draft(sections, mandatoryCredits, basis, const {}),
    ];
    await Future<void>.delayed(Duration.zero);
    if (bases.isEmpty) return [];

    // With no electives the bases are the candidates. With electives, only the
    // best bases get them: insertion validates every section, so it is the
    // costly step. Measured on 2-1 CS + 3 electives: 90 bases kept 12 of the
    // pool's best trade-offs, 300 kept 18 (+110 ms), 900 still 18 — the rest
    // are the deliberately kept fewer-elective options (see [_prune]).
    var shortlist = bases;
    if (optionalCourses.isNotEmpty) {
      final score = TimetableRanker.closeness(bases, constraints, allCourses, importance: importance);
      shortlist = _best(bases, score, maxTimetables * 10);
    }

    // Generate multiple optional orderings for variety
    final optionalOrderings = _generateOptionalOrderings(optionalCourses);

    final seen = <String>{};
    final pool = <GeneratedTimetable>[];
    final batchWatch = Stopwatch()..start();

    for (final base in shortlist) {
      for (final ordering in optionalOrderings) {
        if (batchWatch.elapsed >= _mainIsolateBudget) {
          await Future<void>.delayed(Duration.zero);
          batchWatch.reset();
        }

        final result = optionalCourses.isEmpty
            ? _OptionalResult(sections: base.sections, totalCredits: mandatoryCredits, optionalCodes: const {})
            : _addOptionalCourses(
                base.sections,
                ordering,
                allCourseIndex,
                optionalChoices,
                constraints,
                mandatoryCredits,
                basis,
              );

        final key = (result.sections.map((s) => '${s.courseCode}:${s.sectionId}').toList()..sort()).join('|');
        if (!seen.add(key)) continue;
        pool.add(optionalCourses.isEmpty
            ? base
            : _draft(result.sections, result.totalCredits, basis, result.optionalCodes));
      }
    }

    final score = TimetableRanker.closeness(pool, constraints, allCourses, importance: importance);
    final picked = _prune(pool, score, maxTimetables);
    // The weeks no other pick beats on every axis. Pareto dominance ignores
    // normalisation, and closeness never puts a dominated week above the week
    // dominating it, so on the picks this matches the full pool's best tier.
    final best = Set<GeneratedTimetable>.identity()
      ..addAll(TimetableRanker.rank(picked, constraints, allCourses)
          .ranked
          .where((r) => r.tier == 1)
          .map((r) => r.timetable));
    final results = _withRealSections(picked, best, twins, maxTimetables);

    // Descriptive names, assigned together so collisions can be resolved for a
    // whole group at once (see _assignNames). Pros and cons only for the
    // survivors: they are strings for the card, not inputs to any choice.
    final names = _assignNames(results);
    for (int i = 0; i < results.length; i++) {
      final tt = results[i];
      final analysis = _analyzeTimetable(tt.sections, constraints, allCourses);
      final pros = analysis['pros'] as List<String>;
      if (tt.optionalCourseCodes.isNotEmpty) {
        pros.insert(0, 'Includes optionals: ${tt.optionalCourseCodes.join(', ')}');
      }
      results[i] = GeneratedTimetable(
        id: names[i],
        sections: tt.sections,
        pros: pros,
        cons: analysis['cons'] as List<String>,
        hoursPerDay: tt.hoursPerDay,
        totalCredits: tt.totalCredits,
        creditBasis: tt.creditBasis,
        optionalCourseCodes: tt.optionalCourseCodes,
      );
    }

    return results;
  }

  /// A candidate before naming: what the ranker measures, nothing for the card.
  static GeneratedTimetable _draft(
    List<ConstraintSelectedSection> sections,
    double credits,
    CreditBasis basis,
    Set<String> optionalCodes,
  ) =>
      GeneratedTimetable(
        id: '',
        sections: sections,
        pros: const [],
        cons: const [],
        hoursPerDay: _calculateHoursPerDay(sections),
        totalCredits: credits,
        creditBasis: basis,
        optionalCourseCodes: optionalCodes,
      );

  /// [picked] with real sections in place of stand-ins (see [_Twins]).
  ///
  /// Every [best] week is shown, option i taking the i-th section of each
  /// group so the options spread across the instructors sharing those hours.
  /// The slots left over alternate between the next-best weeks and copies of
  /// the best weeks with other sections, so a short list of best weeks is
  /// padded with both kinds of alternative rather than only one. When either
  /// runs out the other fills the rest.
  static List<GeneratedTimetable> _withRealSections(
    List<GeneratedTimetable> picked,
    Set<GeneratedTimetable> best,
    _Twins twins,
    int limit,
  ) {
    final top = [for (final t in picked) if (best.contains(t)) t];
    final rest = [for (final t in picked) if (!best.contains(t)) t];
    final rounds = picked.fold(1, (m, t) => max(m, twins.widest(t.sections)));

    final out = <GeneratedTimetable>[];
    final seen = <String>{};
    bool add(GeneratedTimetable t, int k) {
      final sections = twins.variant(t.sections, k);
      final key = (sections.map((s) => '${s.courseCode}:${s.sectionId}').toList()..sort()).join('|');
      if (out.length >= limit || !seen.add(key)) return false;
      out.add(GeneratedTimetable(
        id: t.id,
        sections: sections,
        pros: t.pros,
        cons: t.cons,
        hoursPerDay: t.hoursPerDay,
        totalCredits: t.totalCredits,
        creditBasis: t.creditBasis,
        optionalCourseCodes: t.optionalCourseCodes,
      ));
      return true;
    }

    for (final (i, t) in top.indexed) {
      add(t, i);
    }
    // Other-section copies, best weeks' first; a copy that repeats an option
    // already shown (a group smaller than the round) is skipped by add.
    Iterable<(GeneratedTimetable, int)> copies() sync* {
      for (final group in [top, rest]) {
        for (var k = 1; k < rounds; k++) {
          for (final (i, t) in group.indexed) {
            yield (t, i + k);
          }
        }
      }
    }

    final weeks = rest.indexed.iterator;
    final others = copies().iterator;
    var moreWeeks = true, moreCopies = true;
    while (out.length < limit && (moreWeeks || moreCopies)) {
      if (moreWeeks && (moreWeeks = weeks.moveNext())) {
        add(weeks.current.$2, weeks.current.$1);
      }
      while (moreCopies && (moreCopies = others.moveNext())) {
        if (add(others.current.$1, others.current.$2)) break;
      }
    }
    return out;
  }

  /// The [limit] items with the highest [score], best first.
  static List<T> _best<T>(List<T> items, List<double> score, int limit) {
    final order = List.generate(items.length, (i) => i)..sort((a, b) => score[b].compareTo(score[a]));
    return [for (final i in order.take(limit)) items[i]];
  }

  /// Trims the candidate pool to [limit], keeping options that fitted more
  /// optionals in the running.
  ///
  /// Day-shape measures can only get worse as a course is added — more hours,
  /// more gaps. Sorting the whole pool by them therefore puts the *emptiest*
  /// week on top every time, and a plain `take(limit)` handed the ranker
  /// nothing but timetables that fitted no optionals at all. That is not a
  /// preference the user expressed; it is an artefact of scoring fewer courses
  /// against more.
  ///
  /// So bucket by *which* electives made it in and round-robin across the
  /// buckets, each internally ordered by [score]. Bucketing on the set rather
  /// than the count is what makes the results list offer genuinely different
  /// electives instead of thirty section-shuffles of the same two: within one
  /// count, the score alone would keep whichever pair happened to sit best and
  /// discard every alternative pair outright.
  ///
  /// Buckets are visited largest-set-first, so the options that honour more of
  /// the request lead — but every set keeps a slot, because dropping an
  /// elective for a much better week is a trade the user is allowed to see.
  /// `TimetableRanker` decides the order actually shown.
  static List<GeneratedTimetable> _prune(
    List<GeneratedTimetable> candidates,
    List<double> score,
    int limit,
  ) {
    if (candidates.length <= limit) return candidates;

    final buckets = <String, List<GeneratedTimetable>>{};
    final fitness = <GeneratedTimetable, double>{};
    for (final (i, t) in candidates.indexed) {
      fitness[t] = score[i];
      final key = (t.optionalCourseCodes.toList()..sort()).join('|');
      buckets.putIfAbsent(key, () => []).add(t);
    }
    for (final bucket in buckets.values) {
      bucket.sort((a, b) => fitness[b]!.compareTo(fitness[a]!));
    }

    final order = buckets.keys.toList()
      ..sort((a, b) {
        final byCount = buckets[b]!.first.optionalCourseCodes.length
            .compareTo(buckets[a]!.first.optionalCourseCodes.length);
        if (byCount != 0) return byCount;
        return fitness[buckets[b]!.first]!.compareTo(fitness[buckets[a]!.first]!);
      });

    final results = <GeneratedTimetable>[];
    for (var depth = 0; results.length < limit; depth++) {
      var tookAny = false;
      for (final key in order) {
        final bucket = buckets[key]!;
        if (depth >= bucket.length) continue;
        results.add(bucket[depth]);
        tookAny = true;
        if (results.length >= limit) break;
      }
      if (!tookAny) break; // every bucket exhausted
    }
    return results;
  }

  /// The optional shortlists to try, each producing one candidate per mandatory
  /// combo. Their job is *subset* variety — different electives, not just
  /// different sections of the same ones.
  ///
  /// This used to rotate the list and call it "skip each optional". A rotation
  /// only changes priority, and priority only decides anything when something
  /// is blocked: greedy insertion adds every elective that fits whatever order
  /// it sees them in. So whenever they all fitted, all six orderings produced
  /// the identical set and dedupe collapsed them to one — every result offering
  /// the same electives.
  ///
  /// Leave-one-out is what actually varies the set. Capped at 6 (8 orderings
  /// total, near the old count) because the candidate pool is bounded: more
  /// orderings per mandatory combo means fewer distinct combos reach the pool,
  /// which trades away the section variety this is meant to complement.
  static List<List<Course>> _generateOptionalOrderings(List<Course> optionals) {
    if (optionals.isEmpty) return [optionals];
    // Even a single elective has two honest answers — with it, and the week you
    // get by dropping it.
    if (optionals.length == 1) return [optionals, const []];

    return [
      List.of(optionals), // the user's own priority order
      optionals.reversed.toList(),
      for (var skip = 0; skip < optionals.length && skip < 6; skip++)
        [
          for (var i = 0; i < optionals.length; i++)
            if (i != skip) optionals[i],
        ],
    ];
  }

  // Saturday is off for virtually every BITS timetable, so "Sat off" describes
  // nothing and can't tell two options apart. Only Mon–Fri freedom is notable.
  static const _weekdays = {DayOfWeek.M, DayOfWeek.T, DayOfWeek.W, DayOfWeek.Th, DayOfWeek.F};

  /// Traits of the week this timetable produces, most distinctive first.
  static List<String> _shapeTags(GeneratedTimetable tt) {
    final freeWeekdays = tt.hoursPerDay.entries
        .where((e) => _weekdays.contains(e.key) && e.value == 0)
        .map((e) => e.key)
        .toList();
    final daysWithClasses = tt.hoursPerDay.values.where((h) => h > 0).length;
    final maxH = tt.hoursPerDay.values.fold(0, max);

    // Earliest / latest occupied slot across the week (slot 1 = 8 AM, 6 = 1 PM).
    final allSlots = _getSlotsPerDay(tt.sections).values.expand((s) => s).toList();
    final earliest = allSlots.isEmpty ? 0 : allSlots.reduce(min);
    final latest = allSlots.isEmpty ? 0 : allSlots.reduce(max);

    final tags = <String>[];

    if (freeWeekdays.length >= 2) {
      tags.add('$daysWithClasses-day week');
    } else if (freeWeekdays.length == 1) {
      tags.add('${getDayName(freeWeekdays.first, abbreviated: true)} off');
    }

    if (earliest >= 3) {
      tags.add('late starts');
    } else if (earliest >= 2) {
      tags.add('no 8 AMs');
    }

    if (latest > 0 && latest <= 6) {
      tags.add('afternoons free');
    }

    if (maxH > 0 && maxH <= 4) {
      tags.add('light days');
    } else if (maxH >= 8) {
      tags.add('packed');
    }

    if (tt.optionalCourseCodes.isNotEmpty) {
      tags.add('+${tt.optionalCourseCodes.length} elective${tt.optionalCourseCodes.length > 1 ? 's' : ''}');
    }

    if (tags.isEmpty) tags.add('balanced');
    return tags;
  }

  /// The sections one option picked for one course, sorted.
  static List<String> _sectionIdsFor(GeneratedTimetable tt, String courseCode) {
    return tt.sections
        .where((s) => s.courseCode == courseCode)
        .map((s) => s.sectionId)
        .toList()
      ..sort();
  }

  /// Per-course descriptors of what makes each option in [group] different,
  /// keyed by option index — e.g. `{0: ['CS F111 L1', 'EEE F111 L2'], ...}`.
  ///
  /// Compares each course's *set* of chosen sections across the group. A flat
  /// set of section ids would misread a course that simply has several
  /// components — a lecture AND a tutorial — as one whose choice varies.
  /// Components common to every option are dropped: a tutorial that is the same
  /// in all of them lengthens every name equally and distinguishes nothing.
  static Map<int, List<String>> _distinguishingPicks(
    List<int> group,
    List<GeneratedTimetable> results,
  ) {
    final codes = {
      for (final i in group)
        for (final s in results[i].sections) s.courseCode,
    };

    final picks = {for (final i in group) i: <String>[]};
    for (final code in codes.toList()..sort()) {
      final perOption = {
        for (final i in group) i: _sectionIdsFor(results[i], code),
      };
      if (perOption.values.map((ids) => ids.join('+')).toSet().length == 1) {
        continue; // identical in every option — says nothing
      }
      final common = perOption.values
          .map((ids) => ids.toSet())
          .reduce((a, b) => a.intersection(b));
      for (final i in group) {
        final differing = perOption[i]!.where((id) => !common.contains(id));
        for (final id in differing) {
          picks[i]!.add('$code $id');
        }
      }
    }
    return picks;
  }

  /// Names every option in one pass.
  ///
  /// One pass rather than one-at-a-time because a collision is a property of a
  /// *set* of options: naming them in sequence let the first keep the plain
  /// shape label while the rest were pushed onto a fallback, so a group that
  /// differs only by section read as "Balanced", "Option 2", "Option 3".
  ///
  /// Sections of a course usually occupy the same slots, so options frequently
  /// share an identical week shape and shape tags alone cannot separate them.
  /// When that happens the section choice IS the difference, and naming it is
  /// both honest and actionable. Nothing falls back to a bare index: the index
  /// said nothing about the timetable, and — because the ranker reorders after
  /// naming — did not even match the position the card appeared in.
  static List<String> _assignNames(List<GeneratedTimetable> results) {
    final tags = [for (final tt in results) _shapeTags(tt)];

    final byLabel = <String, List<int>>{};
    for (var i = 0; i < results.length; i++) {
      (byLabel[tags[i].take(2).join(', ')] ??= []).add(i);
    }

    final names = List<String>.filled(results.length, '');
    for (final entry in byLabel.entries) {
      final group = entry.value;
      if (group.length == 1) {
        names[group.first] = entry.key;
        continue;
      }

      // Widening to every shape tag separates some groups on its own.
      final widened = {for (final i in group) i: tags[i].join(', ')};
      if (widened.values.toSet().length == group.length) {
        for (final i in group) {
          names[i] = widened[i]!;
        }
        continue;
      }

      // Same week shape — name them by the sections that actually differ. Two
      // are usually enough to read at a glance; widening to all of them is
      // guaranteed to separate the group, since options with an identical
      // section set were already deduplicated when the pool was built.
      //
      // "balanced" means "nothing notable about the shape", so it is dropped
      // once there is something concrete to say instead.
      final picks = _distinguishingPicks(group, results);
      final maxPicks = picks.values.fold(0, (m, p) => p.length > m ? p.length : m);
      final prefix = entry.key == 'balanced' ? <String>[] : [entry.key];

      for (final limit in {2, maxPicks}) {
        final candidate = {
          for (final i in group)
            i: [...prefix, ...picks[i]!.take(limit)].join(', '),
        };
        final unique = candidate.values.toSet().length == group.length;
        if (unique || limit == maxPicks) {
          for (final i in group) {
            names[i] = candidate[i]!;
          }
          if (unique) break;
        }
      }
    }

    return [
      for (final n in names)
        n.isEmpty ? 'Balanced' : '${n[0].toUpperCase()}${n.substring(1)}',
    ];
  }

  static _OptionalResult _addOptionalCourses(
    List<ConstraintSelectedSection> base,
    List<Course> optionalCourses,
    Map<String, Course> courseIndex,
    Map<Course, List<_Placed>> optionalChoices,
    TimetableConstraints constraints,
    double mandatoryCredits,
    CreditBasis basis,
  ) {
    var current = List<ConstraintSelectedSection>.from(base);
    double currentCredits = mandatoryCredits;
    final addedCodes = <String>{};
    final maskLen = DayOfWeek.values.length;
    final currentMask = Int32List(maskLen);
    final midSemKeys = <String>{};
    final endSemKeys = <String>{};
    final seenExamCourses = <String>{};

    for (final section in base) {
      final m = _maskOf(section.section);
      if (m != null) {
        for (var d = 0; d < maskLen; d++) {
          currentMask[d] |= m[d];
        }
      }
      if (seenExamCourses.add(section.courseCode)) {
        final course = courseIndex[section.courseCode];
        if (course?.midSemExam != null) {
          final e = course!.midSemExam!;
          midSemKeys.add('${e.date.toIso8601String()}_${e.timeSlot}');
        }
        if (course?.endSemExam != null) {
          final e = course!.endSemExam!;
          endSemKeys.add('${e.date.toIso8601String()}_${e.timeSlot}');
        }
      }
    }

    final cap = constraints.maxCredits ?? capFor(basis);

    for (final optCourse in optionalCourses) {
      // "Any N of M": stop once the requested number of optionals is in.
      if (constraints.optionalTarget != null &&
          addedCodes.length >= constraints.optionalTarget!) {
        break;
      }
      // Measured on the run's own basis: an hours course has no unit count, so
      // reading totalCredits here would score every one of them as free.
      final optAmount = optCourse.variantOn(basis)?.amount ?? 0;
      if (currentCredits + optAmount > cap) continue;

      final midKey =
          optCourse.midSemExam == null
              ? null
              : '${optCourse.midSemExam!.date.toIso8601String()}_${optCourse.midSemExam!.timeSlot}';
      final endKey =
          optCourse.endSemExam == null
              ? null
              : '${optCourse.endSemExam!.date.toIso8601String()}_${optCourse.endSemExam!.timeSlot}';
      if (midKey != null && midSemKeys.contains(midKey)) continue;
      if (endKey != null && endSemKeys.contains(endKey)) continue;

      final sectionChoices = optionalChoices[optCourse] ?? const <_Placed>[];
      _Placed? bestChoice;
      // Must be -infinity, not -1. [_comboFitness] scores the *whole* timetable
      // and is almost always negative (one gap hour already costs 1), so a -1
      // sentinel silently rejected every section of every optional on any week
      // that wasn't perfectly packed — the generator looked like it was
      // "choosing" not to fit optionals when it had never considered them.
      double bestScore = double.negativeInfinity;

      for (final choice in sectionChoices) {
        if (choice.overlaps(currentMask)) continue;
        final candidate = [...current, ...choice.sections];

        final score = _comboFitness(candidate, constraints);
        if (score > bestScore) {
          bestScore = score;
          bestChoice = choice;
        }
      }

      if (bestChoice != null) {
        current = [...current, ...bestChoice.sections];
        for (var d = 0; d < maskLen; d++) {
          currentMask[d] |= bestChoice.mask[d];
        }
        if (midKey != null) midSemKeys.add(midKey);
        if (endKey != null) endSemKeys.add(endKey);
        currentCredits += optAmount;
        addedCodes.add(optCourse.courseCode);
      }
    }

    return _OptionalResult(
      sections: current,
      totalCredits: currentCredits,
      optionalCodes: addedCodes,
    );
  }

  /// The hours a section takes, one bitmask per day; null if it has no time.
  static Int32List? _maskOf(Section section) {
    final mask = Int32List(DayOfWeek.values.length);
    var any = false;
    for (final entry in section.schedule) {
      for (final day in entry.days) {
        for (final hour in entry.hours) {
          assert(hour >= 0 && hour < 31, 'hour $hour does not fit a 32-bit mask');
          mask[day.index] |= 1 << hour;
          any = true;
        }
      }
    }
    return any ? mask : null;
  }

  /// One course's own L × P × T choices, each with the hours it takes.
  ///
  /// A component whose sections are all unscheduled contributes nothing, which
  /// leaves the course unplaceable — same outcome as before, when such a
  /// section made every combination containing it invalid.
  static List<_Placed> _courseChoices(Course course, [_Twins? twins]) {
    final byType = <SectionType, List<Section>>{};
    for (final section in course.sections) {
      (byType[section.type] ??= []).add(section);
    }
    if (twins != null) {
      byType.updateAll((_, sections) => twins.collapse(course.courseCode, sections));
    }

    var combos = [_Placed(null, const [], Int32List(DayOfWeek.values.length))];
    for (final type in SectionType.values) {
      final sections = byType[type];
      if (sections == null) continue;

      final next = <_Placed>[];
      for (final combo in combos) {
        for (final section in sections) {
          final mask = _maskOf(section);
          if (mask == null) continue; // no scheduled time — nothing to place
          if (combo.overlaps(mask)) continue; // L and P of the same course collide
          final picked = ConstraintSelectedSection(
            courseCode: course.courseCode,
            sectionId: section.sectionId,
            section: section,
          );
          next.add(combo.extend([picked], mask));
        }
      }
      if (next.isEmpty) return const [];
      combos = next;
    }

    // Flatten each choice to one link, so a partial timetable is one link per course.
    return [
      for (final c in combos)
        if (c.parent != null) _Placed(null, c.sections, c.mask),
    ];
  }

  static List<List<ConstraintSelectedSection>> _generateAllCombinations(List<Course> courses, [_Twins? twins]) {
    // One way to place nothing — the empty combination — not zero ways. The
    // difference matters only for the mandatory list: returning [] there made
    // the outer loop skip every ordering, so a run with nothing compulsory and
    // a pile of optionals (which is what trimming an overloaded timetable is)
    // came back empty. `choices.isEmpty` below is the genuine "no combinations"
    // case and still returns [].
    if (courses.isEmpty) return [const []];

    var partials = [_Placed(null, const [], Int32List(DayOfWeek.values.length))];

    for (final course in courses) {
      final choices = _courseChoices(course, twins);
      if (choices.isEmpty) return []; // course cannot be placed at all

      final next = <_Placed>[];
      for (final partial in partials) {
        for (final choice in choices) {
          // Clashing partials are dropped here rather than at the end. The cap
          // below discards whatever doesn't fit, so a partial that can never
          // become a timetable would otherwise take a slot from one that can —
          // which is how a whole first-year package (six courses, ten lab
          // sections each) came back with nothing: every survivor of the cap
          // still carried the same clashing lecture from the first course.
          if (partial.overlaps(choice.mask)) continue;
          next.add(partial.extend(choice.added, choice.mask));
        }
      }

      if (next.isEmpty) return []; // nothing clash-free left to build on
      partials = next.length > AppLimits.combinationCap
          ? _thin(next, AppLimits.combinationCap)
          : next;
    }

    return [for (final p in partials) p.sections];
  }

  /// [limit] items spread evenly across [items], rather than the first [limit].
  ///
  /// The product is built in order, so taking the front pins the courses added
  /// earliest to their first few sections — the later ones absorb the whole
  /// cut. A stride keeps every course's choices represented.
  ///
  /// ponytail: even sampling, not search. If a package ever needs a specific
  /// rare combination that the stride misses, this wants a real constraint
  /// solver, not a bigger cap.
  static List<T> _thin<T>(List<T> items, int limit) {
    final step = items.length / limit;
    return [for (var i = 0; i < limit; i++) items[(i * step).floor()]];
  }

  /// The first pair of mandatory courses that cannot share a week, whichever
  /// sections are picked — or null when the block is elsewhere.
  ///
  /// Only worth asking once a run has come back empty: it re-places every pair.
  /// "No valid timetables found" is true but useless when the cause is two
  /// courses that BITS scheduled on top of each other, which a first-year
  /// package can genuinely be.
  static (String, String)? blockingPair(
    List<Course> availableCourses,
    TimetableConstraints constraints,
  ) {
    final mandatory = availableCourses
        .where((c) => constraints.mandatoryCourses.contains(c.courseCode))
        .toList();
    for (var i = 0; i < mandatory.length; i++) {
      for (var j = i + 1; j < mandatory.length; j++) {
        if (_generateAllCombinations([mandatory[i], mandatory[j]]).isEmpty) {
          return (mandatory[i].courseCode, mandatory[j].courseCode);
        }
      }
    }
    return null;
  }

  /// The first pair of [courses] whose midsems or compres collide, phrased for
  /// the student, or null when the set is examinable as a whole.
  static String? _mandatoryExamClash(List<Course> courses) {
    final exams = <String, ExamSchedule? Function(Course)>{
      'Midsem': (c) => c.midSemExam,
      'Compre': (c) => c.endSemExam,
    };
    for (final kind in exams.entries) {
      final seen = <String, String>{};
      for (final course in courses) {
        final exam = kind.value(course);
        if (exam == null) continue;
        final key = '${exam.date.toIso8601String()}_${exam.timeSlot}';
        final other = seen[key];
        if (other != null) {
          return '${kind.key} clash: ${course.courseCode} and $other sit in the '
              'same exam slot, so no timetable can hold both. Make one optional '
              'or drop it.';
        }
        seen[key] = course.courseCode;
      }
    }
    return null;
  }

  /// Cheap internal fitness used only to pick a section combo and prune the
  /// candidate pool — never shown to the user (the ranker owns what they see).
  /// Higher is better: penalises long days, gaps, avoided slots/instructors,
  /// and out-of-window / lunch classes; rewards preferred instructors.
  static double _comboFitness(List<ConstraintSelectedSection> sections, TimetableConstraints c) {
    final hoursPerDay = _calculateHoursPerDay(sections);
    var penalty = 0.0;
    for (final h in hoursPerDay.values) {
      if (h > c.maxHoursPerDay) penalty += (h - c.maxHoursPerDay) * 5;
    }
    penalty += _calculateGapPenalty(_getSlotsPerDay(sections));

    for (final s in sections) {
      for (final entry in s.section.schedule) {
        final days = entry.days.length;
        for (final h in entry.hours) {
          if (c.earliestStartSlot != null && h < c.earliestStartSlot!) {
            penalty += 3 * days;
          }
          if (c.latestEndSlot != null && h > c.latestEndSlot!) {
            penalty += 3 * days;
          }
          if (c.protectLunchBreak && ScheduleConstants.lunchHours.contains(h)) {
            penalty += 1.5 * days;
          }
        }
      }
      if (c.avoidedInstructors.contains(s.section.instructor)) penalty += 15;
    }
    for (final avoid in c.avoidTimes) {
      for (final s in sections) {
        for (final entry in s.section.schedule) {
          if (entry.days.contains(avoid.day)) {
            penalty += entry.hours.where((h) => avoid.hours.contains(h)).length * 5;
          }
        }
      }
    }

    var bonus = 0.0;
    for (final s in sections) {
      if (c.preferredInstructors.contains(s.section.instructor)) bonus += 2;
    }
    return bonus - penalty;
  }

  static Map<DayOfWeek, List<int>> _getSlotsPerDay(List<ConstraintSelectedSection> sections) {
    final slots = <DayOfWeek, Set<int>>{};
    for (final day in DayOfWeek.values) {
      slots[day] = {};
    }
    for (final section in sections) {
      for (final entry in section.section.schedule) {
        for (final day in entry.days) {
          slots[day]!.addAll(entry.hours);
        }
      }
    }
    return slots.map((k, v) {
      final sorted = v.toList()..sort();
      return MapEntry(k, sorted);
    });
  }

  static double _calculateGapPenalty(Map<DayOfWeek, List<int>> slotsPerDay) {
    double totalGaps = 0;
    for (final slots in slotsPerDay.values) {
      if (slots.length < 2) continue;
      for (int i = 1; i < slots.length; i++) {
        final gap = slots[i] - slots[i - 1] - 1;
        if (gap > 0) totalGaps += gap;
      }
    }
    return totalGaps * 1.5;
  }

  static Map<String, dynamic> _analyzeTimetable(List<ConstraintSelectedSection> sections, TimetableConstraints constraints, List<Course> courses) {
    final pros = <String>[];
    final cons = <String>[];

    final hoursPerDay = _calculateHoursPerDay(sections);
    final slotsPerDay = _getSlotsPerDay(sections);
    final maxHours = hoursPerDay.values.reduce(max);
    final minHours = hoursPerDay.values.where((h) => h > 0).reduce(min);

    // Schedule distribution
    if (maxHours <= constraints.maxHoursPerDay) {
      pros.add('Within ${constraints.maxHoursPerDay}h/day limit');
    } else {
      cons.add('Exceeds max hours on some days');
    }

    if (maxHours - minHours <= 2) {
      pros.add('Well-balanced daily load');
    }

    // Preferred instructors
    final preferredCount = sections
        .where((s) => constraints.preferredInstructors.contains(s.section.instructor))
        .length;
    if (preferredCount > 0) {
      pros.add('$preferredCount preferred instructor(s)');
    }

    // Time conflicts
    bool hasConflicts = false;
    for (final avoidTime in constraints.avoidTimes) {
      for (final section in sections) {
        for (final scheduleEntry in section.section.schedule) {
          if (scheduleEntry.days.contains(avoidTime.day) &&
              scheduleEntry.hours.any((hour) => avoidTime.hours.contains(hour))) {
            hasConflicts = true;
            break;
          }
        }
        if (hasConflicts) break;
      }
      if (hasConflicts) break;
    }
    if (!hasConflicts && constraints.avoidTimes.isNotEmpty) {
      pros.add('Avoids all blocked time slots');
    } else if (hasConflicts) {
      cons.add('Conflicts with blocked time slots');
    }

    // Lab conflicts
    bool hasLabConflicts = false;
    for (final avoidLab in constraints.avoidLabs) {
      for (final section in sections) {
        if (section.section.type == SectionType.P) {
          for (final scheduleEntry in section.section.schedule) {
            if (scheduleEntry.days.contains(avoidLab.day) &&
                scheduleEntry.hours.any((hour) => avoidLab.hours.contains(hour))) {
              hasLabConflicts = true;
              break;
            }
          }
        }
        if (hasLabConflicts) break;
      }
      if (hasLabConflicts) break;
    }
    if (!hasLabConflicts && constraints.avoidLabs.isNotEmpty) {
      pros.add('Avoids all blocked lab slots');
    } else if (hasLabConflicts) {
      cons.add('Lab conflicts with blocked slots');
    }

    // Free days
    final freeDays = hoursPerDay.entries
        .where((e) => e.value == 0)
        .map((e) => e.key)
        .toSet();
    final daysWithClasses = hoursPerDay.values.where((hours) => hours > 0).length;

    if (constraints.freeDayPreference.isNotEmpty) {
      final matchedFreeDays = constraints.freeDayPreference
          .where((d) => freeDays.contains(d))
          .map((d) => getDayName(d, abbreviated: true))
          .toList();
      if (matchedFreeDays.isNotEmpty) {
        pros.add('Free on ${matchedFreeDays.join(', ')}');
      }
      final topPref = constraints.freeDayPreference.first;
      if (!freeDays.contains(topPref)) {
        cons.add('${getDayName(topPref, abbreviated: true)} is not free');
      }
    } else if (daysWithClasses <= 4) {
      pros.add('Compact schedule ($daysWithClasses days)');
    }

    // Gaps
    if (constraints.minimizeGaps) {
      final gapPenalty = _calculateGapPenalty(slotsPerDay);
      if (gapPenalty == 0) {
        pros.add('No idle gaps between classes');
      } else if (gapPenalty > 4) {
        cons.add('Long gaps between classes');
      }
    }

    // Lunch break
    if (constraints.protectLunchBreak) {
      bool lunchFree = true;
      for (final section in sections) {
        for (final entry in section.section.schedule) {
          if (entry.hours.any(ScheduleConstants.lunchHours.contains)) {
            lunchFree = false;
            break;
          }
        }
        if (!lunchFree) break;
      }
      if (lunchFree) {
        pros.add('Lunch break is free');
      } else {
        cons.add('Classes during lunch hours');
      }
    }

    // Time of day
    if (constraints.timeOfDayPreference == TimeOfDayPreference.morning) {
      final lateCount = sections.expand((s) => s.section.schedule)
          .expand((e) => e.hours)
          .where((h) => h >= 7)
          .length;
      if (lateCount == 0) {
        pros.add('All classes in the morning');
      } else {
        cons.add('$lateCount slot(s) in the afternoon');
      }
    } else if (constraints.timeOfDayPreference == TimeOfDayPreference.afternoon) {
      final earlyCount = sections.expand((s) => s.section.schedule)
          .expand((e) => e.hours)
          .where((h) => h <= 4)
          .length;
      if (earlyCount == 0) {
        pros.add('All classes in the afternoon');
      } else {
        cons.add('$earlyCount slot(s) in the morning');
      }
    }

    // Compre exam spread (midsems are too crammed to be useful here)
    final courseIndex = {for (final c in courses) c.courseCode: c};
    final courseCodes = sections.map((s) => s.courseCode).toSet();
    final compreDates = <DateTime>[];
    for (final code in courseCodes) {
      final course = courseIndex[code];
      if (course?.endSemExam != null) compreDates.add(course!.endSemExam!.date);
    }
    if (compreDates.length >= 2) {
      compreDates.sort();
      bool sameDay = false;
      bool backToBack = false;
      for (int i = 1; i < compreDates.length; i++) {
        final diff = compreDates[i].difference(compreDates[i - 1]).inDays;
        if (diff == 0) sameDay = true;
        if (diff == 1) backToBack = true;
      }
      if (sameDay) {
        cons.add('Multiple compres on the same day');
      } else if (backToBack) {
        cons.add('Back-to-back compre days');
      } else {
        pros.add('Compres are well-spaced');
      }
    }

    // Exam slot preference
    if (constraints.preferredMidsemSlot != null || constraints.preferredCompreSlot != null) {
      int matched = 0;
      int total = 0;
      for (final code in courseCodes) {
        final course = courseIndex[code];
        if (course == null) continue;
        if (constraints.preferredMidsemSlot != null && course.midSemExam != null) {
          total++;
          if (course.midSemExam!.timeSlot == constraints.preferredMidsemSlot) {
            matched++;
          }
        }
        if (constraints.preferredCompreSlot != null && course.endSemExam != null) {
          total++;
          if (course.endSemExam!.timeSlot == constraints.preferredCompreSlot) {
            matched++;
          }
        }
      }
      if (total > 0) {
        if (matched == total) {
          pros.add('All exams in preferred slots');
        } else if (matched > 0) {
          pros.add('$matched/$total exams in preferred slots');
        } else {
          cons.add('No exams in preferred slots');
        }
      }
    }

    return {'pros': pros, 'cons': cons};
  }

  static Map<DayOfWeek, int> _calculateHoursPerDay(List<ConstraintSelectedSection> sections) {
    final hoursPerDay = <DayOfWeek, int>{};
    
    for (final day in DayOfWeek.values) {
      hoursPerDay[day] = 0;
    }

    for (final section in sections) {
      for (final scheduleEntry in section.section.schedule) {
        for (final day in scheduleEntry.days) {
          hoursPerDay[day] = hoursPerDay[day]! + scheduleEntry.hours.length;
        }
      }
    }

    return hoursPerDay;
  }
}

class _OptionalResult {
  final List<ConstraintSelectedSection> sections;
  final double totalCredits;
  final Set<String> optionalCodes;

  _OptionalResult({
    required this.sections,
    required this.totalCredits,
    required this.optionalCodes,
  });
}
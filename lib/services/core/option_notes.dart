import 'dart:math';

import '../../models/timetable_constraints.dart';
import 'week_options.dart';

/// What a week is compared on, in the order every option lists them.
enum WeekFact {
  freeDays('most'),
  start('latest'),
  finish('earliest'),
  gaps('fewest');

  const WeekFact(this.best);

  /// What an option no other beats on this is called.
  final String best;
}

/// How one generated option differs from the rest of the list.
class OptionNotes {
  const OptionNotes({
    this.best = const {},
    this.likeOption,
    this.sameHours = false,
    this.changed = const [],
    this.cons = const [],
  });

  /// Facts no other option beats, when few enough share them to mean much.
  final Set<WeekFact> best;

  /// The earlier option this one is closest to, from 0. Null for the first.
  final int? likeOption;

  /// Whether its classes fall in exactly the same hours as [likeOption]'s.
  final bool sameHours;

  /// Its sections that [likeOption] doesn't have, and what that has instead.
  final List<({ConstraintSelectedSection now, ConstraintSelectedSection? was})>
  changed;

  /// Drawbacks that not every option has.
  final List<String> cons;
}

/// Null where a class time is unknown, so nothing can be claimed about it.
WeekShape? weekOf(GeneratedTimetable option) =>
    option.sections.isEmpty ||
            option.sections.any((s) => s.section.isUnscheduled)
        ? null
        : WeekShape.of(option.sections.map((s) => s.section));

/// Options whose courses all meet at the same hours, so only the section or
/// teacher differs: one week to a student. Each group is places in [options],
/// best first, in the order the groups first appear.
List<List<int>> sameWeeks(List<GeneratedTimetable> options) {
  final groups = <String, List<int>>{};
  for (final (i, option) in options.indexed) {
    final key =
        weekOf(option) == null
            ? 'unknown $i'
            : ([
              for (final s in option.sections)
                for (final (day, hour) in WeekShape.slotsOf(s.section))
                  '${s.courseCode}|${s.section.type.name}|${day.index}|$hour',
            ]..sort()).join(',');
    (groups[key] ??= []).add(i);
  }
  return groups.values.toList();
}

/// Drawbacks every option has: worth saying once, above the list.
Set<String> sharedCons(List<GeneratedTimetable> options) =>
    options.length < 2
        ? const {}
        : options
            .map((o) => o.cons.toSet())
            .reduce((a, b) => a.intersection(b));

/// One set of notes per option, in order.
List<OptionNotes> describeOptions(List<GeneratedTimetable> options) {
  final weeks = [for (final o in options) weekOf(o)];
  final shared = sharedCons(options);
  // Higher is further along: more free days, later start, earlier finish,
  // fewer gaps.
  int score(WeekShape w, WeekFact fact) => switch (fact) {
    WeekFact.freeDays => w.freeDays.length,
    WeekFact.start => w.earliest,
    WeekFact.finish => -w.latest,
    WeekFact.gaps => -w.gapHours,
  };
  final range = {
    for (final fact in WeekFact.values)
      fact: [for (final w in weeks.nonNulls) score(w, fact)]..sort(),
  };
  final keys = [
    for (final o in options)
      {for (final s in o.sections) '${s.courseCode}|${s.sectionId}'},
  ];
  final hours = [
    for (final o in options)
      {
        for (final s in o.sections)
          for (final (day, hour) in WeekShape.slotsOf(s.section))
            day.index * 100 + hour,
      },
  ];
  bool sameHours(int a, int b) =>
      weeks[a] != null &&
      weeks[b] != null &&
      hours[a].length == hours[b].length &&
      hours[a].containsAll(hours[b]);

  return [
    for (final (i, option) in options.indexed)
      () {
        // Look-alikes first: an identical week is the hardest to tell apart.
        // ponytail: compares every pair, fine for the generator's 50 options.
        int? like;
        var fewest = 1 << 30;
        for (var j = 0; j < i; j++) {
          final distance =
              keys[i].difference(keys[j]).length + (sameHours(i, j) ? 0 : 1000);
          if (distance < fewest) (like, fewest) = (j, distance);
        }
        final week = weeks[i];
        return OptionNotes(
          best: {
            if (week != null)
              for (final fact in WeekFact.values)
                if (range[fact]!.where((s) => s == range[fact]!.last).length <=
                        max(1, options.length ~/ 3) &&
                    range[fact]!.length > 1 &&
                    score(week, fact) == range[fact]!.last)
                  fact,
          },
          likeOption: like,
          sameHours: like != null && fewest < 1000,
          changed: [
            if (like != null)
              for (final s in option.sections)
                if (!keys[like].contains('${s.courseCode}|${s.sectionId}'))
                  (
                    now: s,
                    was:
                        options[like].sections
                            .where(
                              (o) =>
                                  o.courseCode == s.courseCode &&
                                  o.section.type == s.section.type,
                            )
                            .firstOrNull,
                  ),
          ],
          cons: [
            for (final con in option.cons)
              if (!shared.contains(con)) con,
          ],
        );
      }(),
  ];
}

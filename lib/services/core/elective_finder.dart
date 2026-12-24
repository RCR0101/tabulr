import 'dart:math';

import '../../models/course.dart';
import '../../models/credit_mix.dart';
import '../../models/elective_pool.dart';
import '../../models/timetable.dart';
import 'elective_fit.dart';
import 'week_options.dart';

/// A whole week with the electives asked for in it.
class ElectiveWeek {
  ElectiveWeek(this.electives, this.sections)
    : shape = WeekShape.of(sections.map((s) => s.section));

  final List<(ElectivePool, Course)> electives;
  final List<SelectedSection> sections;
  final WeekShape shape;
}

/// [weeks], or the reason there are none.
typedef ElectiveSearch = ({List<ElectiveWeek> weeks, String? problem});

abstract final class ElectiveFinder {
  /// Mixes of electives tried when there are too many to try them all.
  static const _mixes = 500;

  /// Weeks tried for one mix, when the student said what they want of one.
  static const _weeksPerMix = 20;
  static const shown = 12;

  /// Weeks holding [want] electives from each pool, drawn from [pools]. They
  /// are ordered by [wishes] alone; without any, by how many are shortlisted.
  /// [load] is what the timetable already counts to. Null once [cancelled].
  static Future<ElectiveSearch?> find({
    required ElectiveFit fit,
    required Map<ElectivePool, List<Course>> pools,
    required Map<ElectivePool, int> want,
    required List<Course> catalog,
    required CreditBasis basis,
    required double load,
    Set<WeekWish> wishes = const {},
    Set<String> shortlist = const {},
    required bool Function() cancelled,
  }) async {
    final clock = Stopwatch()..start();
    Future<bool> breathe() async {
      if (clock.elapsedMilliseconds > 8) {
        await Future<void>.delayed(Duration.zero);
        clock.reset();
      }
      return !cancelled();
    }

    ElectiveSearch none(String problem) => (weeks: const [], problem: problem);
    double amount(Course c) => c.variantOn(basis)?.amount ?? 0;

    final byCode = {
      for (final c in catalog) c.courseCode: c,
    };
    final before = {for (final s in fit.selected) s.courseCode};
    double added(List<SelectedSection> week) =>
        ({for (final s in week) s.courseCode}..removeAll(before)).fold(
          0.0,
          (sum, code) => sum + amount(byCode[code]!),
        );

    final asked = [
      for (final pool in ElectivePool.values)
        if ((want[pool] ?? 0) > 0) pool,
    ];
    if (asked.isEmpty) return none('Choose how many electives you want.');

    final open = <ElectivePool, List<Course>>{};
    for (final pool in asked) {
      final fits = <Course>[];
      for (final c in pools[pool] ?? const <Course>[]) {
        if (!await breathe()) return null;
        if (!fit.isOnTimetable(c) &&
            c.offersBasis(basis) &&
            fit.blockedBy(c) == null) {
          fits.add(c);
        }
      }
      if (fits.length < want[pool]!) {
        return none(
          fits.isEmpty
              ? 'No ${pool.short} fits your week.'
              : 'Only ${fits.length} ${pool.short}'
                  '${fits.length == 1 ? ' fits' : 's fit'} your week.',
        );
      }
      open[pool] = fits;
    }

    var tooHeavy = false;
    final weeks = <ElectiveWeek>[];
    for (final mix in _mixesOf(asked, open, want, shortlist)) {
      if (!await breathe()) return null;
      final options = [
        for (final sections in fit.weeks(
          [for (final (_, c) in mix) c],
          limit: wishes.isEmpty ? 1 : _weeksPerMix,
          comCodeOf: (c) => c.variantOn(basis)?.comCode,
        ))
          if (load + added(sections) <= capFor(basis))
            ElectiveWeek(mix, sections)
          else
            null,
      ];
      if (options.contains(null)) tooHeavy = true;
      options.removeWhere((w) => w == null);
      if (options.isEmpty) continue;
      int lean(ElectiveWeek w) =>
          wishes.fold(0, (sum, wish) => sum + w.shape.lean(wish));
      weeks.add(
        options.nonNulls.reduce((a, b) => lean(b) > lean(a) ? b : a),
      );
    }
    if (weeks.isEmpty) {
      return none(
        tooHeavy
            ? 'That many electives would go over the '
                '${capFor(basis).toInt()} ${basis.label} limit.'
            : 'Each of them fits alone, but not together. Try fewer.',
      );
    }
    return (weeks: _pick(weeks, wishes, shortlist), problem: null);
  }

  /// Every mix, or [_mixes] different ones when there are more. Shortlisted
  /// courses are drawn half the time so they aren't lost among the rest.
  static Iterable<List<(ElectivePool, Course)>> _mixesOf(
    List<ElectivePool> asked,
    Map<ElectivePool, List<Course>> open,
    Map<ElectivePool, int> want,
    Set<String> shortlist,
  ) sync* {
    var total = 1.0;
    for (final pool in asked) {
      for (var i = 0; i < want[pool]!; i++) {
        total *= (open[pool]!.length - i) / (i + 1);
      }
    }
    if (total <= _mixes) {
      Iterable<List<(ElectivePool, Course)>> from(int p, int start, int n) sync* {
        if (p == asked.length) {
          yield const [];
          return;
        }
        final pool = asked[p];
        if (n == 0) {
          yield* from(p + 1, 0, p + 1 < asked.length ? want[asked[p + 1]]! : 0);
          return;
        }
        for (var i = start; i <= open[pool]!.length - n; i++) {
          for (final rest in from(p, i + 1, n - 1)) {
            yield [(pool, open[pool]![i]), ...rest];
          }
        }
      }

      for (final mix in from(0, 0, want[asked.first]!)) {
        if (_distinct(mix)) yield mix;
      }
      return;
    }

    // The same request gives the same weeks every time.
    final random = Random(7);
    final seen = <String>{};
    for (var tries = 0; tries < _mixes * 3 && seen.length < _mixes; tries++) {
      final mix = <(ElectivePool, Course)>[];
      for (final pool in asked) {
        final all = [...open[pool]!];
        for (var i = 0; i < want[pool]!; i++) {
          final starred = [
            for (final c in all)
              if (shortlist.contains(c.courseCode)) c,
          ];
          final from = starred.isNotEmpty && random.nextBool() ? starred : all;
          final c = from[random.nextInt(from.length)];
          all.remove(c);
          mix.add((pool, c));
        }
      }
      final key = [for (final (_, c) in mix) c.courseCode]..sort();
      if (_distinct(mix) && seen.add(key.join('|'))) yield mix;
    }
  }

  /// A dual degree can find one course in two pools.
  static bool _distinct(List<(ElectivePool, Course)> mix) =>
      {for (final (_, c) in mix) c.courseCode}.length == mix.length;

  /// The [shown] weeks to offer. No elective takes more than a third of them
  /// while others are left, so there is a real choice.
  static List<ElectiveWeek> _pick(
    List<ElectiveWeek> weeks,
    Set<WeekWish> wishes,
    Set<String> shortlist,
  ) {
    // Each wish counts the same, whatever it is measured in.
    final score = {for (final w in weeks) w: 0.0};
    for (final wish in wishes) {
      final leans = [for (final w in weeks) w.shape.lean(wish)];
      final low = leans.reduce(min), high = leans.reduce(max);
      if (low == high) continue;
      for (final w in weeks) {
        score[w] = score[w]! + (w.shape.lean(wish) - low) / (high - low);
      }
    }
    int starred(ElectiveWeek w) =>
        w.electives.where((e) => shortlist.contains(e.$2.courseCode)).length;
    final order = {for (final (i, w) in weeks.indexed) w: i};
    final sorted = [...weeks]..sort((a, b) {
      final byScore = score[b]!.compareTo(score[a]!);
      if (byScore != 0) return byScore;
      final byStar = starred(b).compareTo(starred(a));
      return byStar != 0 ? byStar : order[a]!.compareTo(order[b]!);
    });

    final uses = <String, int>{};
    final first = <ElectiveWeek>[], later = <ElectiveWeek>[];
    for (final w in sorted) {
      final codes = [for (final (_, c) in w.electives) c.courseCode];
      if (codes.any((c) => (uses[c] ?? 0) >= shown ~/ 3)) {
        later.add(w);
        continue;
      }
      first.add(w);
      for (final c in codes) {
        uses[c] = (uses[c] ?? 0) + 1;
      }
    }
    final kept = [...first, ...later].take(shown).toSet();
    return [
      for (final w in sorted)
        if (kept.contains(w)) w,
    ];
  }
}

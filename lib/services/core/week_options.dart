import 'dart:math';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';

/// The facts of a week, from its class hours alone. None of them is good or bad
/// here: some students want one long stretch, others want breaks.
class WeekShape {
  WeekShape._(this.hours, this.doubleBooked);

  factory WeekShape.of(Iterable<Section> sections) {
    final hours = {for (final day in DayOfWeek.values) day: <int>{}};
    var doubleBooked = 0;
    for (final section in sections) {
      for (final (day, hour) in slotsOf(section)) {
        if (!hours[day]!.add(hour)) doubleBooked++;
      }
    }
    return WeekShape._(hours, doubleBooked);
  }

  static Set<(DayOfWeek, int)> slotsOf(Section section) => {
    for (final entry in section.schedule)
      for (final day in entry.days)
        for (final hour in entry.hours) (day, hour),
  };

  final Map<DayOfWeek, Set<int>> hours;

  /// Hours with a second class on top of the first.
  final int doubleBooked;

  int get classHours => hours.values.fold(0, (sum, h) => sum + h.length);

  Iterable<DayOfWeek> _where(bool Function(Set<int> hours) test) =>
      DayOfWeek.values.where((day) => test(hours[day]!));

  late final Set<DayOfWeek> earlyDays =
      _where((h) => h.contains(ScheduleConstants.firstHour)).toSet();

  late final Set<DayOfWeek> freeDays = _where((h) => h.isEmpty).toSet();

  late final Set<DayOfWeek> noLunchDays =
      _where((h) => h.containsAll(ScheduleConstants.lunchHours)).toSet();

  /// The first and last class hours of the week, on whichever day. Zero when
  /// there are none.
  late final int earliest = _all.isEmpty ? 0 : _all.reduce(min);
  late final int latest = _all.isEmpty ? 0 : _all.reduce(max);
  late final Set<int> _all = {for (final h in hours.values) ...h};

  /// Free hours between two classes, lunchtime included.
  Set<int> gapsOn(DayOfWeek day) {
    final h = hours[day]!;
    if (h.isEmpty) return const {};
    final sorted = h.toList()..sort();
    return {
      for (var x = sorted.first + 1; x < sorted.last; x++)
        if (!h.contains(x)) x,
    };
  }

  late final int gapHours = DayOfWeek.values.fold(
    0,
    (sum, day) => sum + gapsOn(day).length,
  );

  /// Most classes in a row on any one day.
  late final int longestRun = DayOfWeek.values.fold(0, (best, day) {
    var run = 0;
    for (var x = 1; x <= 12; x++) {
      run = hours[day]!.contains(x) ? run + 1 : 0;
      if (run > best) best = run;
    }
    return best;
  });

  /// Separate breaks between classes, however long each one is.
  late final int breaks = DayOfWeek.values.fold(0, (sum, day) {
    final gaps = gapsOn(day);
    return sum + gaps.where((x) => !gaps.contains(x - 1)).length;
  });

  /// How far before 11 AM each day starts, added up.
  late final int _early = hours.values.fold(
    0,
    (sum, h) => sum + (h.isEmpty ? 0 : max(0, 4 - h.reduce(min))),
  );

  /// How far past noon each day runs, added up.
  late final int _late = hours.values.fold(
    0,
    (sum, h) => sum + (h.isEmpty ? 0 : max(0, h.reduce(max) - 4)),
  );

  /// How far the week leans towards [wish], higher being further. Only means
  /// something beside another week's. Instructors aren't part of its shape.
  int lean(WeekWish wish) => switch (wish) {
    WeekWish.startLater => -_early,
    WeekWish.finishEarlier => -_late,
    WeekWish.fewerGaps => -gapHours,
    WeekWish.moreBreaks => breaks,
    WeekWish.freeDays => freeDays.length,
    WeekWish.freeLunch => -noLunchDays.length,
    WeekWish.sameInstructor => 0,
  };

  /// "8 AM to 2 PM", or "free".
  String spanOf(DayOfWeek day) {
    final h = hours[day]!;
    if (h.isEmpty) return 'free';
    return '${clock(h.reduce(min))} to ${clock(h.reduce(max) + 1)}';
  }

  /// Slot 1 is 8 AM.
  static String clock(int slot) {
    final hour = slot + 7;
    return '${(hour - 1) % 12 + 1} ${hour < 12 ? 'AM' : 'PM'}';
  }
}

/// Something a student may want from their week. Nothing is assumed: options
/// are only ranked by the ones they picked.
enum WeekWish {
  startLater('Start later'),
  finishEarlier('Finish earlier'),
  fewerGaps('Fewer gaps'),
  moreBreaks('More breaks'),
  freeDays('Free days'),
  freeLunch('Time for lunch'),
  sameInstructor('Keep my instructors');

  const WeekWish(this.label);
  final String label;

  /// The wish this one contradicts, if any.
  WeekWish? get opposite => switch (this) {
    fewerGaps => moreBreaks,
    moreBreaks => fewerGaps,
    _ => null,
  };
}

/// Another section the student could be in, and how the week would differ.
class WeekOption {
  const WeekOption({
    required this.course,
    required this.from,
    required this.to,
    required this.changes,
    required this.effect,
  });

  final Course course;
  final Section from;
  final Section to;

  /// What would be different, as "now (was before)". Facts, not verdicts.
  final List<String> changes;

  /// Per wish: above zero moves the week towards it, below zero away.
  final Map<WeekWish, int> effect;

  Iterable<WeekWish> towards(Set<WeekWish> wishes) =>
      WeekWish.values.where((w) => wishes.contains(w) && effect[w]! > 0);

  Iterable<WeekWish> against(Set<WeekWish> wishes) =>
      WeekWish.values.where((w) => wishes.contains(w) && effect[w]! < 0);
}

abstract final class WeekOptions {
  /// Every other section that fits the week, in timetable order.
  ///
  /// Exams belong to the course, so no switch here can change them.
  // ponytail: one switch at a time. Moves that only pay off as a pair are the
  // generator's job; search pairs here if students ask for them.
  static List<WeekOption> find(
    List<SelectedSection> selected,
    List<Course> courses,
  ) {
    final before = WeekShape.of(selected.map((s) => s.section));
    final byCode = {for (final c in courses) c.courseCode: c};
    final options = <WeekOption>[];

    for (final current in selected) {
      final course = byCode[current.courseCode];
      if (course == null || current.section.isUnscheduled) continue;
      final taken = {
        for (final s in selected)
          if (!identical(s, current)) ...WeekShape.slotsOf(s.section),
      };
      for (final option in course.sections) {
        if (option.type != current.section.type ||
            option.sectionId == current.sectionId ||
            option.isUnscheduled ||
            WeekShape.slotsOf(option).any(taken.contains)) {
          continue;
        }
        final after = WeekShape.of([
          for (final s in selected)
            identical(s, current) ? option : s.section,
        ]);
        options.add(_compare(course, current.section, option, before, after));
      }
    }
    return options;
  }

  /// The [options] that move the week towards [wishes], closest first. Every
  /// wish counts the same: one met and one worsened cancel out.
  static List<WeekOption> matching(
    List<WeekOption> options,
    Set<WeekWish> wishes,
  ) {
    int net(WeekOption o) =>
        o.towards(wishes).length - o.against(wishes).length;
    int size(WeekOption o) => wishes.fold(0, (sum, w) => sum + o.effect[w]!);
    final order = {for (final (i, o) in options.indexed) o: i};
    return options.where((o) => o.towards(wishes).isNotEmpty).toList()
      ..sort((a, b) {
        final byNet = net(b).compareTo(net(a));
        if (byNet != 0) return byNet;
        final bySize = size(b).compareTo(size(a));
        return bySize != 0 ? bySize : order[a]!.compareTo(order[b]!);
      });
  }

  static WeekOption _compare(
    Course course,
    Section from,
    Section to,
    WeekShape before,
    WeekShape after,
  ) {
    // Days that change the same way share a line.
    final spans = <String, List<DayOfWeek>>{};
    for (final day in DayOfWeek.values) {
      final now = after.spanOf(day);
      final was = before.spanOf(day);
      if (now != was) spans.putIfAbsent('$now (was $was)', () => []).add(day);
    }
    String lunch(Set<DayOfWeek> none) =>
        none.isEmpty ? 'free every day' : 'in class on ${_names(none)}';
    String who(Section s) =>
        s.instructor.trim().isEmpty ? 'not listed' : s.instructor.trim();
    final sameInstructor = who(from).toLowerCase() == who(to).toLowerCase();
    final named = from.instructor.trim().isNotEmpty;
    final slots = WeekShape.slotsOf(to);
    final was = WeekShape.slotsOf(from);
    final sameTimes = slots.length == was.length && slots.containsAll(was);

    return WeekOption(
      course: course,
      from: from,
      to: to,
      changes: [
        if (after.doubleBooked < before.doubleBooked)
          after.doubleBooked == 0
              ? 'Clash: gone'
              : 'Clash hours: ${after.doubleBooked} '
                  '(was ${before.doubleBooked})',
        if (sameTimes) 'Same days and times',
        for (final MapEntry(key: text, value: days) in spans.entries)
          '${_names(days.toSet())}: $text',
        if (after.gapHours != before.gapHours)
          'Gaps: ${after.gapHours} '
              '${after.gapHours == 1 ? 'hour' : 'hours'} (was ${before.gapHours})',
        if (after.noLunchDays.length != before.noLunchDays.length ||
            !after.noLunchDays.containsAll(before.noLunchDays))
          'Lunch: ${lunch(after.noLunchDays)}',
        if (!sameInstructor) 'Instructor: ${who(to)} (was ${who(from)})',
      ],
      effect: {
        for (final wish in WeekWish.values)
          wish: after.lean(wish) - before.lean(wish),
        WeekWish.sameInstructor:
            !named
                ? 0
                : sameInstructor
                ? 1
                : -1,
      },
    );
  }

  static String _names(Set<DayOfWeek> days) {
    final names = [
      for (final d in DayOfWeek.values)
        if (days.contains(d)) DayConstants.shortLabels[d.index],
    ];
    if (names.length < 3) return names.join(' and ');
    return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
  }
}

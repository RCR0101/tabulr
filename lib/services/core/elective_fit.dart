import '../../models/course.dart';
import '../../models/timetable.dart';
import 'clash_detector.dart';

/// One component of one course, such as "CS F211's tutorials", with a choice of
/// section still to make.
class _Component {
  _Component(this.course, this.type, Iterable<Section> sections) {
    final seen = <String>{};
    for (final s in sections) {
      final hours = _hoursOf(s);
      // ponytail: sections at the same hours count as one, so a week shows the
      // first of them; the student can switch to another in the editor.
      if (seen.add(hours.join(','))) choices.add((s, hours));
    }
  }

  final Course course;
  final SectionType type;
  final List<(Section, List<int>)> choices = [];

  String get name => switch (type) {
    SectionType.L => 'lecture',
    SectionType.T => 'tutorial',
    SectionType.P => 'lab',
  };
}

/// A section's hours, one bitmask per day.
List<int> _hoursOf(Section section) {
  final days = List.filled(DayOfWeek.values.length, 0);
  for (final entry in section.schedule) {
    for (final day in entry.days) {
      for (final hour in entry.hours) {
        days[day.index] |= 1 << hour;
      }
    }
  }
  return days;
}

bool _overlap(List<int> a, List<int> b) {
  for (var d = 0; d < a.length; d++) {
    if (a[d] & b[d] != 0) return true;
  }
  return false;
}

List<_Component> _componentsOf(Course course, [Set<SectionType> but = const {}]) => [
  for (final type in SectionType.values)
    if (!but.contains(type) && course.sections.any((s) => s.type == type))
      _Component(course, type, course.sections.where((s) => s.type == type)),
];

/// What can be taken beside a timetable and the core courses still to go on it.
/// Every section is tried together, so a course fits only if a whole week
/// exists with it in.
class ElectiveFit {
  /// Each of [core] is one requirement: the courses that meet it, any one of
  /// which will do.
  ElectiveFit({
    required Iterable<List<Course>> core,
    required this.selected,
    required List<Course> catalog,
  }) {
    final codes = {for (final s in selected) s.courseCode};
    var picks = <List<Course>>[const []];
    for (final options in core) {
      if (options.any((c) => codes.contains(c.courseCode))) continue;
      final next = [
        for (final pick in picks)
          for (final c in options) [...pick, c],
      ];
      // ponytail: past 16 ways to choose, later requirements use their first
      // course; no branch comes near that.
      picks =
          next.length <= 16
              ? next
              : [for (final pick in picks) [...pick, options.first]];
    }
    final byCode = {for (final c in catalog) c.courseCode: c};
    _plans = [for (final pick in picks) _Plan(pick, selected, byCode)];
    final fewest = _plans
        .map((p) => p.leftOut.length)
        .reduce((a, b) => a < b ? a : b);
    _plans.removeWhere((p) => p.leftOut.length > fewest);
  }

  final List<SelectedSection> selected;

  /// One per way to meet the either-or requirements.
  late final List<_Plan> _plans;

  /// Core courses with no room beside the rest.
  List<Course> get leftOut => _plans.first.leftOut;

  bool isOnTimetable(Course course) => _plans.first.isOnTimetable(course);

  /// Why [course] can't be taken, or null when it can.
  String? blockedBy(Course course) {
    String? reason;
    for (final plan in _plans) {
      final blocked = plan.blockedBy(course);
      if (blocked == null) return null;
      reason ??= blocked;
    }
    return reason;
  }

  /// Up to [limit] whole weeks: the timetable, the core courses left to add and
  /// [extra]. [comCodeOf] says which printing of a course to take.
  List<List<SelectedSection>> weeks(
    List<Course> extra, {
    int limit = 1,
    int? Function(Course course)? comCodeOf,
  }) {
    final codes = {for (final c in extra) c.courseCode};
    final found = <List<SelectedSection>>[];
    for (final plan in _plans) {
      if (plan._placed.any((c) => codes.contains(c.courseCode))) continue;
      found.addAll(plan.weeks(extra, limit - found.length, comCodeOf));
      if (found.length >= limit) break;
    }
    return found;
  }

  /// "Midsem" or "Compre" when [a] and [b] sit an exam at the same time.
  static String? examClash(Course a, Course b) {
    if (a.courseCode == b.courseCode) return null;
    bool same(ExamSchedule? x, ExamSchedule? y) =>
        x != null && y != null && ClashDetector.examDatesConflict(x, y);
    if (same(a.midSemExam, b.midSemExam)) return 'Midsem';
    if (same(a.endSemExam, b.endSemExam)) return 'Compre';
    return null;
  }
}

class _Plan {
  _Plan(List<Course> core, this.selected, Map<String, Course> byCode) {
    final chosen = <String, Set<SectionType>>{};
    for (final s in selected) {
      (chosen[s.courseCode] ??= {}).add(s.section.type);
      final hours = _hoursOf(s.section);
      for (var d = 0; d < _taken.length; d++) {
        _taken[d] |= hours[d];
      }
    }
    _onTimetable = chosen.keys.toSet();

    final all = {
      for (final code in chosen.keys)
        if (byCode[code] case final c?) c.courseCode: c,
      for (final c in core) c.courseCode: c,
    };
    _examined = all.values.toList();
    for (final course in all.values) {
      final open = _componentsOf(course, chosen[course.courseCode] ?? const {});
      if (open.isEmpty) continue;
      // Core courses that can't all sit together can't rule on anything else.
      final sitsWithAnother =
          !_onTimetable.contains(course.courseCode) &&
          _examined.any(
            (o) =>
                (_onTimetable.contains(o.courseCode) || _placed.contains(o)) &&
                ElectiveFit.examClash(course, o) != null,
          );
      if (!sitsWithAnother && _search([..._open, ...open], limit: 1).isNotEmpty) {
        _open.addAll(open);
        _placed.add(course);
      } else {
        leftOut.add(course);
      }
    }
  }

  final List<SelectedSection> selected;

  final List<Course> leftOut = [];

  final List<int> _taken = List.filled(DayOfWeek.values.length, 0);
  late final Set<String> _onTimetable;
  late final List<Course> _examined;
  final List<_Component> _open = [];
  final List<Course> _placed = [];

  bool isOnTimetable(Course course) => _onTimetable.contains(course.courseCode);

  String? blockedBy(Course course) {
    // One of the core courses already has its place, and can't clash with itself.
    if (isOnTimetable(course) || _placed.any((c) => c.courseCode == course.courseCode)) return null;
    for (final other in _examined) {
      if (ElectiveFit.examClash(course, other) case final exam?) {
        return '$exam clashes with ${other.courseCode}';
      }
    }

    final mine = _componentsOf(course);
    for (final part in mine) {
      if (part.choices.any((c) => !_overlap(c.$2, _taken))) continue;
      final with_ = {
        for (final s in selected)
          if (part.choices.any((c) => _overlap(c.$2, _hoursOf(s.section))))
            s.courseCode,
      };
      return '${_every(course, part)} ${with_.join(' and ')}';
    }
    if (_search([..._open, ...mine], limit: 1).isNotEmpty) return null;

    for (final part in mine) {
      for (final core in _open) {
        if (part.choices.every(
          (a) => core.choices.every((b) => _overlap(a.$2, b.$2)),
        )) {
          return '${_every(course, part)} every ${core.name} of '
              '${core.course.courseCode}';
        }
      }
    }
    return _open.isEmpty
        ? 'Its own sections clash with each other or your timetable'
        : 'No mix of sections leaves room for this and all your core courses';
  }

  static String _every(Course course, _Component part) =>
      course.sections.where((s) => s.type == part.type).length == 1
          ? 'Its only ${part.name} clashes with'
          : 'Every ${part.name} clashes with';

  List<List<SelectedSection>> weeks(
    List<Course> extra,
    int limit,
    int? Function(Course course)? comCodeOf,
  ) {
    for (var i = 0; i < extra.length; i++) {
      if (extra.skip(i + 1).any((o) => ElectiveFit.examClash(extra[i], o) != null)) {
        return const [];
      }
      if (_examined.any((o) => ElectiveFit.examClash(extra[i], o) != null)) {
        return const [];
      }
    }
    return [
      for (final week in _search([
        ..._open,
        for (final c in extra) ..._componentsOf(c),
      ], limit: limit))
        [
          ...selected,
          for (final (part, section) in week)
            SelectedSection(
              courseCode: part.course.courseCode,
              sectionId: section.sectionId,
              section: section,
              comCode: comCodeOf?.call(part.course),
            ),
        ],
    ];
  }

  /// Depth first, always settling the component with the fewest sections left.
  List<List<(_Component, Section)>> _search(
    List<_Component> parts, {
    required int limit,
  }) {
    final found = <List<(_Component, Section)>>[];
    final taken = [..._taken];
    final picked = <(_Component, Section)>[];
    final left = [...parts];

    void step() {
      if (left.isEmpty) {
        found.add([...picked]);
        return;
      }
      var tightest = 0;
      var fewest = 1 << 30;
      for (final (i, part) in left.indexed) {
        var n = 0;
        for (final (_, hours) in part.choices) {
          if (!_overlap(hours, taken)) n++;
        }
        if (n == 0) return;
        if (n < fewest) {
          fewest = n;
          tightest = i;
        }
      }
      final part = left.removeAt(tightest);
      for (final (section, hours) in part.choices) {
        if (_overlap(hours, taken)) continue;
        for (var d = 0; d < taken.length; d++) {
          taken[d] |= hours[d];
        }
        picked.add((part, section));
        step();
        picked.removeLast();
        for (var d = 0; d < taken.length; d++) {
          taken[d] &= ~hours[d];
        }
        if (found.length >= limit) break;
      }
      left.insert(tightest, part);
    }

    step();
    return found;
  }
}

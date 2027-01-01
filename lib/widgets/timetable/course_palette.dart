import 'dart:math' show min;

import 'package:flutter/material.dart';

import '../../models/app_theme.dart';
import '../../models/timetable.dart';
import '../../utils/colour_distance.dart';
import '../../utils/course_code.dart';
import '../../utils/design_constants.dart';
import 'course_colour_scope.dart';

/// Resolve colours for the whole week before drawing any of its courses.
class CoursePalette {
  CoursePalette._(this._colors, this._hues, this._surface, this._choices);

  final List<Color> _colors;
  final List<double> _hues;
  final Color _surface;
  final Map<String, int> _choices;
  final _slots = <String, int>{};
  final _usedColors = <int>{};

  factory CoursePalette.of(BuildContext context) =>
      CoursePalette.forCourses(context, const []);

  /// [distinct] keeps new courses off colours that look like another's. Leave
  /// it off for a saved week, which would change colour under its owner.
  factory CoursePalette.forCourses(
    BuildContext context,
    Iterable<String> courseCodes, {
    Map<String, int>? choices,
    Map<String, CourseSwatch> retained = const {},
    bool distinct = false,
  }) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final colors = AppDesign.timetableColors(context);
    final hues = theme.extension<TimetableTheme>()?.referenceHues;
    final palette = CoursePalette._(
      [for (final color in colors) readableAccent(color, surface)],
      hues?.toList() ?? [for (final color in colors) HSLColor.fromColor(color).hue],
      surface,
      choices == null ? WeekStyle.of(context)?.byCode ?? const {} : {
        for (final e in choices.entries) normalizeCourseCode(e.key): e.value,
      },
    );
    // Break ties by code, independent of selection order or comparison side.
    final keys = courseCodes.map(normalizeCourseCode).toSet().toList()..sort();
    // Only an explicit preference change can displace an existing course.
    for (final key in keys) {
      final old = retained[key];
      if (old != null && old.preference != palette._choices[key]) {
        palette._reserve(key, palette._choices[key]);
      }
    }
    for (final key in keys) {
      final old = retained[key];
      if (old == null || old.preference != palette._choices[key]) continue;
      while (palette._colors.length <= old.slot && old.slot < 256) {
        palette._extend();
      }
      palette._reserve(key, old.slot);
    }
    for (final key in keys) {
      palette._reserve(key, palette._choices[key]);
    }
    // Give every default a chance before a displaced course takes its slot.
    for (final key in keys) {
      if (distinct) {
        palette._reserveDistinct(key);
      } else {
        palette._reserve(key, _slot(key));
      }
    }
    for (final key in keys) {
      if (!palette._slots.containsKey(key)) palette._assignFree(key);
    }
    return palette;
  }

  factory CoursePalette.forSections(
    BuildContext context,
    Iterable<SelectedSection> sections, {
    Iterable<String> extraCodes = const [],
    Map<String, int>? choices,
    Map<String, CourseSwatch> previous = const {},
    bool distinct = false,
  }) => CoursePalette.forCourses(
    context,
    [...sections.map((s) => s.courseCode), ...extraCodes],
    choices: choices,
    distinct: distinct,
    retained: {
      ...previous,
      for (final s in sections)
        if (s.swatch != null) normalizeCourseCode(s.courseCode): s.swatch!,
    },
  );

  // A comparison has no single owning week. Resolve both sides together.
  factory CoursePalette.comparison(BuildContext context, Iterable<SelectedSection> sections) =>
      CoursePalette.forCourses(context, sections.map((s) => s.courseCode));

  Map<String, CourseSwatch> get assignments => {
    for (final entry in _slots.entries)
      entry.key: (slot: entry.value, preference: _choices[entry.key]),
  };

  /// Capture the result on successful edits, before the draft is written.
  static void preserveOnEdit(
    BuildContext context,
    List<SelectedSection> before,
    List<SelectedSection> after, {
    Map<String, int>? choices,
  }) {
    if (after.isEmpty) return;
    final previous = CoursePalette.forSections(context, before, choices: choices);
    final next = CoursePalette.forCourses(
      context, after.map((s) => s.courseCode),
      retained: previous.assignments,
      choices: choices,
      distinct: true,
    ).assignments;
    for (final (i, section) in after.indexed) {
      after[i] = section.withSwatch(next[normalizeCourseCode(section.courseCode)]!);
    }
  }

  /// [sections] with colours of their own, for a week not saved before.
  static List<SelectedSection> coloured(
    BuildContext context,
    Iterable<SelectedSection> sections,
  ) {
    final week = [...sections];
    preserveOnEdit(context, const [], week);
    return week;
  }

  /// The preferred swatch before resolving conflicts in a particular week.
  static int defaultSlot(String code) => _slot(normalizeCourseCode(code));

  // String.hashCode may vary between runtimes. Keep this within JavaScript's
  // exact integer range and preserve the original ten course preferences.
  static int _slot(String key) {
    var value = 5381;
    for (final unit in key.codeUnits) {
      value = (value * 97 + unit) & 0x7fffffff;
    }
    return (value ^ (value >> 16)) % 10;
  }

  bool _reserve(String key, int? slot) {
    if (_slots.containsKey(key) || slot == null || slot < 0 || slot >= _colors.length) {
      return false;
    }
    if (!_usedColors.add(_colors[slot].toARGB32())) return false;
    _slots[key] = slot;
    return true;
  }

  /// How far swatch [i] is from the closest one in use.
  double _nearest(int i) => _slots.values.fold(
    100.0,
    (nearest, taken) => min(nearest, coloursApart(_colors[i], _colors[taken])),
  );

  /// The course's usual colour, or the least like the others if that one would
  /// pass for another course's.
  void _reserveDistinct(String key) {
    if (_slots.containsKey(key)) return;
    final usual = _slot(key);
    if (_nearest(usual) >= 10 && _reserve(key, usual)) return;
    final free = [
      for (final (i, color) in _colors.indexed)
        if (!_usedColors.contains(color.toARGB32())) (i, _nearest(i)),
    ];
    if (free.isEmpty) return;
    _reserve(key, free.reduce((a, b) => b.$2 > a.$2 ? b : a).$1);
  }

  void _assignFree(String key) {
    var best = -1;
    var separation = -1.0;
    for (var i = 0; i < _colors.length; i++) {
      if (_usedColors.contains(_colors[i].toARGB32())) continue;
      var nearest = 360.0;
      for (final taken in _slots.values) {
        final gap = (_hues[i] - _hues[taken]).abs();
        nearest = min(nearest, min(gap, 360 - gap));
      }
      if (nearest > separation) {
        best = i;
        separation = nearest;
      }
    }
    if (best != -1) {
      _reserve(key, best);
      return;
    }
    // Quantisation and contrast adjustment can collapse two shades.
    do {
      best = _extend();
    } while (!_reserve(key, best));
  }

  // Large weeks and comparisons can exhaust the swatches. Bisect the widest
  // remaining hue gap, including the one that crosses red at 0 degrees.
  int _extend() {
    final ordered = _hues.toList()..sort();
    ordered.add(ordered.first + 360);
    var widest = 0.0;
    var hue = 0.0;
    for (var i = 1; i < ordered.length; i++) {
      final gap = ordered[i] - ordered[i - 1];
      if (gap > widest) {
        widest = gap;
        hue = (ordered[i - 1] + gap / 2) % 360;
      }
    }
    final lightness = _surface.computeLuminance() < .18 ? .69 : .35;
    final saturation = widest >= 2 ? .70 : .50 + (_hues.length % 45) / 100;
    final color = HSLColor.fromAHSL(1, hue, saturation, lightness).toColor();
    _hues.add(hue);
    _colors.add(readableAccent(color, _surface));
    return _colors.length - 1;
  }

  int slotFor(String courseCode) {
    final key = normalizeCourseCode(courseCode);
    if (!_slots.containsKey(key) &&
        !_reserve(key, _choices[key]) && !_reserve(key, _slot(key))) {
      _assignFree(key);
    }
    return _slots[key]!;
  }

  Color colorFor(String courseCode) => _colors[slotFor(courseCode)];

  /// Hovering over courses in the catalogue must not reserve colours.
  Color previewColorFor(String courseCode) {
    final current = _slots[normalizeCourseCode(courseCode)];
    if (current != null) return _colors[current];
    final preview = CoursePalette._(_colors.toList(), _hues.toList(), _surface, _choices)
      .._slots.addAll(_slots)
      .._usedColors.addAll(_usedColors);
    // As adding it would: see [preserveOnEdit].
    final key = normalizeCourseCode(courseCode);
    preview
      .._reserve(key, _choices[key])
      .._reserveDistinct(key);
    return preview.colorFor(courseCode);
  }
}

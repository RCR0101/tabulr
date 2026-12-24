import 'package:flutter/material.dart';

import '../../models/app_theme.dart';
import '../../models/timetable.dart';
import '../../utils/design_constants.dart';

/// Assigns one accent colour per course, by order of first appearance so
/// colours don't repeat until the palette runs out.
class CoursePalette {
  CoursePalette._(this._colors, this._byCourse);

  final List<Color> _colors;
  final Map<String, Color> _byCourse;

  /// Builds a palette for [courseCodes], which must already be in the order the
  /// courses should be coloured (duplicates are ignored after the first).
  factory CoursePalette.forCourses(
    BuildContext context,
    Iterable<String> courseCodes,
  ) {
    final colors = AppDesign.timetableColors(context);
    final surface = Theme.of(context).colorScheme.surface;

    final byCourse = <String, Color>{};
    for (final code in courseCodes) {
      if (byCourse.containsKey(code)) continue;
      final base = colors[byCourse.length % colors.length];
      byCourse[code] = readableAccent(base, surface);
    }
    return CoursePalette._(colors, byCourse);
  }

  /// The colours these sections have on the week, which skips courses with no
  /// class times, so those come last.
  factory CoursePalette.forSections(
    BuildContext context,
    List<SelectedSection> sections,
  ) => CoursePalette.forCourses(context, [
    for (final s in sections)
      if (s.section.schedule.any((e) => e.days.isNotEmpty)) s.courseCode,
    for (final s in sections) s.courseCode,
  ]);

  /// The accent for [courseCode], or a hash-based one for courses not on the
  /// grid.
  Color colorFor(String courseCode) {
    final assigned = _byCourse[courseCode];
    if (assigned != null) return assigned;
    return _colors[courseCode.hashCode.abs() % _colors.length];
  }
}

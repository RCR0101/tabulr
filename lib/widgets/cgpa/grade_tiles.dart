import 'package:flutter/material.dart';

import '../../models/cgpa_data.dart';
import '../../utils/area_accent.dart';
import '../../utils/design_constants.dart';

/// A semester as a row of tiles, one per course and as wide as it counts.
/// Solid once it has a grade.
class GradeTiles extends StatelessWidget {
  const GradeTiles({
    super.key,
    required this.courses,
    this.height = 34,
    this.showGrades = true,
    this.skipped = const {},
  });

  final List<CourseEntry> courses;
  final double height;
  final bool showGrades;

  /// Retaken later, so these grades are not counted.
  final Set<String> skipped;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = AreaAccent.of(context);
    // Everything here is written out in the list below it.
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        child: Row(
          spacing: showGrades ? 4 : 2,
          children: [
            for (final c in courses)
              Expanded(
                flex: (c.credits * 2).round().clamp(2, 40),
                child: _tile(context, c, scheme, accent),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    CourseEntry c,
    ColorScheme scheme,
    Color accent,
  ) {
    final graded = c.grade?.isNotEmpty ?? false;
    final counts = graded && !skipped.contains(c.courseCode);
    final tile = Container(
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: counts ? accent : scheme.onSurface.withValues(alpha: 0.09),
        borderRadius:
            showGrades
                ? AppDesign.innerBorderRadius(context)
                : AppDesign.borderRadiusXxs,
      ),
      child:
          !showGrades
              ? null
              : FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  graded ? c.grade! : '–',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: counts ? scheme.surface : scheme.onSurfaceVariant,
                    decoration:
                        graded && !counts ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
    );
    return showGrades ? Tooltip(message: c.courseTitle, child: tile) : tile;
  }
}

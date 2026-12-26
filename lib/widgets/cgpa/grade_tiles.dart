import 'package:flutter/material.dart';

import '../../models/cgpa_data.dart';
import '../../utils/area_accent.dart';
import '../../utils/design_constants.dart';

/// A semester as a thin row of tiles, one per course and as wide as it counts.
/// Solid once it has a grade.
class GradeTiles extends StatelessWidget {
  const GradeTiles({super.key, required this.courses});

  final List<CourseEntry> courses;

  @override
  Widget build(BuildContext context) {
    final empty = Theme.of(
      context,
    ).colorScheme.onSurface.withValues(alpha: 0.09);
    return SizedBox(
      height: 7,
      child: Row(
        spacing: 2,
        children: [
          for (final c in courses)
            Expanded(
              flex: (c.credits * 2).round().clamp(2, 40),
              child: Container(
                decoration: BoxDecoration(
                  color:
                      c.grade?.isNotEmpty ?? false
                          ? AreaAccent.of(context)
                          : empty,
                  borderRadius: AppDesign.borderRadiusXxs,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

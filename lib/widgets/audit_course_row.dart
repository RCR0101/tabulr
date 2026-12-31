import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../utils/design_constants.dart';
import 'common/app_action_row.dart';

/// A course or an unfilled requirement in an elective pool or semester card.
class AuditCourseRow extends StatelessWidget {
  const AuditCourseRow({
    super.key,
    required this.code,
    required this.title,
    required this.credits,
    required this.inHours,
    required this.grade,
    required this.cleared,
    required this.onOpen,
    this.category,
    this.semester,
    this.note,
    this.plan,
    this.alternatives,
    this.pendingLabel = 'Pending',
  });

  static const double inset = 10;

  final String code, title;
  final double? credits;
  final bool inHours, cleared;
  final String? grade, category, semester, note;
  final VoidCallback onOpen;
  final Widget? plan, alternatives;
  final String pendingLabel;

  static Color clearedColor(ThemeData theme) =>
      Color.lerp(
        theme.brightness == Brightness.dark
            ? Colors.greenAccent.shade100
            : Colors.green.shade900,
        theme.colorScheme.primary,
        0.2,
      )!;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final failed =
        grade == GradeConstants.failingGrade ||
        GradeConstants.failingReports.contains(grade);
    final color =
        cleared
            ? clearedColor(theme)
            : failed
            ? scheme.error
            : scheme.onSurfaceVariant;
    final units = credits;
    final amount =
        units == null
            ? null
            : units == units.round()
            ? units.toStringAsFixed(0)
            : units.toString();
    final result =
        cleared
            ? 'Cleared'
            : failed
            ? 'Not cleared'
            : 'Pending';
    final label = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    Widget badge(String text, Color ink, {IconData? icon}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: .11),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: ink),
            const SizedBox(width: 3),
          ],
          Text(
            text,
            style: label?.copyWith(color: ink, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );

    return AppActionRow(
      onTap: onOpen,
      // Its cards leave this much out of their own padding.
      padding: const EdgeInsets.symmetric(horizontal: inset, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      code,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Tooltip(
                      message:
                          grade == null ? pendingLabel : '$result · $grade',
                      child: badge(
                        grade ?? pendingLabel,
                        color,
                        icon:
                            cleared
                                ? Icons.check_rounded
                                : failed
                                ? Icons.error_outline_rounded
                                : Icons.schedule_rounded,
                      ),
                    ),
                  ],
                ),
                if (title.isNotEmpty && title != code)
                  Text(title, style: theme.textTheme.bodySmall),
                if (alternatives != null) alternatives!,
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (category != null) badge(category!, scheme.primary),
                    if (semester != null)
                      badge(
                        semester!.startsWith('ST ')
                            ? semester!
                            : 'Sem $semester',
                        scheme.primary,
                      ),
                    if (amount != null)
                      Text(
                        '$amount ${inHours ? 'credit hours' : 'U'}',
                        style: label,
                      ),
                    if (note != null) Text(note!, style: label),
                  ],
                ),
              ],
            ),
          ),
          if (plan != null) plan!,
        ],
      ),
    );
  }
}

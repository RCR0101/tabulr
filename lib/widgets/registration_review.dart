import 'package:flutter/material.dart';

import '../services/core/registration.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

Future<void> reviewRegistration(BuildContext context, Registration session) {
  final selected = session.locked.length;
  final total = session.active.length;
  final groups = session.comparison;
  final report = [
    session.week.name,
    '$selected / $total on ERP',
    ...session.swaps,
    for (final e in groups.entries)
      if (e.value.isNotEmpty) '${e.key} · ${e.value.join(", ")}',
  ].join('\n');
  final courses = _byCourse(session, groups);
  return AppDialog.open<void>(
    context: context,
    maxWidth: 480,
    builder:
        (ctx) => AppDialogFrame(
          title: 'Review against ERP',
          subtitle:
              total == 0
                  ? 'No sections in the current plan'
                  : 'You have $selected of $total sections on ERP',
          content: SelectionArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (total > 0) ...[
                  LinearProgressIndicator(
                    value: selected / total,
                    borderRadius: AppDesign.pillBorderRadius,
                    stopIndicatorRadius: 0,
                  ),
                  const SizedBox(height: 8),
                ],
                for (final course in courses.entries) ...[
                  if (course.key != courses.keys.first)
                    const Divider(height: 1),
                  _CourseRow(course.key, course.value),
                ],
                if (courses.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Verify your selections in ERP.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          // Let Copy review use its full width even with large phone text.
          actions: [
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: AppDesign.spacingSm,
              overflowAlignment: OverflowBarAlignment.end,
              overflowDirection: VerticalDirection.up,
              children: [
                AppButton(
                  label: 'Close',
                  variant: AppButtonVariant.ghost,
                  onTap: () => Navigator.pop(ctx),
                ),
                AppButton(
                  label: 'Copy review',
                  icon: Icons.copy_rounded,
                  onTap:
                      () =>
                          ToastService.copy(report, 'Copied selection review'),
                ),
              ],
            ),
          ],
        ),
  );
}

typedef _Sections = Map<String, List<String>>;

// Insertion order puts courses needing attention first. A course with several
// statuses stays together, and a swap replaces its separate removal row.
Map<String, _Sections> _byCourse(
  Registration session,
  Map<String, Set<String>> groups,
) {
  final courses = <String, _Sections>{};
  final previous = session.previousSections;
  final active = {
    for (final item in session.week.selectedSections)
      Registration.id(item): item,
  };
  final replaced = {
    for (final e in previous.entries) '${active[e.key]!.courseCode} ${e.value}',
  };
  for (final status in const [
    'Marked full',
    'Still pending',
    'On ERP, not on this timetable',
    'Got instead',
    'Removed from plan',
    'As planned',
  ]) {
    for (final id in groups[status]!) {
      if (status == 'Removed from plan' && replaced.contains(id)) continue;
      final item = active[id];
      // Historical marks may no longer have an entry in the timetable.
      final split = id.lastIndexOf(' ');
      final course =
          item?.courseCode ?? (split > 0 ? id.substring(0, split) : id);
      final section =
          item?.sectionId ?? (split > 0 ? id.substring(split + 1) : '');
      final from = previous[id];
      final rows = courses.putIfAbsent(course, () => {});
      final sections = rows.putIfAbsent(
        from == null ? status : 'Swapped',
        () => [],
      );
      if (section.isNotEmpty) {
        sections.add(from == null ? section : '$from → $section');
      }
    }
  }
  return courses;
}

class _CourseRow extends StatelessWidget {
  const _CourseRow(this.code, this.sections);
  final String code;
  final _Sections sections;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final name = Text(
      code,
      style: AppDesign.tabular(theme.textTheme.titleSmall!),
    );
    final rows = Column(
      spacing: 6,
      children: [
        for (final group in sections.entries)
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 5,
                  runSpacing: 4,
                  children: [
                    for (final id in group.value)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: AppDesign.chipBorderRadius(context),
                        ),
                        child: Text(
                          id,
                          style: AppDesign.tabular(theme.textTheme.labelLarge!),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: _Status(group.key)),
            ],
          ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: LayoutBuilder(
        builder: (_, box) {
          if (box.maxWidth < 305 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [name, rows],
            );
          }
          return Row(
            children: [
              SizedBox(width: 96 * scale, child: name),
              Expanded(child: rows),
            ],
          );
        },
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.status);
  final String status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, color, label) = switch (status) {
      'Marked full' => (Icons.block_rounded, scheme.error, 'Full'),
      'Still pending' => (
        Icons.schedule_rounded,
        AppDesign.warning(context),
        'Pending',
      ),
      'As planned' => (
        Icons.check_circle_outline_rounded,
        AppDesign.success(context),
        status,
      ),
      'On ERP, not on this timetable' => (
        Icons.info_outline_rounded,
        scheme.error,
        'Not on this timetable',
      ),
      'Removed from plan' => (
        Icons.remove_circle_outline_rounded,
        scheme.onSurfaceVariant,
        'Removed',
      ),
      'Swapped' => (Icons.swap_horiz_rounded, scheme.primary, status),
      _ => (Icons.add_circle_outline_rounded, scheme.primary, status),
    };
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

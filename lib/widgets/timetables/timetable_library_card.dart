import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../models/timetable.dart';
import '../../models/course.dart';
import '../../models/timetable_stats.dart';
import '../../utils/design_constants.dart';

class TimetableLibraryCard extends StatelessWidget {
  const TimetableLibraryCard({
    super.key,
    required this.timetable,
    required this.stats,
    required this.courseCodes,
    required this.totalCredits,
    required this.creditBasis,
    required this.accent,
    required this.index,
    required this.isCustomSort,
    required this.canDelete,
    required this.updatedLabel,
    required this.onOpen,
    required this.onInsights,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
  });

  final Timetable timetable;
  final TimetableStats stats;
  final List<String> courseCodes;
  final double totalCredits;
  final CreditBasis creditBasis;
  final Color accent;
  final int index;
  final bool isCustomSort;
  final bool canDelete;
  final String updatedLabel;
  final ValueChanged<BuildContext> onOpen;
  final VoidCallback onInsights;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  /// Left edge the title text sits on: the colour dot plus its gap, and the
  /// drag handle before them when the list is hand-ordered. Everything under
  /// the title lines up on it instead of guessing a constant.
  double get _titleInset => (isCustomSort ? 32 : 0) + 19;

  String _creditsLabel() {
    final value =
        totalCredits % 1 == 0
            ? totalCredits.toInt().toString()
            : totalCredits.toStringAsFixed(1);
    return '$value ${creditBasis == CreditBasis.hours ? 'ch' : 'cr'}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metadata = [
      '${courseCodes.length} ${courseCodes.length == 1 ? 'course' : 'courses'}',
      if (totalCredits > 0) _creditsLabel(),
      if (timetable.projectCount > 0)
        '${timetable.projectCount} ${timetable.projectCount == 1 ? 'project' : 'projects'}',
      updatedLabel,
    ].join('  ·  ');

    final card = Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => onOpen(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 16),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 620;
              final preview = _buildWeekPreview(context, scheme);
              final details = _buildDetails(context, scheme, metadata);

              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTitle(context, scheme, withMenu: true),
                    const SizedBox(height: 16),
                    // On the title's left edge, like everything under it.
                    Padding(
                      padding: EdgeInsets.only(left: _titleInset),
                      child: preview,
                    ),
                    details,
                  ],
                );
              }

              // The menu sits in the card's corner, clear of the open arrow.
              return Stack(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 40),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          flex: 5,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildTitle(context, scheme, withMenu: false),
                              details,
                            ],
                          ),
                        ),
                        const SizedBox(width: 28),
                        SizedBox(width: 210, child: preview),
                        const SizedBox(width: 22),
                        Icon(
                          Icons.arrow_forward_rounded,
                          color: scheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    top: -6,
                    right: -6,
                    child: _buildMenu(scheme),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );

    final radius = AppDesign.cardBorderRadius(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
          // Hairline sits in front of the clip: the slide actions paint to the
          // card's edge, so a border behind them would be covered.
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: .8),
              ),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Slidable(
                startActionPane: ActionPane(
                  motion: const BehindMotion(),
                  extentRatio: .34,
                  children: [
                    SlidableAction(
                      onPressed: (_) => onRename(),
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      icon: Icons.edit_outlined,
                      label: 'Rename',
                    ),
                    SlidableAction(
                      onPressed: (_) => onDuplicate(),
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                      icon: Icons.copy_outlined,
                      label: 'Duplicate',
                    ),
                  ],
                ),
                endActionPane:
                    canDelete
                        ? ActionPane(
                          motion: const BehindMotion(),
                          extentRatio: .22,
                          children: [
                            SlidableAction(
                              onPressed: (_) => onDelete(),
                              backgroundColor: scheme.error,
                              foregroundColor: scheme.onError,
                              icon: Icons.delete_outline,
                              label: 'Delete',
                            ),
                          ],
                        )
                        : null,
                child: card,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTitle(
    BuildContext context,
    ColorScheme scheme, {
    required bool withMenu,
  }) {
    return Row(
      children: [
        if (isCustomSort)
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Icon(
                Icons.drag_indicator_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            timetable.name,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (withMenu) _buildMenu(scheme),
      ],
    );
  }

  Widget _buildMenu(ColorScheme scheme) {
    return PopupMenuButton<String>(
      tooltip: 'Plan actions',
      onSelected: (value) {
        switch (value) {
          case 'rename':
            onRename();
          case 'duplicate':
            onDuplicate();
          case 'delete':
            onDelete();
        }
      },
      itemBuilder:
          (context) => [
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(
              value: 'duplicate',
              child: Text('Duplicate'),
            ),
            if (canDelete)
              PopupMenuItem(
                value: 'delete',
                child: Text(
                  'Delete',
                  style: TextStyle(color: scheme.error),
                ),
              ),
          ],
    );
  }

  Widget _buildDetails(
    BuildContext context,
    ColorScheme scheme,
    String metadata,
  ) {
    return Padding(
      padding: EdgeInsets.only(left: _titleInset, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metadata,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (courseCodes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              courseCodes.join('   '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(height: 1.4),
            ),
          ],
          const SizedBox(height: 10),
          // Looks like what it is, a link to Insights: it read as plain grey
          // stats, so nobody found that tapping it opened anything.
          InkWell(
            onTap: onInsights,
            borderRadius: AppDesign.buttonBorderRadius(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(Icons.insights_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      stats.hasExamClusters
                          ? 'Clustered exams'
                          : stats.summaryLine,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Insights',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: scheme.primary,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWeekPreview(BuildContext context, ColorScheme scheme) {
    final maxHours = stats.hoursPerDay.values.fold<int>(
      0,
      (max, value) => value > max ? value : max,
    );
    return Semantics(
      label: '${stats.totalHoursPerWeek} hours scheduled across the week',
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < DayOfWeek.values.length; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 42,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor:
                            maxHours == 0
                                ? .08
                                : (stats.hoursPerDay[DayOfWeek.values[i]] ??
                                        0) /
                                    maxHours,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: .82),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    _dayLabel(DayOfWeek.values[i]),
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _dayLabel(DayOfWeek day) => switch (day) {
    DayOfWeek.M => 'M',
    DayOfWeek.T => 'T',
    DayOfWeek.W => 'W',
    DayOfWeek.Th => 'Th',
    DayOfWeek.F => 'F',
    DayOfWeek.S => 'S',
  };
}

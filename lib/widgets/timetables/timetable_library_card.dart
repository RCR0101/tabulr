import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../models/timetable.dart';
import '../../models/course.dart';
import '../../models/timetable_stats.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';

class TimetableLibraryCard extends StatefulWidget {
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
    required this.onStats,
    required this.onRename,
    required this.onDuplicate,
    required this.onDelete,
    this.isDefault = false,
    this.onToggleDefault,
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
  final VoidCallback onStats;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  /// The timetable every other page opens on.
  final bool isDefault;

  /// Null where it can't be one, as for a past semester.
  final VoidCallback? onToggleDefault;

  @override
  State<TimetableLibraryCard> createState() => _TimetableLibraryCardState();
}

class _TimetableLibraryCardState extends State<TimetableLibraryCard> {
  /// Left edge of the title text, which everything under it lines up on.
  double get _titleInset => (widget.isCustomSort ? 32 : 0) + 19;

  String _creditsLabel() {
    final totalCredits = widget.totalCredits;
    final value =
        totalCredits % 1 == 0
            ? totalCredits.toInt().toString()
            : totalCredits.toStringAsFixed(1);
    return '$value ${widget.creditBasis.label}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metadata = [
      '${widget.courseCodes.length} ${widget.courseCodes.length == 1 ? 'course' : 'courses'}',
      if (widget.totalCredits > 0) _creditsLabel(),
      if (widget.timetable.projectCount > 0)
        '${widget.timetable.projectCount} ${widget.timetable.projectCount == 1 ? 'project' : 'projects'}',
      widget.updatedLabel,
    ].join('  ·  ');

    final card = Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onOpen(context),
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
                      onPressed: (_) => widget.onRename(),
                      backgroundColor: scheme.primaryContainer,
                      foregroundColor: scheme.onPrimaryContainer,
                      icon: Icons.edit_outlined,
                      label: 'Rename',
                    ),
                    SlidableAction(
                      onPressed: (_) => widget.onDuplicate(),
                      backgroundColor: scheme.secondaryContainer,
                      foregroundColor: scheme.onSecondaryContainer,
                      icon: Icons.copy_outlined,
                      label: 'Duplicate',
                    ),
                  ],
                ),
                endActionPane:
                    widget.canDelete
                        ? ActionPane(
                          motion: const BehindMotion(),
                          extentRatio: .22,
                          children: [
                            SlidableAction(
                              onPressed: (_) => widget.onDelete(),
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
        if (widget.isCustomSort)
          ReorderableDragStartListener(
            index: widget.index,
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
          decoration: BoxDecoration(
            color: widget.accent,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            widget.timetable.name,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        if (widget.isDefault) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: AppDesign.chipBorderRadius(context),
            ),
            child: Text(
              'Default',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (withMenu) _buildMenu(scheme),
      ],
    );
  }

  Widget _buildMenu(ColorScheme scheme) {
    return PopupMenuButton<String>(
      tooltip: 'Plan actions',
      onSelected: (value) {
        switch (value) {
          case 'default':
            widget.onToggleDefault?.call();
          case 'rename':
            widget.onRename();
          case 'duplicate':
            widget.onDuplicate();
          case 'delete':
            widget.onDelete();
        }
      },
      itemBuilder:
          (context) => [
            if (widget.onToggleDefault != null)
              PopupMenuItem(
                value: 'default',
                child: Text(
                  widget.isDefault ? 'Remove as default' : 'Set as default',
                ),
              ),
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(
              value: 'duplicate',
              child: Text('Duplicate'),
            ),
            if (widget.canDelete)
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
          if (widget.courseCodes.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              widget.courseCodes.join('   '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(height: 1.4),
            ),
          ],
          const SizedBox(height: 10),
          // Looks like what it is, a link to the stats: it read as plain grey
          // stats, so nobody found that tapping it opened anything.
          InkWell(
            onTap: widget.onStats,
            borderRadius: AppDesign.buttonBorderRadius(context),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: ResponsiveService.isMobile(context) ? 14 : 6,
              ),
              child: Row(
                children: [
                  Icon(Icons.insights_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      widget.stats.hasExamClusters
                          ? widget.stats.tightestExams!.label
                          : widget.stats.summaryLine,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Stats',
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
    final maxHours = widget.stats.hoursPerDay.values.fold<int>(
      0,
      (max, value) => value > max ? value : max,
    );
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: '${widget.stats.totalHoursPerWeek} hours scheduled across the week',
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
                                : (widget.stats.hoursPerDay[DayOfWeek
                                            .values[i]] ??
                                        0) /
                                    maxHours,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: widget.accent.withValues(alpha: .82),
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

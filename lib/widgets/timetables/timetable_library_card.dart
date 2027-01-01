import '../common/hover_nudge.dart';
import '../common/app_action_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../models/timetable.dart';
import '../../models/course.dart';
import '../../models/timetable_stats.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import '../week_print.dart';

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
    this.isInUse = false,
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
  final VoidCallback onOpen;
  final VoidCallback onStats;
  final VoidCallback onRename;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;

  /// The student set it as the one every other page opens on.
  final bool isDefault;

  /// The other pages open on it, whether the student or Tabulr picked it.
  final bool isInUse;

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
      child: AppActionRow(
        onTap: widget.onOpen,
        padding: ResponsiveService.isMobile(context)
            ? const EdgeInsets.fromLTRB(14, 8, 4, 4)
            : const EdgeInsets.fromLTRB(20, 18, 16, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 620;
            final preview = WeekPrint(
              sections: widget.timetable.selectedSections,
              tile: compact ? const Size(12, 8) : const Size(19, 11),
              // Read after the plan's name: see _buildDetails.
              semanticLabel: compact ? '' : null,
              dayLetters: !compact,
            );
            final details = _buildDetails(context, scheme, metadata, compact: compact);

            if (compact) {
              // The week beside everything else, so more plans fit a phone.
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (widget.isCustomSort) _dragHandle(scheme),
                  Padding(
                    padding: const EdgeInsets.only(top: 6, bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        preview,
                        // Worth seeing before opening a plan. The other figures
                        // are in Stats.
                        if (widget.stats.hasExamClusters)
                          SizedBox(
                            width: 80,
                            child: ExcludeSemantics(child: Text(
                              widget.stats.tightestExams!.label
                                  .replaceFirst(' in ', '\nin '),
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            )),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTitle(context, scheme, withMenu: true),
                        details,
                        _buildActions(context),
                      ],
                    ),
                  ),
                ],
              );
            }

            // The menu sits in the card's corner, clear of the open arrow.
            return Stack(
              // The menu's hover reaches past the corner.
              clipBehavior: Clip.none,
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
                            _buildStatsLink(context, scheme),
                          ],
                        ),
                      ),
                      const SizedBox(width: 28),
                      preview,
                      const SizedBox(width: 22),
                      HoverNudge(child: Icon(
                        Icons.arrow_forward_rounded,
                        color: scheme.onSurfaceVariant,
                      )),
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
    );

    final radius = AppDesign.cardBorderRadius(context);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 6),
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
    );
  }

  Widget _buildTitle(
    BuildContext context,
    ColorScheme scheme, {
    required bool withMenu,
  }) {
    return Row(
      children: [
        // Beside the week on a phone, where it needs no dot to start from.
        if (!withMenu) ...[
          if (widget.isCustomSort) _dragHandle(scheme),
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              color: widget.accent,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 11),
        ],
        Expanded(
          child: Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                widget.timetable.name,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (widget.isInUse) Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: AppDesign.chipBorderRadius(context),
            ),
            child: Text(
              'In use',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: scheme.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
            ],
          ),
        ),
        if (withMenu) SizedBox(height: 40, child: _buildMenu(scheme)),
      ],
    );
  }

  Widget _dragHandle(ColorScheme scheme) => ReorderableDragStartListener(
    index: widget.index,
    child: Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Icon(
        Icons.drag_indicator_rounded,
        size: 20,
        color: scheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _buildMenu(ColorScheme scheme) {
    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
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
            // The others have a button for it.
            if (widget.onToggleDefault != null && widget.isInUse)
              PopupMenuItem(
                value: 'default',
                child: Text(
                  widget.isDefault ? 'Let Tabulr choose' : 'Always use this one',
                ),
              ),
            const PopupMenuItem(value: 'rename', child: Text('Rename')),
            const PopupMenuItem(
              value: 'duplicate',
              child: Text('Duplicate and edit'),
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
    String metadata, {
    required bool compact,
  }) {
    return Padding(
      padding: compact
          ? const EdgeInsets.only(right: 10)
          : EdgeInsets.only(left: _titleInset, top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metadata,
            semanticsLabel: compact && widget.stats.hasExamClusters
                ? '$metadata  ·  ${widget.stats.tightestExams!.label}'
                : null,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (widget.isInUse)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                // Calendar keeps whichever was last picked there.
                widget.isDefault
                    ? 'Shown in Calendar, Exam Seating and Updates'
                    : 'Shown in Exam Seating and Updates',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.primary),
              ),
            ),
          if (widget.courseCodes.isNotEmpty) ...[
            SizedBox(height: compact ? 6 : 12),
            Text(
              // A code never breaks in the middle.
              widget.courseCodes
                  .map((c) => c.replaceAll(' ', '\u00a0'))
                  .join('   '),
              maxLines: compact ? 2 : 3,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(height: 1.4),
            ),
          ],
        ],
      ),
    );
  }

  /// A phone's two buttons, in words.
  Widget _buildActions(BuildContext context) {
    final style = TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      textStyle: Theme.of(context).textTheme.labelLarge,
    );
    // Pulled left, so the words line up with the text above.
    return Transform.translate(
      offset: const Offset(-6, 0),
      child: Wrap(
        children: [
          TextButton.icon(
            onPressed: widget.onStats,
            style: style,
            icon: const Icon(Icons.insights_rounded, size: 16),
            label: const Text('Stats'),
          ),
          if (!widget.isInUse && widget.onToggleDefault != null)
            TextButton(
              onPressed: widget.onToggleDefault,
              style: style,
              child: const Text('Use this one'),
            ),
        ],
      ),
    );
  }

  /// Looks like what it is, a link to the stats: it read as plain grey
  /// stats, so nobody found that tapping it opened anything.
  /// Pulled left, so that its icon stays in line with the text above.
  Widget _buildStatsLink(BuildContext context, ColorScheme scheme) {
    final stats = _statsLink(context, scheme);
    if (widget.isInUse || widget.onToggleDefault == null) return stats;
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        stats,
        TextButton(
          onPressed: widget.onToggleDefault,
          child: Text(
            'Use this one',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.primary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  Widget _statsLink(BuildContext context, ColorScheme scheme) {
    return Padding(
      padding: EdgeInsets.only(left: _titleInset, top: 10),
      child: Transform.translate(
            offset: const Offset(-8, 0),
            child: AppActionRow(
            onTap: widget.onStats,
            borderRadius: AppDesign.buttonBorderRadius(context),
            padding: EdgeInsets.symmetric(
              horizontal: 8,
              vertical: 6,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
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
                HoverNudge(child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: scheme.primary,
                )),
              ],
            ),
          ),
          ),
    );
  }
}

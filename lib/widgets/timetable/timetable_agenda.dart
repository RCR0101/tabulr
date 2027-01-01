import 'swap_highlight.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/datetime_utils.dart';
import 'course_palette.dart';
import 'schedule_rows.dart';
import 'timetable_blocks.dart';

/// A chronological list of classes grouped by day, from today on.
class TimetableAgenda extends StatelessWidget {
  const TimetableAgenda({
    super.key,
    required this.slots,
    required this.palette,
    this.incompleteSelectionWarnings = const [],
    this.onSlotTap,
    this.onRemoveSection,
    this.onBlockMenu,
    this.now = DateTime.now,
  });

  final DateTime Function() now;
  final void Function(CourseBlock block, Offset at)? onBlockMenu;
  final List<TimetableSlot> slots;
  final CoursePalette palette;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final blocks = TimetableBlockMap.fromSlots(slots);
    final today = todayOfWeek(now());
    final first = today?.index ?? 0;
    final days = [
      for (final day in [
        ...DayOfWeek.values.skip(first),
        ...DayOfWeek.values.take(first),
      ])
        if (blocks.blocksFor(day).isNotEmpty) day,
    ];

    if (days.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'No classes yet. Add a section to see your week here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ),
      );
    }

    // Six days at most, all built, so a clash on any of them can be scrolled to.
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final day in days)
            _DaySection(
              day: day,
              blocks: [...blocks.blocksFor(day)]
                ..sort((a, b) => a.startHour.compareTo(b.startHour)),
              palette: palette,
              relative: day == today
                  ? 'Today'
                  : day == todayOfWeek(now().add(const Duration(days: 1)))
                  ? 'Tomorrow'
                  : null,
              incompleteSelectionWarnings: incompleteSelectionWarnings,
              onSlotTap: onSlotTap,
              onRemoveSection: onRemoveSection,
              onBlockMenu: onBlockMenu,
            ),
        ],
      ),
    );
  }
}

/// Null on Sunday, which the timetable has no column for.
DayOfWeek? todayOfWeek(DateTime now) => switch (now.weekday) {
  DateTime.monday => DayOfWeek.M,
  DateTime.tuesday => DayOfWeek.T,
  DateTime.wednesday => DayOfWeek.W,
  DateTime.thursday => DayOfWeek.Th,
  DateTime.friday => DayOfWeek.F,
  DateTime.saturday => DayOfWeek.S,
  _ => null,
};

class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.day,
    required this.blocks,
    required this.palette,
    required this.relative,
    required this.incompleteSelectionWarnings,
    required this.onSlotTap,
    required this.onRemoveSection,
    required this.onBlockMenu,
  });

  final void Function(CourseBlock block, Offset at)? onBlockMenu;
  final DayOfWeek day;
  final List<CourseBlock> blocks;
  final CoursePalette palette;

  /// "Today" or "Tomorrow".
  final String? relative;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  relative == null ? getDayName(day) : '$relative, ${getDayName(day)}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: relative == 'Today' ? scheme.primary : scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                blocks.length == 1 ? '1 class' : '${blocks.length} classes',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        for (final block in blocks)
          AgendaRow(
            block: block,
            accent: palette.colorFor(block.slot.courseCode),
            clashes: blocks.any((o) =>
                !identical(o, block) &&
                o.startHour <= block.endHour &&
                block.startHour <= o.endHour),
            hasWarning: incompleteSelectionWarnings
                .any((w) => w.startsWith(block.slot.courseCode)),
            onTap: onSlotTap == null ? null : () => onSlotTap!(block),
            onMenu: onBlockMenu == null ? null : (at) => onBlockMenu!(block, at),
            onRemove: onRemoveSection == null
                ? null
                : () => onRemoveSection!(
                    block.slot.courseCode, block.slot.sectionId),
          ),
      ],
    );
  }
}

/// One class in a list.
class AgendaRow extends StatelessWidget {
  const AgendaRow({
    super.key,
    required this.block,
    required this.accent,
    required this.hasWarning,
    required this.onTap,
    required this.onRemove,
    this.onMenu,
    this.clashes = false,
    this.filled = false,
    this.isOver = false,
  });

  final CourseBlock block;
  final Color accent;
  final bool hasWarning;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final ValueChanged<Offset>? onMenu;
  final bool clashes;
  final bool filled;
  final bool isOver;

  @override
  Widget build(BuildContext context) {
    final slot = block.slot;
    final named =
        slot.courseTitle.isNotEmpty && slot.courseTitle != slot.courseCode;
    return SwapHighlight.anchor(context, block, ScheduleRow(
      time: ScheduleConstants.hourLabels[block.startHour] ?? '',
      accent: accent,
      title: named ? slot.courseTitle : slot.courseCode,
      code: named ? slot.courseCode : null,
      details: [
        sectionLabel(slot.sectionId),
        if (block.span > 1) 'until ${block.timeRangeLabel.split('-').last}',
      ],
      instructor: slot.instructor,
      room: roomOf(slot.room),
      hours: block.span.toDouble(),
      semanticLabel:
          '${slot.courseCode} ${slot.sectionId}, ${block.timeRangeLabel}, ${slot.instructor}, ${slot.room}',
      clashes: clashes,
      hasWarning: hasWarning,
      filled: filled,
      isOver: isOver,
      isLit: SwapHighlight.tagOf(context, block) != null,
      onTap: onTap,
      onMenu: onMenu,
      onRemove: onRemove,
      removeTooltip: 'Remove ${slot.courseCode} ${slot.sectionId}',
    ));
  }
}

import 'swap_highlight.dart';
import 'dart:async';
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../day_tiles.dart';
import 'course_colour_scope.dart' show WeekStyle;
import 'course_palette.dart';
import 'timetable_agenda.dart';
import 'timetable_blocks.dart';

/// One day at a time, opening on today. The default on phones.
class TimetableDayView extends StatefulWidget {
  const TimetableDayView({
    super.key,
    required this.slots,
    required this.palette,
    this.incompleteSelectionWarnings = const [],
    this.onSlotTap,
    this.onRemoveSection,
    this.onFreeHour,
    this.now = DateTime.now,
  });

  final List<TimetableSlot> slots;
  final CoursePalette palette;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;
  /// Opens what can be done with a free hour. Null when only looking.
  final void Function(DayOfWeek day, int hour)? onFreeHour;
  final DateTime Function() now;

  @override
  State<TimetableDayView> createState() => _TimetableDayViewState();
}

class _TimetableDayViewState extends State<TimetableDayView> {
  /// Sunday opens on Monday: there are no classes on it to show.
  late int _page = todayOfWeek(widget.now())?.index ?? 0;
  late final _controller = PageController(initialPage: _page);
  late final Timer _ticker;

  /// A phone on its side: the classes need the height more.
  bool get _short => ResponsiveService.isShort(context);

  @override
  void initState() {
    super.initState();
    // Keeps "Now" and "Next" true while the screen stays open.
    _ticker = Timer.periodic(
      const Duration(minutes: 1),
      (_) => setState(() {}),
    );
  }

  @override
  void dispose() {
    _ticker.cancel();
    _controller.dispose();
    super.dispose();
  }

  ClashSpot? _spot;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final spot = SwapHighlight.spotOf(context);
    if (spot == _spot) return;
    _spot = spot;
    if (spot == null) return;
    // After this frame: the pages can't turn while they are being built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _goTo(spot.day.index);
    });
  }

  void _goTo(int page) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpToPage(page);
    } else {
      _controller.animateToPage(
        page,
        duration: AppDesign.motionStandard,
        curve: AppDesign.curveStandard,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final blocks = TimetableBlockMap.fromSlots(widget.slots);
    final now = widget.now();
    final today = todayOfWeek(now);
    final lastHour = blocks.occupiedHours.fold(
      ScheduleConstants.classHours.last,
      max,
    );
    return Column(
      children: [
        Row(
          children: [
            for (final day in DayOfWeek.values)
              Expanded(child: _dayTab(day, blocks.blocksFor(day), today, lastHour)),
          ],
        ),
        const SizedBox(height: 4),
        Expanded(
          child: PageView(
            controller: _controller,
            onPageChanged: (page) => setState(() => _page = page),
            children: [
              for (final day in DayOfWeek.values)
                _dayPage(day, blocks.blocksFor(day), day == today ? now : null),
            ],
          ),
        ),
      ],
    );
  }

  Widget _dayTab(
    DayOfWeek day,
    List<CourseBlock> classes,
    DayOfWeek? today,
    int lastHour,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final selected = day.index == _page;
    final color =
        selected
            ? scheme.onPrimaryContainer
            : day == today
            ? scheme.primary
            : scheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label:
          '${getDayName(day)}${day == today ? ', today' : ''}, ${_count(classes.length)}',
      excludeSemantics: true,
      onTap: () => _goTo(day.index),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: AppTappable(
        borderRadius: AppDesign.chipBorderRadius(context),
        behavior: HitTestBehavior.opaque,
        onTap: () => _goTo(day.index),
        child: Container(
          constraints: BoxConstraints(minHeight: _short ? 36 : 48),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : null,
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                day == today ? 'Today' : getDayName(day, abbreviated: true),
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.visible,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      selected || day == today
                          ? FontWeight.w700
                          : FontWeight.w500,
                  color: color,
                ),
              ),
              if (!_short) const SizedBox(height: 4),
              if (!_short) DayTiles(
                spans: [
                  for (final b in classes)
                    (
                      start: b.startHour.toDouble(),
                      hours: b.span.toDouble(),
                      color: widget.palette.colorFor(b.slot.courseCode),
                    ),
                ],
                lastHour: lastHour,
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  static String _count(int n) =>
      n == 0
          ? 'no classes'
          : n == 1
          ? '1 class'
          : '$n classes';

  /// [now] is set on today's page only.
  Widget _dayPage(DayOfWeek day, List<CourseBlock> classes, DateTime? now) {
    final theme = Theme.of(context);
    final muted = AppDesign.muted(context);
    if (classes.isEmpty) {
      final none = Text(
        'No classes on ${getDayName(day)}',
        style: theme.textTheme.bodyLarge?.copyWith(color: muted),
      );
      if (widget.onFreeHour == null) return Center(child: none);
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              none,
              const SizedBox(height: 6),
              Text(
                'Pick an hour to see what fits',
                style: theme.textTheme.bodyMedium?.copyWith(color: muted),
              ),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final h in ScheduleConstants.classHours)
                    ActionChip(
                      label: Text(ScheduleConstants.hourLabels[h] ?? ''),
                      onPressed: () => widget.onFreeHour!(day, h),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }
    final next =
        now == null
            ? null
            : classes.where((b) => _start(b) > _minutes(now)).firstOrNull;
    final first = classes.first.startHour;
    final last = classes.map((b) => b.endHour).reduce(max);
    return LayoutBuilder(
      builder: (context, box) {
        // Fills the screen when the day is short enough, so most days need no
        // scrolling. Never too short for a class's three lines.
        final least = MediaQuery.textScalerOf(context).scale(62) + 4;
        final hour = ((box.maxHeight - 72) / (last - first + 1)).clamp(
          least,
          least * 1.35,
        );
        double top(int h) => (h - first) * hour;
        return ListView(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 24),
          children: [
            // The strip above already says which day.
            if (!_short) Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
              child: Text(
                '${getDayName(day)} · ${_count(classes.length)}',
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (first > 1 && !_short)
              _freeEdge(day, first - 1, 'Free until ${ScheduleConstants.hourLabels[first]}'),
            SizedBox(
              height: top(last + 1),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(40) + 6,
                    child: _hours(first, last, hour, now),
                  ),
                  Expanded(
                    child: LayoutBuilder(
                      builder:
                          (context, lane) => Stack(
                            children: [
                              for (final (i, block) in classes.indexed)
                                if (i > 0)
                                  if (_gapBefore(classes, i) case final free
                                      when free > 0)
                                    Positioned(
                                      left: 0,
                                      right: 0,
                                      top: top(block.startHour - free),
                                      height: free * hour,
                                      child: _free(day, block.startHour - free, free),
                                    ),
                              for (final laid in TimetableBlockMap.layOut(
                                classes,
                              ))
                                Positioned(
                                  top: top(laid.block.startHour),
                                  height: laid.block.span * hour,
                                  left:
                                      laid.lane *
                                      lane.maxWidth /
                                      laid.laneCount,
                                  width: lane.maxWidth / laid.laneCount,
                                  child: _tile(laid.block, now, next),
                                ),
                            ],
                          ),
                    ),
                  ),
                ],
              ),
            ),
            if (last < ScheduleConstants.classHours.last)
              _freeEdge(day, last + 1, 'Free after ${ScheduleConstants.hourLabels[last + 1]}'),
          ],
        );
      },
    );
  }

  /// The time before the first class or after the last, on one line. Opens the
  /// hour beside the class: that one adds no gap.
  Widget _freeEdge(DayOfWeek day, int hour, String text) =>
      widget.onFreeHour == null
          ? const SizedBox.shrink()
          : Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: EdgeInsets.only(
                left: MediaQuery.textScalerOf(context).scale(40) + 2,
              ),
              child: TextButton.icon(
                onPressed: () => widget.onFreeHour!(day, hour),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: Text(text),
              ),
            ),
          );

  /// When each hour starts, and a mark beside the time it is now. It stays out
  /// of the classes, so it never crosses their words.
  Widget _hours(int first, int last, double hour, DateTime? now) {
    final scheme = Theme.of(context).colorScheme;
    final at = now == null ? null : (_minutes(now) / 60 - 7 - first) * hour;
    return ExcludeSemantics(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          for (var h = first; h <= last; h++)
            Positioned(
              top: (h - first) * hour + 4,
              left: 4,
              child: Text(
                ScheduleConstants.hourLabels[h] ?? '',
                style: AppDesign.tabular(
                  TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
                ),
              ),
            ),
          if (at != null && at >= 0 && at <= (last - first + 1) * hour)
            Positioned(
              top: at - 1.5,
              right: 1,
              child: Container(
                width: 12,
                height: 3,
                decoration: BoxDecoration(
                  color: scheme.error,
                  borderRadius: AppDesign.borderRadiusXxs,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _free(DayOfWeek day, int from, int hours) {
    final scheme = Theme.of(context).colorScheme;
    final open = widget.onFreeHour;
    final avoid = WeekStyle.of(context)?.avoid;
    final block = Container(
      margin: const EdgeInsets.all(2),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: scheme.onSurface.withValues(alpha: 0.045),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              hours == 1 ? '1 hour free' : '$hours hours free',
              style: TextStyle(fontSize: 12.5, color: AppDesign.muted(context)),
            ),
          ),
          if (open != null)
            Icon(Icons.add_rounded, size: 18, color: AppDesign.muted(context)),
        ],
      ),
    );
    if (open == null) return block;
    // Each hour of it is its own button.
    return Stack(
      children: [
        Positioned.fill(child: block),
        Column(
          children: [
            for (var h = from; h < from + hours; h++)
              Expanded(
                child: Semantics(
                  button: true,
                  label:
                      '${getDayName(day)} ${TimeSlotInfo.getHourRangeName([h])} · Free',
                  excludeSemantics: true,
                  onTap: () => open(day, h),
                  child: AppTappable(
                    onTap: () => open(day, h),
                    borderRadius: AppDesign.cardBorderRadius(context),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      alignment: Alignment.topRight,
                      padding: const EdgeInsets.all(10),
                      child:
                          avoid?.contains('${day.name} $h') ?? false
                              ? Icon(
                                Icons.block_rounded,
                                size: 14,
                                color: scheme.onSurfaceVariant,
                                semanticLabel: 'Kept free',
                              )
                              : null,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _tile(CourseBlock block, DateTime? now, CourseBlock? next) {
    final lit = SwapHighlight.tagOf(context, block);
    return SwapHighlight.anchor(context, block, DayClassTile(
        block: block,
        color: widget.palette.colorFor(block.slot.courseCode),
        // Two clashing classes are half as wide: a tag would hide their codes.
        tag: lit == 'Moved' ? lit : (
            now == null
                ? null
                : _start(block) <= _minutes(now) && _minutes(now) < _end(block)
                ? 'Now'
                : identical(block, next)
                ? 'Next'
                : null),
        hasWarning: widget.incompleteSelectionWarnings.any(
          (w) => w.startsWith(block.slot.courseCode),
        ),
        onTap:
            widget.onSlotTap == null ? null : () => widget.onSlotTap!(block),
        onRemove:
            widget.onRemoveSection == null
                ? null
                : () => widget.onRemoveSection!(
                  block.slot.courseCode,
                  block.slot.sectionId,
                ),
      ));
  }

  /// Free hours before class [i], measured from the latest class to end so far:
  /// with a clash on the day, that is not always the one listed above it.
  static int _gapBefore(List<CourseBlock> classes, int i) {
    final ended = classes
        .take(i)
        .map((b) => b.endHour)
        .reduce((a, b) => a > b ? a : b);
    return classes[i].startHour - ended - 1;
  }

  /// Hour 1 is 8:00 AM, and each runs 50 minutes.
  static int _start(CourseBlock b) => (7 + b.startHour) * 60;
  static int _end(CourseBlock b) => (7 + b.endHour) * 60 + 50;
  static int _minutes(DateTime t) => t.hour * 60 + t.minute;
}

/// One class, as tall as it is long.
class DayClassTile extends StatelessWidget {
  const DayClassTile({
    super.key,
    required this.block,
    required this.color,
    required this.hasWarning,
    this.tag,
    this.onTap,
    this.onRemove,
  });

  final CourseBlock block;
  final Color color;
  final bool hasWarning;

  /// "Now" or "Next", on today's classes.
  final String? tag;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    // Course colours are made to be read against the page, so the page's own
    // colour reads on them.
    final ink = Theme.of(context).colorScheme.surface;
    final slot = block.slot;
    final small = TextStyle(fontSize: 12, height: 1.25, color: ink);
    return Semantics(
      label:
          '${tag == null ? '' : '$tag: '}${slot.courseCode} ${slot.sectionId}, ${block.timeRangeLabel}, ${slot.instructor}, ${slot.room}',
      button: true,
      child: Padding(
        padding: const EdgeInsets.all(2),
        child: AppTappable(
          onTap: onTap,
          onColor: ink,
          borderRadius: AppDesign.cardBorderRadius(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 5, 4, 5),
            decoration: BoxDecoration(
              color: color,
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              '${slot.courseCode} ${slot.sectionId}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                height: 1.25,
                                fontWeight: FontWeight.w700,
                                color: ink,
                              ),
                            ),
                          ),
                          if (tag case final tag?) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                              ),
                              decoration: BoxDecoration(
                                color: ink,
                                borderRadius: AppDesign.pillBorderRadius,
                              ),
                              child: Text(
                                tag,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  height: 1.4,
                                  fontWeight: FontWeight.w700,
                                  color: color,
                                ),
                              ),
                            ),
                          ],
                          if (hasWarning) ...[
                            const SizedBox(width: 6),
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 14,
                              color: ink,
                            ),
                          ],
                        ],
                      ),
                      if (slot.courseTitle.isNotEmpty &&
                          slot.courseTitle != slot.courseCode)
                        Text(
                          slot.courseTitle,
                          maxLines: block.span > 1 ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      Text(
                        [
                          // The hours beside it already say when a short one is.
                          if (block.span > 1) block.timeRangeLabel,
                          roomLabel(slot.room),
                          if (slot.instructor.isNotEmpty) slot.instructor,
                        ].join('  ·  '),
                        maxLines: block.span > 1 ? 3 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: small,
                      ),
                    ],
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    onPressed: onRemove,
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Remove ${slot.courseCode} ${slot.sectionId}',
                    color: ink,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

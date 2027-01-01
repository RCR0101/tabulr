import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/app_theme.dart' show readableAccent;
import '../../models/course.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../common/right_click.dart';

/// What a day is drawn with, in Day, Agenda and Calendar alike.

/// "Lecture L1" for "L1".
String sectionLabel(String id) => switch (id.isEmpty ? '' : id[0]) {
  'L' => 'Lecture $id',
  'T' => 'Tutorial $id',
  'P' => 'Lab $id',
  _ => id,
};

/// "2 h 5 min".
String waitLabel(int minutes) => [
  if (minutes >= 60) '${minutes ~/ 60} h',
  if (minutes % 60 > 0) '${minutes % 60} min',
].join(' ');

/// Where the words after the time begin.
double scheduleTimeWidth(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(44);

/// One thing on a day. Times line up on the left and rooms on the right, so
/// either can be read straight down.
class ScheduleRow extends StatelessWidget {
  const ScheduleRow({
    super.key,
    required this.time,
    required this.accent,
    required this.title,
    required this.semanticLabel,
    this.code,
    this.details = const [],
    this.instructor = '',
    this.room,
    this.hours = 1,
    this.clashes = false,
    this.hasWarning = false,
    this.filled = false,
    this.isOver = false,
    this.isCancelled = false,
    this.isLit = false,
    this.onTap,
    this.onLongPress,
    this.onMenu,
    this.onRemove,
    this.removeTooltip,
  });

  final String time;
  final Color accent;
  final String title;
  final String semanticLabel;

  /// In the course's colour, when the title is its name.
  final String? code;
  final List<String> details;
  final String instructor;

  /// '' when a class has none. Null for what needs no room.
  final String? room;
  final double hours;

  /// Shares an hour with something else that day.
  final bool clashes;
  final bool hasWarning;

  /// On a tile of its colour, taller for a longer class.
  final bool filled;

  /// Already over today: one quiet line.
  final bool isOver;
  final bool isCancelled;

  /// Just changed.
  final bool isLit;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final ValueChanged<Offset>? onMenu;
  final VoidCallback? onRemove;
  final String? removeTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    // A phone on its side needs the height for more classes.
    final short = ResponsiveService.isShort(context);
    final fill = isLit || (filled && !isOver && !isCancelled)
        ? accent.withValues(alpha: isLit ? .24 : isDark ? 0.16 : 0.10)
        : null;
    final quiet = scheme.onSurface.withValues(alpha: 0.72);
    final faint = isOver || isCancelled;

    return Semantics(
      label:
          '${isCancelled ? 'Cancelled: ' : isOver ? 'Over: ' : ''}$semanticLabel${clashes ? ', clashes' : ''}',
      button: true,
      child: RightClick(onMenu: onMenu, child: Padding(
        padding: EdgeInsets.symmetric(vertical: filled ? 2 : 0),
        child: AppTappable(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: AppDesign.cardBorderRadius(context),
          child: Container(
            constraints: BoxConstraints(
              minHeight: isOver || short
                  ? 44
                  : filled ? 26 + 34.0 * hours : 48,
            ),
            padding: EdgeInsets.fromLTRB(0, short ? 2 : 5, 6, short ? 2 : 5),
            decoration: BoxDecoration(
              color: fill,
              borderRadius: AppDesign.cardBorderRadius(context),
              border: clashes ? Border.all(color: scheme.error) : null,
            ),
            child: LayoutBuilder(builder: (context, box) => Row(
              children: [
                SizedBox(
                  width: scheduleTimeWidth(context),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      time,
                      style: AppDesign.tabular(TextStyle(
                        fontSize: 12.5,
                        fontWeight: isOver ? FontWeight.w500 : FontWeight.w600,
                        color: quiet,
                      )),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                if (!filled) ...[
                  Container(
                    width: 10,
                    height: 12.0 + 12 * hours,
                    decoration: BoxDecoration(
                      color: accent,
                      borderRadius: AppDesign.borderRadiusXxs,
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        maxLines: isOver ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: isOver ? 13 : 14,
                          height: 1.25,
                          fontWeight: isOver ? FontWeight.w500 : FontWeight.w600,
                          color: faint ? quiet : scheme.onSurface,
                          decoration:
                              isCancelled ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (isCancelled)
                        Text(
                          'Cancelled',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.35,
                            fontWeight: FontWeight.w600,
                            color: quiet,
                          ),
                        )
                      else if (!isOver) ...[
                        Text.rich(
                          TextSpan(children: [
                            if (code != null) TextSpan(
                              text: code,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: readableAccent(
                                  accent,
                                  Color.alphaBlend(
                                    fill ?? Colors.transparent,
                                    theme.scaffoldBackgroundColor,
                                  ),
                                ),
                              ),
                            ),
                            TextSpan(text: [
                              if (code != null) '',
                              ...details,
                              if (box.maxWidth > 560 && instructor.isNotEmpty)
                                instructor,
                            ].join('  ·  ')),
                            if (clashes) TextSpan(
                              text: '  ·  Clashes',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: scheme.error,
                              ),
                            ),
                            if (hasWarning) WidgetSpan(
                              alignment: PlaceholderAlignment.middle,
                              child: Padding(
                                padding: const EdgeInsets.only(left: 6),
                                child: Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: scheme.secondary,
                                ),
                              ),
                            ),
                          ]),
                          style: TextStyle(fontSize: 12, height: 1.35, color: quiet),
                        ),
                        // Never cut short: a student may pick a section by who
                        // teaches it.
                        if (box.maxWidth <= 560 && instructor.isNotEmpty)
                          Text(
                            instructor,
                            style: TextStyle(fontSize: 12, height: 1.35, color: quiet),
                          ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                if (room case final room?)
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .3),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        room.isEmpty ? 'No room' : room,
                        style: TextStyle(
                          fontSize: room.isEmpty || isOver ? 13 : 17,
                          fontWeight: room.isEmpty || isOver
                              ? FontWeight.w500
                              : FontWeight.w700,
                          color: room.isEmpty || faint ? quiet : scheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                if (onRemove != null)
                  IconButton(
                    onPressed: onRemove,
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    tooltip: removeTooltip,
                    color: quiet,
                  )
                else
                  const SizedBox(width: 4),
              ],
            )),
          ),
        ),
      )),
    );
  }
}

/// What is on now, or next: where it is first, and how long there is.
class UpNextCard extends StatelessWidget {
  const UpNextCard({
    super.key,
    required this.color,
    required this.start,
    required this.end,
    required this.minute,
    required this.range,
    required this.title,
    required this.semanticLabel,
    this.room,
    this.details = const [],
    this.clashes = false,
    this.onTap,
    this.onLongPress,
    this.onRemove,
    this.removeTooltip,
  });

  final Color color;

  /// All three since midnight.
  final int start, end, minute;
  final String range;
  final String title;
  final String semanticLabel;

  /// As [ScheduleRow.room].
  final String? room;
  final List<String> details;
  final bool clashes;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onRemove;
  final String? removeTooltip;

  @override
  Widget build(BuildContext context) {
    // Course colours are made to be read against the page, so the page's own
    // colour reads on them.
    final ink = Theme.of(context).colorScheme.surface;
    final isNow = start <= minute;
    final left = (isNow ? end : start) - minute;
    final when = isNow
        ? 'Now, ends in ${waitLabel(left)}'
        : 'Next, in ${waitLabel(left)}';
    return Semantics(
      label: '$when: $semanticLabel${clashes ? ', clashes' : ''}',
      button: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: AppTappable(
          onTap: onTap,
          onLongPress: onLongPress,
          onColor: ink,
          borderRadius: AppDesign.cardBorderRadius(context),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              16, onRemove == null ? 14 : 6, onRemove == null ? 16 : 6, 14),
            decoration: BoxDecoration(
              color: color,
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: DefaultTextStyle.merge(
              style: TextStyle(fontSize: 13.5, height: 1.3, color: ink),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(when, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Text(range),
                      if (onRemove != null)
                        IconButton(
                          onPressed: onRemove,
                          icon: const Icon(Icons.close, size: 16),
                          visualDensity: VisualDensity.compact,
                          tooltip: removeTooltip,
                          color: ink,
                        ),
                    ],
                  ),
                  if (room case final room?)
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        room.isEmpty ? roomLabel(room) : room,
                        style: TextStyle(
                          fontSize: room.isEmpty
                              ? 24
                              : ResponsiveService.isShort(context) ? 30 : 46,
                          height: 1.2,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ),
                  Text(
                    title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  if (details.isNotEmpty || clashes)
                    Text([...details, if (clashes) 'Clashes'].join('  ·  ')),
                  if (isNow) ...[
                    const SizedBox(height: 10),
                    ExcludeSemantics(
                      child: LinearProgressIndicator(
                        value: 1 - left / (end - start),
                        minHeight: 5,
                        color: ink,
                        backgroundColor: ink.withValues(alpha: 0.3),
                        borderRadius: AppDesign.pillBorderRadius,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A small tile for each free hour, at most five to a line.
class FreeHours extends StatelessWidget {
  const FreeHours({
    super.key,
    required this.day,
    required this.hours,
    this.kept,
    this.onPick,
  });

  final DayOfWeek day;
  final List<int> hours;

  /// The hours the student wants kept free, as "M 3".
  final Set<String>? kept;

  /// Null when only looking.
  final ValueChanged<int>? onPick;

  Widget _tile(BuildContext context, int h) {
    final muted = AppDesign.muted(context);
    final isKept = kept?.contains('${day.name} $h') ?? false;
    final face = Container(
      constraints: const BoxConstraints(minHeight: 44),
      margin: const EdgeInsets.all(2),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            Text(
              ScheduleConstants.hourLabels[h] ?? '',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            if (isKept)
              Icon(Icons.block_rounded, size: 13, color: muted, semanticLabel: 'Kept free')
            else if (onPick != null)
              Icon(Icons.add_rounded, size: 14, color: muted),
          ],
        ),
      ),
    );
    final pick = onPick;
    if (pick == null) return face;
    return Semantics(
      button: true,
      label: '${getDayName(day)} ${TimeSlotInfo.getHourRangeName([h])} · Free',
      excludeSemantics: true,
      onTap: () => pick(h),
      child: AppTappable(
        onTap: () => pick(h),
        borderRadius: AppDesign.innerBorderRadius(context),
        behavior: HitTestBehavior.opaque,
        child: face,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: scheduleTimeWidth(context),
        child: Text(
          'Free',
          textAlign: TextAlign.end,
          style: TextStyle(fontSize: 12.5, color: AppDesign.muted(context)),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: Column(
          children: [
            for (var i = 0; i < hours.length; i += 5)
              Row(
                children: [
                  for (final h in hours.skip(i).take(5))
                    Expanded(child: _tile(context, h)),
                ],
              ),
          ],
        ),
      ),
    ],
  );
}

/// "Tomorrow starts at 9AM in F102, CS F211", under today.
class DayAfterLine extends StatelessWidget {
  const DayAfterLine({
    super.key,
    required this.day,
    required this.time,
    required this.room,
    required this.what,
  });

  final String day, time, room, what;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Text.rich(
        TextSpan(
          text: day,
          style: TextStyle(fontWeight: FontWeight.w700, color: theme.colorScheme.onSurface),
          children: [
            TextSpan(
              text: ' starts at $time${room.isEmpty ? '' : ' in $room'}, $what',
              style: TextStyle(
                fontWeight: FontWeight.w400,
                color: AppDesign.muted(context),
              ),
            ),
          ],
        ),
        style: theme.textTheme.bodyMedium,
      ),
    );
  }
}

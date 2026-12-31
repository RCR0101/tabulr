import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../common/tile_row.dart';
import '../day_tiles.dart';
import 'calendar_item.dart';

/// The phone calendar's days, each showing the shape of what is on it.
class CalendarDayTabs extends StatelessWidget {
  const CalendarDayTabs({
    super.key,
    required this.weekStart,
    required this.selected,
    required this.onSelect,
    required this.itemsOn,
    this.today,
  });

  final DateTime weekStart;
  final int selected;
  final ValueChanged<int> onSelect;
  final List<CalendarItem> Function(int day, DateTime date) itemsOn;
  final DateTime? today;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final today = DateUtils.dateOnly(this.today ?? DateTime.now());
    final days = [
      for (var i = 0; i < 7; i++) DateUtils.addDaysToDate(weekStart, i),
    ];
    final items = [
      for (final (i, day) in days.indexed)
        [
          for (final item in itemsOn(i, day))
            if (!item.scrapped) item,
        ],
    ];
    // To 6 PM, or later if something is on.
    final lastHour = [
      ScheduleConstants.classHours.last,
      for (final item in items.expand((d) => d))
        (item.effectiveHour + item.effectiveSpan).ceil() - 1,
    ].reduce(max).clamp(1, 16);

    Widget tab(int i) {
      final current = DateUtils.isSameDay(days[i], today);
      final active = i == selected;
      final ink =
          active
              ? scheme.onPrimaryContainer
              : current
              ? scheme.primary
              : null;
      final weight = active || current ? FontWeight.w700 : FontWeight.w500;
      return AppTappable(
        onTap: () => onSelect(i),
        borderRadius: AppDesign.innerBorderRadius(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Column(
            children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  current ? 'Today' : DayConstants.weekDays[i],
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: ink ?? scheme.onSurfaceVariant,
                    fontWeight: weight,
                  ),
                ),
              ),
              Text(
                '${days[i].day}',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: ink ?? scheme.onSurface,
                  fontWeight: weight,
                ),
              ),
              const SizedBox(height: 5),
              DayTiles(
                spans: [
                  for (final item in items[i])
                    (
                      start: item.effectiveHour,
                      hours: item.effectiveSpan,
                      color: item.color,
                    ),
                ],
                lastHour: lastHour,
                hour: 3.4,
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 10),
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: TileRow(
        selected: selected,
        color: scheme.primaryContainer,
        shape: (day) => day.deflate(1),
        children: [for (var i = 0; i < 7; i++) Expanded(child: tab(i))],
      ),
    );
  }
}

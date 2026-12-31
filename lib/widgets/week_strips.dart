import 'dart:math';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';

/// The week as one strip per day: classes, gaps, and days with no free lunch.
/// With [moving] and [to] it shows the week after that switch.
class WeekStrips extends StatelessWidget {
  const WeekStrips({super.key, required this.week, this.moving, this.to});

  final WeekShape week;
  final Section? moving;
  final Section? to;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final small = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final added = to == null ? const <(DayOfWeek, int)>{} : WeekShape.slotsOf(to!);
    final left =
        moving == null
            ? const <(DayOfWeek, int)>{}
            : WeekShape.slotsOf(moving!).difference(added);
    final last = [
      ScheduleConstants.classHours.last,
      for (final h in week.hours.values) ...h,
      for (final (_, h) in left) h,
    ].reduce(max);
    final previewing = to != null;
    final scaler = MediaQuery.textScalerOf(context);
    final dayWidth = max(34.0, scaler.scale(12) * 2.9);
    final summaryWidth = week.noLunchDays.isEmpty ? max(44.0, scaler.scale(11) * 3) : 78.0;
    // A tint of the class colour, not a warning: some students want gaps.
    final gap = scheme.primary.withValues(alpha: 0.34);

    // Not by colour alone: on some themes the two are close.
    final plus = Icon(Icons.add, size: 12, color: scheme.surface);

    Widget cell(DayOfWeek day, int hour) {
      final (Color fill, Color? line) = switch (null) {
        _ when added.contains((day, hour)) => (AppDesign.success(context), null),
        _ when week.hours[day]!.contains(hour) => (scheme.primary, null),
        _ when left.contains((day, hour)) => (Colors.transparent, scheme.outline),
        _ when week.gapsOn(day).contains(hour) => (
          gap,
          null,
        ),
        _ => (scheme.onSurface.withValues(alpha: 0.05), null),
      };
      return Expanded(
        child: AnimatedContainer(
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppDesign.motionFast,
          height: 24,
          margin: const EdgeInsets.all(1),
          decoration: BoxDecoration(
            color: fill,
            border: line == null ? null : Border.all(color: line),
            borderRadius: AppDesign.borderRadiusXxs,
          ),
          child: added.contains((day, hour)) ? plus : null,
        ),
      );
    }

    Widget row(DayOfWeek day) {
      final count = week.hours[day]!.length;
      final gaps = week.gapsOn(day).length;
      final noLunch = week.noLunchDays.contains(day);
      return Semantics(
        container: true,
        excludeSemantics: true,
        label:
            count == 0
                ? '${getDayName(day)}: free'
                : '${getDayName(day)}: $count hour${count == 1 ? '' : 's'} of classes'
                    '${gaps > 0 ? ', $gaps hour${gaps == 1 ? '' : 's'} of gaps' : ''}'
                    '${noLunch ? ', no lunch break' : ''}',
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Row(
            children: [
              SizedBox(
                width: dayWidth,
                child: Text(
                  DayConstants.shortLabels[day.index],
                  style: theme.textTheme.labelMedium,
                ),
              ),
              for (var h = 1; h <= last; h++) cell(day, h),
              const SizedBox(width: 8),
              SizedBox(
                width: summaryWidth,
                child: Text(
                  count == 0
                      ? 'Free'
                      : noLunch
                      ? '${count}h, no lunch'
                      : '${count}h',
                  style: small,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget key(Color fill, String label, {Color? line, Widget? mark}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: fill,
            border: line == null ? null : Border.all(color: line),
            borderRadius: AppDesign.borderRadiusXxs,
          ),
          child: mark,
        ),
        const SizedBox(width: 6),
        Text(label, style: small),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Padding(
            padding: EdgeInsets.only(left: dayWidth, right: summaryWidth + 8),
            child: LayoutBuilder(builder: (context, box) {
              // Reserve enough cells for each tick, including at large type.
              final minimum = scaler.scale(small?.fontSize ?? 11) * 3.6;
              final step = max(2, (minimum * last / max(1, box.maxWidth)).ceil());
              return Row(children: [
                for (var h = 1; h <= last; h += step)
                  Expanded(
                    flex: min(step, last - h + 1),
                    child: (last - h + 1) * box.maxWidth / last < minimum
                        ? const SizedBox.shrink()
                        : Text(ScheduleConstants.hourLabels[h] ?? '', style: small),
                  ),
              ]);
            }),
          ),
        ),
        const SizedBox(height: 4),
        for (final day in DayOfWeek.values) row(day),
        const SizedBox(height: 12),
        Wrap(
          spacing: 16,
          runSpacing: 6,
          children: [
            key(scheme.primary, 'Class'),
            key(gap, 'Gap'),
            if (previewing) ...[
              key(AppDesign.success(context), 'New time', mark: plus),
              key(Colors.transparent, 'Old time', line: scheme.outline),
            ],
          ],
        ),
      ],
    );
  }
}

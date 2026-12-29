import 'dart:math';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../utils/design_constants.dart';
import 'common/app_tappable.dart';

typedef WeekPerson = ({String name, Color color, Set<String> busy});

/// Several people's weeks as one. An hour is a tile: open when everyone is
/// free, otherwise split into a stripe per person, solid for whoever has class.
class SharedWeekGrid extends StatelessWidget {
  const SharedWeekGrid({
    super.key,
    required this.people,
    required this.isPicked,
    required this.onTap,
    this.daysAcross = false,
  });

  /// Busy hours are `<day index>-<hour>`.
  final List<WeekPerson> people;
  final bool Function(int day, int hour) isPicked;
  final void Function(int day, int hour) onTap;

  /// Phones put the days across the top, as the timetable does.
  final bool daysAcross;

  static const _days = DayConstants.shortLabels;

  /// 8 AM to 6 PM, or later when somebody has a later class.
  static List<int> hoursFor(Iterable<Set<String>> busy) {
    final last = [
      for (final b in busy)
        for (final slot in b) int.parse(slot.split('-').last),
    ].fold(ScheduleConstants.classHours.last, max);
    return [for (var h = 1; h <= last; h++) h];
  }

  static String _start(int hour) =>
      (TimeSlotInfo.hourSlotNames[hour] ?? 'H$hour').split('-').first.trim();

  @override
  Widget build(BuildContext context) {
    final hours = hoursFor(people.map((p) => p.busy));
    final columns = daysAcross ? _days : [for (final h in hours) _start(h)];
    final rows = daysAcross ? [for (final h in hours) _start(h)] : _days;
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 8, 10, 10),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: _side),
              for (final c in columns) Expanded(child: _label(context, c)),
            ],
          ),
          const SizedBox(height: 6),
          for (final (r, row) in rows.indexed)
            Row(
              children: [
                SizedBox(width: _side, child: _label(context, row)),
                for (var c = 0; c < columns.length; c++)
                  Expanded(
                    child:
                        daysAcross
                            ? _tile(context, c, hours[r])
                            : _tile(context, r, hours[c]),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  static const double _side = 46;

  Widget _label(BuildContext context, String text) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelMedium?.copyWith(
        color: AppDesign.muted(context),
        fontWeight: FontWeight.w600,
      ),
    ),
  );

  Widget _tile(BuildContext context, int day, int hour) {
    final scheme = Theme.of(context).colorScheme;
    final radius = AppDesign.innerBorderRadius(context);
    final busy = [
      for (final p in people)
        if (p.busy.contains('$day-$hour')) p.name,
    ];
    final free = busy.isEmpty;
    final picked = free && isPicked(day, hour);
    final green = AppDesign.success(context);
    final says =
        picked
            ? 'picked'
            : free
            ? (people.length > 1 ? 'everyone free' : 'free')
            : people.length > 1
            ? '${busy.join(', ')} busy'
            : 'busy';
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Semantics(
        label: '${_days[day]} ${_start(hour)}, $says',
        button: free,
        selected: picked,
        excludeSemantics: true,
        onTap: free ? () => onTap(day, hour) : null,
        child: Tooltip(
          message: free ? '' : says,
          child: AppTappable(
            onTap: free ? () => onTap(day, hour) : null,
            borderRadius: radius,
            child: AnimatedContainer(
              duration:
                  MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppDesign.animDurationFast,
              height: 42,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color:
                    picked
                        ? scheme.primary
                        : free
                        ? green.withValues(alpha: 0.16)
                        : scheme.surfaceContainerHigh,
                borderRadius: radius,
              ),
              child:
                  free
                      ? Icon(
                        picked ? Icons.check_rounded : Icons.add_rounded,
                        size: picked ? 20 : 16,
                        color: picked ? scheme.onPrimary : green,
                      )
                      : Row(
                        spacing: 1,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final p in people)
                            Expanded(
                              child:
                                  p.busy.contains('$day-$hour')
                                      ? ColoredBox(color: p.color)
                                      : const SizedBox(),
                            ),
                        ],
                      ),
            ),
          ),
        ),
      ),
    );
  }
}

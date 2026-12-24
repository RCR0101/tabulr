import 'dart:math';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable_stats.dart';
import 'timetable/course_palette.dart';

/// Every exam in date order with the free days before it, which is what
/// decides whether an exam week is manageable.
class ExamSpread extends StatelessWidget {
  const ExamSpread({
    super.key,
    required this.exams,
    required this.clusters,
    this.campus,
    this.sideBySide = false,
    this.palette,
  });

  final List<ExamEntry> exams;
  final List<ExamCluster> clusters;

  /// Campus code: the same slot runs at different times on each campus.
  final String? campus;

  /// Midsems beside endsems, where there is room.
  final bool sideBySide;

  /// The colours the courses have on the week.
  final CoursePalette? palette;

  static DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  @override
  Widget build(BuildContext context) {
    if (exams.isEmpty) {
      return Text(
        'No exam dates announced for these courses yet.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final notes = [
      for (final mid in [true, false])
        clusters.where((c) => c.exams.first.isMidSem == mid).length,
    ].reduce(max);
    final blocks = [
      for (final mid in [true, false])
        if (exams.where((e) => e.isMidSem == mid).toList() case final block
            when block.isNotEmpty)
          _block(context, mid, block, sideBySide ? notes : 0),
    ];
    if (sideBySide && blocks.length == 2) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: blocks.first),
          const SizedBox(width: 40),
          Expanded(child: blocks.last),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, block) in blocks.indexed) ...[
          if (i > 0) const SizedBox(height: 32),
          block,
        ],
      ],
    );
  }

  /// [notes] is how many warning lines to leave room for, so that the rows of
  /// both columns line up.
  Widget _block(
    BuildContext context,
    bool mid,
    List<ExamEntry> block,
    int notes,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tight =
        clusters.where((c) => c.exams.first.isMidSem == mid).toList();
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: scheme.onSurfaceVariant,
    );

    return Column(
      children: [
        Text(mid ? 'Midsems' : 'Endsems', style: theme.textTheme.titleMedium),
        for (final c in tight)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: scheme.error,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${c.label}, from ${_date(c.startDate)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (var i = tight.length; i < notes; i++)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('', style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 6),
        for (var i = 0; i < block.length; i++)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              border:
                  i == 0
                      ? null
                      : Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    '${DayConstants.weekDays[block[i].date.weekday - 1]} '
                    '${_date(block[i].date)}',
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                Expanded(
                  flex: 4,
                  child: Column(
                    children: [
                      Text(
                        block[i].courseCode,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: palette?.colorFor(block[i].courseCode),
                        ),
                      ),
                      Text(
                        TimeSlotInfo.getTimeSlotName(
                          block[i].timeSlot,
                          campus: campus,
                        ),
                        textAlign: TextAlign.center,
                        style: quiet,
                      ),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child:
                      i == 0
                          ? const SizedBox.shrink()
                          : _rest(context, block[i - 1], block[i], quiet),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _rest(
    BuildContext context,
    ExamEntry previous,
    ExamEntry exam,
    TextStyle? quiet,
  ) {
    final free = _day(exam.date).difference(_day(previous.date)).inDays - 1;
    return Text(
      switch (free) {
        < 0 => 'same day',
        0 => 'next day',
        1 => '1 day free',
        _ => '$free days free',
      },
      textAlign: TextAlign.end,
      style:
          free > 0
              ? quiet
              : quiet?.copyWith(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w600,
              ),
    );
  }

  static String _date(DateTime d) =>
      '${d.day} ${DayConstants.monthNames[d.month]}';
}

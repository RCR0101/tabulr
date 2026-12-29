import 'common/app_tappable.dart';
import 'dart:math';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../utils/datetime_utils.dart';
import '../models/course.dart';
import '../models/timetable_stats.dart';
import '../utils/design_constants.dart';
import 'timetable/course_palette.dart';
import 'course_exam_actions.dart';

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
        'No exam dates are listed for these courses.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    }
    final blocks = [
      for (final mid in [true, false])
        if (exams.where((e) => e.isMidSem == mid).toList() case final block
            when block.isNotEmpty)
          _block(context, mid, block),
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

  Widget _block(BuildContext context, bool mid, List<ExamEntry> block) {
    final theme = Theme.of(context);
    final tight =
        clusters.where((c) => c.exams.first.isMidSem == mid).toList();
    final days = <DateTime, List<ExamEntry>>{};
    for (final e in block) {
      (days[_day(e.date)] ??= []).add(e);
    }
    final dates = days.keys.toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(mid ? 'Midsems' : 'Compres', style: theme.textTheme.titleMedium),
        for (final c in tight)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: AppDesign.warning(context),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    '${c.label}, from ${formatDayMonth(c.startDate)}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: AppDesign.warning(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        for (final (i, date) in dates.indexed) ...[
          if (i > 0)
            if (date.difference(dates[i - 1]).inDays - 1 case final free
                when free > 0)
              _freeDays(context, free),
          _examDay(
            context,
            date,
            days[date]!,
            afterAnother: i > 0 && date.difference(dates[i - 1]).inDays == 1,
          ),
        ],
      ],
    );
  }

  static const _gutter = 92.0;

  /// One tile for each exam that day, side by side.
  Widget _examDay(
    BuildContext context,
    DateTime date,
    List<ExamEntry> exams, {
    required bool afterAnother,
  }) {
    final theme = Theme.of(context);
    final ink = theme.colorScheme.surface;
    final radius = AppDesign.cardBorderRadius(context);
    final clash = exams.map((e) => e.timeSlot).toSet().length < exams.length;
    // Not by colour alone: the words say why the day is hard.
    final note =
        clash
            ? 'Same time'
            : exams.length > 1
            ? '${exams.length} in a day'
            : afterAnother
            ? 'Next day'
            : null;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: MediaQuery.textScalerOf(context).scale(_gutter),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${DayConstants.weekDays[date.weekday - 1]} '
                  '${formatDayMonth(date)}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (note != null)
                  Text(
                    note,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: clash ? AppDesign.danger(context) : AppDesign.warning(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          for (final exam in exams)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Tooltip(
                  message: 'Past papers · ${exam.courseCode}',
                  child: AppTappable(
                    borderRadius: radius,
                    onColor: ink,
                    onTap: () => openPapers(context, exam.courseCode),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color:
                            palette?.colorFor(exam.courseCode) ??
                            theme.colorScheme.primary,
                        borderRadius: radius,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            exam.courseCode,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: ink,
                            ),
                          ),
                          Text(
                            // May break after the dash, never inside "AM".
                            TimeSlotInfo.getTimeSlotName(
                              exam.timeSlot,
                              campus: campus,
                            ).replaceFirst('-', '-\u200B'),
                            style: theme.textTheme.bodySmall?.copyWith(color: ink),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A slim tile for each free day, so a long rest looks long. Past a week it
  /// stops growing and the words carry on.
  Widget _freeDays(BuildContext context, int free) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsetsDirectional.only(
        start: MediaQuery.textScalerOf(context).scale(_gutter),
      ),
      child: Stack(
        children: [
          Column(
            children: [
              for (var i = 0; i < min(free, 7); i++)
                Container(
                  // The first is tall enough for the words.
                  height: i == 0 ? 24 : 9,
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: scheme.onSurface.withValues(alpha: 0.055),
                    borderRadius: AppDesign.borderRadiusXs,
                  ),
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 5, 12, 0),
            child: Text(
              free == 1 ? '1 day free' : '$free days free',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

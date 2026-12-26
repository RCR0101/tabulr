import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../services/data/exam_seating_service.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';

/// "24 Nov" from a parseable exam date, else null.
String? examDayLabel(String raw) {
  final date = parseExamDate(raw);
  return date == null ? null : formatDayMonth(date);
}

/// When on the day: "9:30 AM to 11:00 AM", or the half of the day where only
/// that is given. Null when neither is.
String? examTimeLabel(String raw) {
  final times = [
    for (final m in RegExp(
      r'0?(\d{1,2}:\d{2})\s*(AM|PM)',
      caseSensitive: false,
    ).allMatches(raw))
      '${m[1]} ${m[2]!.toUpperCase()}',
  ];
  if (times.isNotEmpty) return times.take(2).join(' to ');
  final upper = raw.toUpperCase();
  if (RegExp(r'\bAN\b').hasMatch(upper)) return 'Afternoon';
  if (RegExp(r'\bFN\b').hasMatch(upper)) return 'Morning';
  return null;
}

/// Whole days until the exam; null once it is over or has no readable date.
int? daysToExam(String raw, DateTime now) {
  final date = parseExamDate(raw);
  if (date == null) return null;
  final days =
      DateTime.utc(
        date.year,
        date.month,
        date.day,
      ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  return days < 0 ? null : days;
}

/// One exam and where to sit it. As a [slip] it is the next one: a ticket with
/// the room large enough to read while walking.
class ExamSeatCard extends StatelessWidget {
  const ExamSeatCard({
    super.key,
    required this.exam,
    required this.title,
    required this.room,
    required this.searched,
    required this.slip,
    required this.actions,
    required this.onRemove,
  });

  final ExamSeating exam;

  /// The code as people write it.
  final String title;
  final ExamRoom? room;

  /// Whether rooms were looked up, so a missing one means something.
  final bool searched;
  final bool slip;
  final List<Widget> actions;
  final VoidCallback onRemove;

  String get _who => switch ((room!.idFrom, room!.idTo)) {
    (final from?, final to?) => 'IDs $from to $to',
    _ => 'Everyone taking this course',
  };

  static String _countdown(int days) => switch (days) {
    0 => 'today',
    1 => 'tomorrow',
    _ => 'in $days days',
  };

  @override
  Widget build(BuildContext context) =>
      slip && room != null ? _slip(context) : _row(context);

  /// One piece of text, so it is read out and found as "Room F102".
  Widget _room(BuildContext context, double size) {
    final scheme = Theme.of(context).colorScheme;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Text.rich(
        TextSpan(
          text: 'Room ',
          style: TextStyle(
            fontSize: size < 40 ? 12 : 16,
            color: scheme.onSurfaceVariant,
          ),
          children: [
            TextSpan(
              text: room!.roomNo,
              style: TextStyle(
                fontFamily: 'SpaceGrotesk',
                fontSize: size,
                height: 1.1,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _removeButton(Color color) => IconButton(
    icon: const Icon(Icons.close_rounded, size: 20),
    color: color,
    visualDensity: VisualDensity.compact,
    onPressed: onRemove,
    tooltip: 'Remove course',
  );

  Widget _slip(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = parseExamDate(exam.examDate);
    final days = daysToExam(exam.examDate, DateTime.now());
    final time = examTimeLabel(exam.examDate);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: ClipPath(
        clipper: _TicketClipper(
          radius: AppDesign.cardBorderRadius(context).topLeft.x,
          notchAt: MediaQuery.textScalerOf(context).scale(76),
        ),
        child: ColoredBox(
          color: AppDesign.cardColor(context),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: MediaQuery.textScalerOf(context).scale(76),
                color: scheme.primary,
                padding: const EdgeInsets.fromLTRB(22, 0, 10, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            [
                              if (date != null)
                                '${DayConstants.weekDays[date.weekday - 1]} '
                                    '${formatDayMonth(date)}',
                              if (days != null) _countdown(days),
                            ].join(', '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: scheme.onPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (time != null)
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                time,
                                style: theme.textTheme.titleLarge?.copyWith(
                                  color: scheme.onPrimary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _removeButton(scheme.onPrimary),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _room(context, 64),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (exam.courseTitle.isNotEmpty)
                      Text(exam.courseTitle, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.onSurface.withValues(alpha: 0.06),
                        borderRadius: AppDesign.innerBorderRadius(context),
                      ),
                      child: Text(
                        _who,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, children: actions),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final date = parseExamDate(exam.examDate);
    final days = daysToExam(exam.examDate, DateTime.now());
    final time = examTimeLabel(exam.examDate);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final when = [
      if (time != null) time else if (date == null) exam.examDate,
      if (days != null) _countdown(days),
    ].where((s) => s.isNotEmpty).join(', ');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 14, 8, 8),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (date != null) ...[
                _dateTile(context, date),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (exam.courseTitle.isNotEmpty)
                      Text(
                        exam.courseTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: quiet,
                      ),
                    if (when.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          when,
                          style: quiet?.copyWith(
                            fontWeight: FontWeight.w600,
                            color:
                                days != null && days <= 3
                                    ? AppDesign.warning(context)
                                    : null,
                          ),
                        ),
                      ),
                    if (room != null) ...[
                      const SizedBox(height: 6),
                      _room(context, 24),
                      Text(_who, style: quiet),
                    ],
                  ],
                ),
              ),
              _removeButton(scheme.onSurfaceVariant),
            ],
          ),
          if (searched && room == null) _notFound(context),
          Wrap(spacing: 8, children: actions),
        ],
      ),
    );
  }

  Widget _notFound(BuildContext context) {
    final color = AppDesign.warning(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 12, 6, 4),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No room found',
                  style: text.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                Text(
                  "Your ID is not in this course's seating list",
                  style: text.bodySmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dateTile(BuildContext context, DateTime date) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 56,
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        children: [
          Text(
            '${date.day}',
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 22,
              height: 1.1,
            ),
          ),
          Text(
            DayConstants.monthNames[date.month],
            style: TextStyle(
              color: scheme.onPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded card with a bite out of each side, where a ticket tears.
class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper({required this.radius, required this.notchAt});

  final double radius;
  final double notchAt;

  @override
  Path getClip(Size size) {
    final bites = Path();
    for (final x in [0.0, size.width]) {
      bites.addOval(Rect.fromCircle(center: Offset(x, notchAt), radius: 9));
    }
    return Path.combine(
      PathOperation.difference,
      Path()..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      ),
      bites,
    );
  }

  @override
  bool shouldReclip(_TicketClipper old) =>
      old.radius != radius || old.notchAt != notchAt;
}

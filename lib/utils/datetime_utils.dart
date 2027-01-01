import 'dart:developer' show log;

import '../constants/app_constants.dart';
import '../models/course.dart';

DateTime parseDateTime(dynamic value) {
  if (value == null) {
    return DateTime.now();
  } else if (value is DateTime) {
    return value;
  } else if (value is String) {
    return DateTime.parse(value);
  } else if (value is Map && value['_seconds'] != null) {
    final seconds = value['_seconds'];
    final nanoseconds = value['_nanoseconds'] ?? 0;
    return DateTime.fromMillisecondsSinceEpoch(seconds * 1000 + (nanoseconds ~/ 1000000));
  } else {
    // A Firestore Timestamp, called dynamically so this file (and the
    // generator that imports it) builds without Flutter, e.g. for the MCP
    // server's compiled copy.
    try {
      return (value as dynamic).toDate() as DateTime;
    } catch (e) {
      final parsed = DateTime.tryParse(value.toString());
      // Not SecureLogger, which needs Flutter.
      if (parsed == null) log('Unreadable date', name: 'DATES', error: e);
      return parsed ?? DateTime.now();
    }
  }
}

String getDayName(DayOfWeek day, {bool abbreviated = false}) {
  if (abbreviated) return DayConstants.shortLabels[day.index];
  switch (day) {
    case DayOfWeek.M: return 'Monday';
    case DayOfWeek.T: return 'Tuesday';
    case DayOfWeek.W: return 'Wednesday';
    case DayOfWeek.Th: return 'Thursday';
    case DayOfWeek.F: return 'Friday';
    case DayOfWeek.S: return 'Saturday';
  }
}

/// Abbreviated month, e.g. "Mar". [DayConstants.monthNames] is 1-indexed
/// (index 0 is a placeholder), so the month number is used directly.
String monthAbbrev(int month) => DayConstants.monthNames[month];

/// "12 Mar".
String formatDayMonth(DateTime d) => '${d.day} ${monthAbbrev(d.month)}';

/// "12 Mar 2026".
String formatDayMonthYear(DateTime d) => '${formatDayMonth(d)} ${d.year}';

/// The start of an exam from the seating sheet: "09 March 26 - 04:00 PM to
/// 05:30 PM", or "03/12/2024 FN", where FN is the morning paper and AN the
/// afternoon one. Null for anything else.
DateTime? parseExamDate(String raw) {
  int fullYear(int y) => y < 100 ? y + 2000 : y;

  final timed = RegExp(
    r'(\d{1,2})\s+(\w{3})\w*\s+(\d{2,4})(?:\s*-\s*(\d{1,2}):(\d{2})\s*(AM|PM))?',
    caseSensitive: false,
  ).firstMatch(raw);
  if (timed != null) {
    final name = timed[2]!.toUpperCase();
    final month = DayConstants.monthNames.indexWhere(
      (m) => m.toUpperCase() == name,
    );
    if (month > 0) {
      final hour =
          timed[4] == null
              ? (raw.toUpperCase().endsWith('AN') ? 14 : 9)
              : int.parse(timed[4]!) % 12 + (timed[6]!.toUpperCase() == 'PM' ? 12 : 0);
      return DateTime(
        fullYear(int.parse(timed[3]!)),
        month,
        int.parse(timed[1]!),
        hour,
        int.parse(timed[5] ?? '0'),
      );
    }
  }

  final upper = raw.toUpperCase();
  final parts = upper.replaceAll(RegExp(r'AN|FN|[()]'), '').split('/');
  if (parts.length < 3) return null;
  final day = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  final year = int.tryParse(parts[2]);
  if (day == null || month == null || year == null) return null;
  return DateTime(fullYear(year), month, day, upper.contains('AN') ? 14 : 9);
}

/// "today at 4:12 PM", "yesterday at 9:05 AM", "12 Mar at 4:12 PM", and the year
/// too in another one.
String formatWhen(DateTime when, {DateTime? now}) {
  final at = when.toLocal(), today = now ?? DateTime.now();
  final days = DateTime(today.year, today.month, today.day)
      .difference(DateTime(at.year, at.month, at.day))
      .inDays;
  final day = switch (days) {
    0 => 'today',
    1 => 'yesterday',
    _ => at.year == today.year ? formatDayMonth(at) : formatDayMonthYear(at),
  };
  return '$day at ${(at.hour + 11) % 12 + 1}:${'${at.minute}'.padLeft(2, '0')} ${at.hour < 12 ? 'AM' : 'PM'}';
}

/// Relative for the last week ("just now", "5m ago", "3d ago"), an absolute
/// date beyond that. Shared by the bug reporter and announcement lists.
String formatRelativeDate(DateTime d) {
  final diff = DateTime.now().difference(d);
  if (diff.inMinutes < 1) return 'just now';
  if (diff.inHours < 1) return '${diff.inMinutes}m ago';
  if (diff.inDays < 1) return '${diff.inHours}h ago';
  if (diff.inDays < 7) return '${diff.inDays}d ago';
  return formatDayMonthYear(d);
}

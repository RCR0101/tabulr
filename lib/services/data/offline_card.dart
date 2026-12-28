import 'dart:convert';
import '../../models/course.dart';
import '../../models/timetable.dart';
import 'offline_card_io.dart' if (dart.library.js_interop) 'offline_card_web.dart';

/// A single, explicitly enabled public-to-this-browser copy for the 503 page.
abstract final class OfflineCard {
  static Map<String, dynamic> make(Timetable week) {
    final codes = week.selectedSections.map((s) => s.courseCode).toSet();
    final days = <String, List<String>>{};
    for (final day in DayOfWeek.values) {
      final slots = <(int, String)>[];
      for (final pick in week.selectedSections) {
        for (final entry in pick.section.schedule) {
          if (!entry.days.contains(day) || entry.hours.isEmpty) continue;
          for (final hour in entry.hours) {
            slots.add((hour, [
              TimeSlotInfo.getHourSlotName(hour), pick.courseCode,
              pick.sectionId, pick.section.room,
            ].where((s) => s.isNotEmpty).join(' · ')));
          }
        }
      }
      slots.sort((a,b) => a.$1.compareTo(b.$1));
      if (slots.isNotEmpty) days[day.name] = slots.map((x) => x.$2).toList();
    }
    final exams = <String>[];
    for (final c in week.availableCourses.where((c) => codes.contains(c.courseCode))) {
      for (final (type, exam) in [('Midsem', c.midSemExam), ('Compre', c.endSemExam)]) {
        if (exam == null) continue;
        final when = TimeSlotInfo.getTimeSlotName(exam.timeSlot, campus: week.campus.code);
        exams.add('${exam.date.toIso8601String().substring(0,10)} · $when · ${c.courseCode} · $type');
      }
    }
    exams.sort();
    if (exams.isNotEmpty) days['Exams'] = exams;
    return {'id': week.id, 'name': week.name, 'campus': week.campus.displayName,
      'at': DateTime.now().toIso8601String(), 'days': days};
  }

  static String? get id {
    try {
      return jsonDecode(readCard() ?? '{}')['id'] as String?;
    } catch (_) {
      return null;
    }
  }

  static bool store(Timetable? week) {
    try {
      writeCard(week == null ? null : jsonEncode(make(week)));
      return id == week?.id;
    } catch (_) {
      return false;
    }
  }
}

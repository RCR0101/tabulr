import 'package:flutter/material.dart';
import '../../models/course_announcement.dart';
import '../../models/calendar_event.dart';

enum CalendarItemType { classSlot, exam, announcement, customEvent, academic }

class CalendarItem {
  final CalendarItemType type;
  final String title;
  final String subtitle;
  final int hour;
  final int spanHours;
  final double? fractionalHour;
  final double? fractionalSpan;
  final Color color;
  final String? instructor;
  final String? examDate;
  final String? examRoom;

  /// Set on exams, whose title is "Midsem: CS F211".
  final String? courseCode;
  final CourseAnnouncement? announcement;
  final String slotKey;
  final bool scrapped;
  final CalendarEvent? event;

  CalendarItem({
    required this.type,
    required this.title,
    required this.subtitle,
    required this.hour,
    this.spanHours = 1,
    this.fractionalHour,
    this.fractionalSpan,
    required this.color,
    this.instructor,
    this.examDate,
    this.examRoom,
    this.courseCode,
    this.announcement,
    required this.slotKey,
    this.scrapped = false,
    this.event,
  });

  double get effectiveHour => fractionalHour ?? hour.toDouble();
  double get effectiveSpan => fractionalSpan ?? spanHours.toDouble();
}

/// Each of a day's [items] with its place among those on at the same time, so
/// that none is drawn over another. Things linked by overlaps share a count.
List<({CalendarItem item, int lane, int lanes})> sideBySide(List<CalendarItem> items) {
  double endOf(CalendarItem i) => i.effectiveHour + i.effectiveSpan;
  final sorted = [...items]..sort((a, b) => a.effectiveHour.compareTo(b.effectiveHour));
  final out = <({CalendarItem item, int lane, int lanes})>[];
  final group = <(CalendarItem, int)>[];
  final ends = <double>[];
  void close() {
    out.addAll([for (final (item, lane) in group) (item: item, lane: lane, lanes: ends.length)]);
    group.clear();
    ends.clear();
  }

  for (final item in sorted) {
    if (ends.every((end) => end <= item.effectiveHour)) close();
    var lane = ends.indexWhere((end) => end <= item.effectiveHour);
    if (lane < 0) {
      lane = ends.length;
      ends.add(0);
    }
    ends[lane] = endOf(item);
    group.add((item, lane));
  }
  close();
  return out;
}

class RawSlotGroup {
  final String courseCode;
  final String sectionId;
  final String room;
  final String instructor;
  final Color color;
  final List<int> hours;

  RawSlotGroup({
    required this.courseCode,
    required this.sectionId,
    required this.room,
    required this.instructor,
    required this.color,
    required this.hours,
  });
}

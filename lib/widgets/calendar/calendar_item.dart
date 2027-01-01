import 'dart:math';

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

  /// Set on classes, whose title is the course code.
  final String? courseTitle;
  final String? sectionId;
  final String? room;
  final String? examDate;
  final String? examRoom;

  /// Set on exams, whose title is "CS F211 midsem".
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
    this.courseTitle,
    this.sectionId,
    this.room,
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

/// Each of a day's [items] with the share of the column it gets, so that none is
/// drawn over another. An exam takes most of it from whatever else is on.
List<({CalendarItem item, double left, double width})> sideBySide(List<CalendarItem> items) {
  double endOf(CalendarItem i) => i.effectiveHour + i.effectiveSpan;
  final sorted = [...items]..sort((a, b) => a.effectiveHour.compareTo(b.effectiveHour));
  final out = <({CalendarItem item, double left, double width})>[];

  void place(List<CalendarItem> group, double left, double width) {
    final ends = <double>[];
    final lanes = [
      for (final item in group)
        () {
          var lane = ends.indexWhere((end) => end <= item.effectiveHour);
          if (lane < 0) {
            lane = ends.length;
            ends.add(0);
          }
          ends[lane] = endOf(item);
          return lane;
        }(),
    ];
    for (final (i, item) in group.indexed) {
      out.add((item: item, left: left + width * lanes[i] / ends.length, width: width / ends.length));
    }
  }

  for (var i = 0; i < sorted.length;) {
    // Everything linked by overlaps.
    var end = endOf(sorted[i]);
    var next = i + 1;
    while (next < sorted.length && sorted[next].effectiveHour < end) {
      end = max(end, endOf(sorted[next++]));
    }
    final exams = <CalendarItem>[], rest = <CalendarItem>[];
    for (final item in sorted.sublist(i, next)) {
      (item.type == CalendarItemType.exam ? exams : rest).add(item);
    }
    final share = exams.isEmpty ? 0.0 : rest.isEmpty ? 1.0 : .65;
    place(exams, 0, share);
    place(rest, share, 1 - share);
    i = next;
  }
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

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

  /// Set on exams, whose title is "MidSem: CS F211".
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

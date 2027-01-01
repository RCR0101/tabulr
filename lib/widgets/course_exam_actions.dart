import '../services/data/student_features.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../screens/acad_drives_screen.dart';
import '../screens/exam_seating_screen.dart' deferred as seating;
import '../services/data/campus_service.dart';
import '../services/ui/toast_service.dart';
import 'app_destinations.dart';

typedef UpcomingExam = ({DateTime start, String kind, String time, String code});

UpcomingExam? nextExam(Course course, String campus, {DateTime? now}) {
  final india = (now ?? DateTime.now()).toUtc().add(const Duration(hours: 5, minutes: 30));
  UpcomingExam? next;
  for (final (kind, exam) in [('Midsem', course.midSemExam), ('Compre', course.endSemExam)]) {
    if (exam == null) continue;
    final clock = ExamSlotConstants.campusExamStartTimes[campus]?[exam.timeSlot];
    if (clock == null) continue;
    final d = exam.date;
    final start = DateTime.utc(d.year, d.month, d.day, clock.first, clock.last);
    if (start.isBefore(india) || next != null && !start.isBefore(next.start)) continue;
    next = (code: course.courseCode, kind: kind, start: start,
        time: TimeSlotInfo.getTimeSlotName(exam.timeSlot, campus: campus));
  }
  return next;
}

void openPapers(BuildContext context, String code) {
  Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) =>
      AcadDrivesScreen(initialCourse: code, initialPapers: true)));
}

bool canLookUpExamRoom(Course course, String campus) =>
    StudentFeature.seating.enabled && nextExam(course, campus) != null && campus == CampusService.campusId &&
    AppDestinations.of(DrawerScreen.examSeating).isVisible;

Future<void> openExamRoom(BuildContext context, String code, String campus) async {
  if (!StudentFeature.seating.enabled) {
    ToastService.showInfo('Check the official seating notice.');
    return;
  }
  try {
    await seating.loadLibrary();
    if (!context.mounted || CampusService.campusId != campus || !isSignedIn()) return;
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => seating.ExamSeatingScreen(focusCourse: code)));
  } catch (_) {
    ToastService.showError('Couldn’t open Exam Seating. Check your connection.');
  }
}

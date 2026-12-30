import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/export_options.dart';
import '../../models/timetable.dart';
import 'dart:convert';
import '../data/campus_service.dart';

// Platform-specific implementations
import 'export_service_stub.dart'
    if (dart.library.js_interop) 'export_service_web.dart'
    if (dart.library.io) 'export_service_io.dart';

class ExportService {
  /// Current `.tt` format; unknown versions require an explicit migration.
  static const ttFormatVersion = '1.0';
  /// Saves the timetable as an .ics file, built by the same `exportIcs`
  /// generator as the live feed.
  static Future<String> exportToICS(
    List<SelectedSection> selectedSections, {
    required String campusId,
    String? timetableId,
    String? calendarName,
    ExportOptions options = const ExportOptions(),
  }) async {
    final result = await FirebaseFunctions.instanceFor(
      region: FirebaseConfig.functionsRegion,
    ).httpsCallable('exportIcs').call({
      'selections': selectedSections.map((s) => s.toJson()).toList(),
      'campus': campusId,
      'timetableId': timetableId,
      'calendarName': calendarName,
      'options': {
        'showCourseCode': options.showCourseCode,
        'showCourseTitle': options.showCourseTitle,
        'showSectionId': options.showSectionId,
        'showInstructor': options.showInstructor,
        'showRoom': options.showRoom,
        'showExamDates': options.showExamDates,
      },
    });
    final ics = (result.data as Map)['ics'] as String;
    return await ExportServiceStub.saveIcsContent(ics);
  }

  static Future<String> exportToTTWithFilePicker(Timetable timetable) async {
    try {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final defaultFileName =
          '${timetable.name.replaceAll(RegExp(r'[^\w\s-]'), '')}_$timestamp.tt';

      final customPath = await pickSaveLocationForTT(defaultFileName);
      if (customPath == null) {
        throw Exception('Export cancelled by user');
      }

      return await exportToTT(timetable, customPath: customPath);
    } catch (e) {
      throw Exception('Failed to export .tt file: $e');
    }
  }

  static Future<String> exportToTT(
    Timetable timetable, {
    String? customPath,
  }) async {
    try {
      // The editor loads every offering for clash checks. A backup travels
      // with the student and needs metadata only for their own selections.
      final selected = timetable.selectedSections.map((s) => s.courseCode).toSet();
      final ttData = {
        'version': ttFormatVersion,
        'exportedAt': DateTime.now().toIso8601String(),
        'exportedBy': 'Tabulr',
        'timetable': {
          'id': timetable.id,
          'name': timetable.name,
          'createdAt': timetable.createdAt.toIso8601String(),
          'updatedAt': timetable.updatedAt.toIso8601String(),
          'campus': timetable.campus.toString().split('.').last,
          'creditBasis': timetable.creditBasis.name,
          'projectCount': timetable.projectCount,
          'selectedSections':
              timetable.selectedSections
                  .map(
                    (s) => {
                      'courseCode': s.courseCode,
                      'sectionId': Section.idToStore(s.sectionId),
                      if (s.comCode != null) 'comCode': s.comCode,
                      'section': {
                        'sectionId': Section.idToStore(s.section.sectionId),
                        'type': s.section.type.toString().split('.').last,
                        'instructor': s.section.instructor,
                        'room': s.section.room,
                        'schedule':
                            s.section.schedule
                                .map(
                                  (entry) => {
                                    'days':
                                        entry.days
                                            .map(
                                              (d) =>
                                                  d.toString().split('.').last,
                                            )
                                            .toList(),
                                    'hours': entry.hours,
                                  },
                                )
                                .toList(),
                      },
                    },
                  )
                  .toList(),
          'courses':
              timetable.availableCourses
                  .where((c) => selected.contains(c.courseCode))
                  .map(
                    (c) => {
                      'courseCode': c.courseCode,
                      'courseTitle': c.courseTitle,
                      'lectureCredits': c.lectureCredits,
                      'practicalCredits': c.practicalCredits,
                      'totalCredits': c.totalCredits,
                      'midSemExam':
                          c.midSemExam != null
                              ? {
                                'date': c.midSemExam!.date.toIso8601String(),
                                'timeSlot':
                                    c.midSemExam!.timeSlot
                                        .toString()
                                        .split('.')
                                        .last,
                              }
                              : null,
                      'endSemExam':
                          c.endSemExam != null
                              ? {
                                'date': c.endSemExam!.date.toIso8601String(),
                                'timeSlot':
                                    c.endSemExam!.timeSlot
                                        .toString()
                                        .split('.')
                                        .last,
                              }
                              : null,
                    },
                  )
                  .toList(),
        },
      };

      final jsonString = JsonEncoder.withIndent('  ').convert(ttData);

      return await ExportServiceStub.saveTTContent(jsonString, customPath);
    } catch (e) {
      throw Exception('Failed to export .tt file: $e');
    }
  }

  static Future<String?> pickAndReadTTFile() async {
    return await ExportServiceStub.pickAndReadTTFile();
  }

  static Future<String?> pickSaveLocationForTT(String defaultFileName) async {
    return await ExportServiceStub.pickSaveLocationForTT(defaultFileName);
  }

  static Future<Timetable> importFromTTContent(String ttContent) async {
    try {
      final ttData = jsonDecode(ttContent);

      if (ttData is! Map<String, dynamic> ||
          ttData['version'] == null ||
          ttData['timetable'] is! Map<String, dynamic>) {
        throw Exception('Invalid .tt file format');
      }

      if (ttData['version'] != ttFormatVersion) {
        throw Exception(
          'Unsupported .tt version ${ttData['version']}; supported: $ttFormatVersion',
        );
      }
      final timetableData = ttData['timetable'] as Map<String, dynamic>;
      if (timetableData['courses'] is! List ||
          timetableData['selectedSections'] is! List) {
        throw Exception(
          'Invalid .tt file format: courses and selectedSections must be lists',
        );
      }

      final campusString = timetableData['campus'] as String?;
      final Campus campus =
          campusString != null
              ? Campus.fromCode(campusString.toLowerCase())
              : Campus.hyderabad;

      final courses =
          (timetableData['courses'] as List).map((courseJson) {
            return Course(
              courseCode: courseJson['courseCode'],
              courseTitle: courseJson['courseTitle'],
              lectureCredits: courseJson['lectureCredits'],
              practicalCredits: courseJson['practicalCredits'],
              totalCredits: courseJson['totalCredits'],
              sections: [], // Will be populated from selected sections
              midSemExam:
                  courseJson['midSemExam'] != null
                      ? ExamSchedule(
                        date: DateTime.parse(courseJson['midSemExam']['date']),
                        timeSlot: TimeSlot.values.firstWhere(
                          (e) => e.toString().endsWith(
                            '.${courseJson['midSemExam']['timeSlot']}',
                          ),
                        ),
                      )
                      : null,
              endSemExam:
                  courseJson['endSemExam'] != null
                      ? ExamSchedule(
                        date: DateTime.parse(courseJson['endSemExam']['date']),
                        timeSlot: TimeSlot.values.firstWhere(
                          (e) => e.toString().endsWith(
                            '.${courseJson['endSemExam']['timeSlot']}',
                          ),
                        ),
                      )
                      : null,
            );
          }).toList();

      final selectedSections =
          (timetableData['selectedSections'] as List).map((sectionJson) {
            final sectionData = sectionJson['section'];
            final section = Section(
              sectionId: sectionData['sectionId'],
              type: SectionType.values.firstWhere(
                (e) => e.toString().endsWith('.${sectionData['type']}'),
              ),
              instructor: sectionData['instructor'],
              room: sectionData['room'],
              schedule:
                  (sectionData['schedule'] as List).map((scheduleJson) {
                    return ScheduleEntry(
                      days:
                          (scheduleJson['days'] as List)
                              .map(
                                (dayString) => DayOfWeek.values.firstWhere(
                                  (e) => e.toString().endsWith('.$dayString'),
                                ),
                              )
                              .toList(),
                      hours: List<int>.from(scheduleJson['hours']),
                    );
                  }).toList(),
            );

            return SelectedSection(
              courseCode: sectionJson['courseCode'],
              sectionId: sectionJson['sectionId'],
              section: section,
              comCode: (sectionJson['comCode'] as num?)?.toInt(),
            );
          }).toList();

      // Create and return timetable with a new ID and updated timestamps
      // This ensures the imported timetable doesn't conflict with existing ones
      final now = DateTime.now();
      final originalName = timetableData['name'] ?? 'Imported Timetable';

      return Timetable(
        id:
            now.millisecondsSinceEpoch
                .toString(), // Always generate a new unique ID
        name: originalName,
        createdAt: now, // Set creation time to now
        updatedAt: now, // Set update time to now
        campus: campus,
        availableCourses: courses,
        selectedSections: selectedSections,
        clashWarnings: [], // Will be recalculated
        // Missing from files saved before these were written.
        creditBasis:
            CreditBasis.values.asNameMap()[timetableData['creditBasis']] ??
            CreditBasis.units,
        projectCount: (timetableData['projectCount'] as num?)?.toInt() ?? 0,
      );
    } catch (e) {
      throw Exception('Failed to import .tt file: $e');
    }
  }

  static Future<Timetable> importFromTT(String filePath) async {
    try {
      final ttContent = await ExportServiceStub.readTTFile(filePath);
      return await importFromTTContent(ttContent);
    } catch (e) {
      throw Exception('Failed to import .tt file: $e');
    }
  }

  static Future<Timetable?> importFromTTWithFilePicker() async {
    try {
      final ttContent = await pickAndReadTTFile();
      if (ttContent == null) return null; // User cancelled
      return await importFromTTContent(ttContent);
    } catch (e) {
      throw Exception('Failed to import .tt file: $e');
    }
  }

  // Many mobile GPUs cap textures at 4096px a side, and toImage() fails above
  // that.
  static const double _maxExportImageDimension = 4000.0;
  static const double _preferredExportPixelRatio = 3.0;

  static Future<String> exportToPNG(GlobalKey key, {String? customPath}) async {
    try {
      final RenderRepaintBoundary boundary =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;

      final Size size = boundary.size;
      final double longestSide = math.max(size.width, size.height);
      double pixelRatio = _preferredExportPixelRatio;
      if (longestSide > 0 &&
          longestSide * pixelRatio > _maxExportImageDimension) {
        pixelRatio = (_maxExportImageDimension / longestSide).clamp(
          1.0,
          _preferredExportPixelRatio,
        );
      }

      final ui.Image image = await boundary.toImage(pixelRatio: pixelRatio);
      final ByteData? byteData = await image.toByteData(
        format: ui.ImageByteFormat.png,
      );

      if (byteData == null) {
        throw Exception('Failed to convert image to bytes');
      }

      final Uint8List pngBytes = byteData.buffer.asUint8List();

      return await ExportServiceStub.savePngBytes(pngBytes, customPath);
    } catch (e) {
      throw Exception('Failed to export PNG: $e');
    }
  }
}

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/ui/export_service.dart';

import '../helpers/test_data.dart';

/// Builds a minimal valid `.tt` payload. Callers can tweak the returned map
/// before encoding to exercise edge cases.
Map<String, dynamic> validTtMap({String campus = 'hyderabad'}) => {
      'version': '1.0',
      'timetable': {
        'name': 'My TT',
        'campus': campus,
        'courses': [
          {
            'courseCode': 'CS F111',
            'courseTitle': 'Computer Programming',
            'lectureCredits': 3.0,
            'practicalCredits': 1.0,
            'totalCredits': 4.0,
            'midSemExam': {
              'date': '2026-03-10T00:00:00.000',
              'timeSlot': 'MS1',
            },
            'endSemExam': {
              'date': '2026-05-10T00:00:00.000',
              'timeSlot': 'FN',
            },
          },
        ],
        'selectedSections': [
          {
            'courseCode': 'CS F111',
            'sectionId': 'L1',
            'section': {
              'sectionId': 'L1',
              'type': 'L',
              'instructor': 'Prof X',
              'room': 'F101',
              'schedule': [
                {
                  'days': ['M', 'W', 'F'],
                  'hours': [1],
                },
              ],
            },
          },
        ],
      },
    };

void main() {
  test('a backup contains only selected courses, even with a loaded catalog', () async {
    final dir = Directory.systemTemp.createTempSync('tt');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final chosen in [<SelectedSection>[], [makeSelectedSection()]]) {
      final tt = makeTimetable(
        courses: [
          makeCourse(),
          makeCourse(courseCode: 'ME F333', courseTitle: 'Unrelated course'),
        ],
        selectedSections: chosen,
      );
      await ExportService.exportToTT(tt, customPath: dir.path);
      final raw = await File('${dir.path}/timetable.tt').readAsString();
      expect(raw, isNot(contains('ME F333')));
      expect(raw, isNot(contains('Unrelated course')));
      final restored = await ExportService.importFromTTContent(raw);
      expect(restored.availableCourses.map((c) => c.courseCode),
          chosen.map((s) => s.courseCode));
    }
  });

  test('a saved file keeps what the timetable counts in', () async {
    final dir = Directory.systemTemp.createTempSync('tt');
    addTearDown(() => dir.deleteSync(recursive: true));
    final tt = makeTimetable(
      selectedSections: [makeSelectedSection().withComCode(1234)],
    ).copyWith(creditBasis: CreditBasis.hours, projectCount: 2);
    await ExportService.exportToTT(tt, customPath: dir.path);
    final Timetable back = await ExportService.importFromTT('${dir.path}/timetable.tt');
    expect((back.creditBasis, back.projectCount, back.selectedSections.single.comCode),
        (CreditBasis.hours, 2, 1234));
  });

  group('importFromTTContent', () {
    test('parses a valid .tt payload', () async {
      final tt = await ExportService.importFromTTContent(jsonEncode(validTtMap()));

      expect(tt.name, 'My TT');
      expect(tt.campus, Campus.hyderabad);
      expect(tt.availableCourses, hasLength(1));
      expect(tt.availableCourses.first.courseCode, 'CS F111');
      expect(tt.availableCourses.first.midSemExam?.timeSlot, TimeSlot.MS1);
      expect(tt.availableCourses.first.endSemExam?.timeSlot, TimeSlot.FN);
      expect(tt.selectedSections, hasLength(1));
      expect(tt.selectedSections.first.section.type, SectionType.L);
      expect(tt.selectedSections.first.section.schedule.first.days,
          containsAll([DayOfWeek.M, DayOfWeek.W, DayOfWeek.F]));
      // Imported timetables always get a freshly generated id.
      expect(tt.id, isNotEmpty);
      expect(tt.clashWarnings, isEmpty);
    });

    test('parses each campus value', () async {
      for (final entry in {
        'pilani': Campus.pilani,
        'hyderabad': Campus.hyderabad,
        'goa': Campus.goa,
      }.entries) {
        final tt = await ExportService.importFromTTContent(
            jsonEncode(validTtMap(campus: entry.key)));
        expect(tt.campus, entry.value);
      }
    });

    test('defaults to hyderabad for an unknown campus string', () async {
      final tt = await ExportService.importFromTTContent(
          jsonEncode(validTtMap(campus: 'atlantis')));
      expect(tt.campus, Campus.hyderabad);
    });

    test('defaults to hyderabad when campus is missing', () async {
      final map = validTtMap();
      (map['timetable'] as Map).remove('campus');
      final tt = await ExportService.importFromTTContent(jsonEncode(map));
      expect(tt.campus, Campus.hyderabad);
    });

    test('falls back to a default name when name is missing', () async {
      final map = validTtMap();
      (map['timetable'] as Map).remove('name');
      final tt = await ExportService.importFromTTContent(jsonEncode(map));
      expect(tt.name, 'Imported Timetable');
    });

    test('handles empty course and section lists', () async {
      final map = validTtMap();
      (map['timetable'] as Map)['courses'] = [];
      (map['timetable'] as Map)['selectedSections'] = [];
      final tt = await ExportService.importFromTTContent(jsonEncode(map));
      expect(tt.availableCourses, isEmpty);
      expect(tt.selectedSections, isEmpty);
    });

    test('rejects unknown or incorrectly typed format versions', () async {
      for (final version in ['2.0', '1.1', '', 1.0, true, <String>[]]) {
        final map = validTtMap()..['version'] = version;
        await expectLater(
          ExportService.importFromTTContent(jsonEncode(map)),
          throwsA(
            predicate((e) => e.toString().contains('Unsupported .tt version')),
          ),
        );
      }
    });

    test('rejects malformed roots and required collections', () async {
      for (final value in [
        null,
        [],
        'text',
        {'version': '1.0', 'timetable': []},
      ]) {
        await expectLater(
          ExportService.importFromTTContent(jsonEncode(value)),
          throwsA(
            predicate((e) => e.toString().contains('Invalid .tt file format')),
          ),
        );
      }
      for (final key in ['courses', 'selectedSections']) {
        final map = validTtMap();
        map['timetable'] = Map<String, dynamic>.from(map['timetable'] as Map)
          ..[key] = null;
        await expectLater(
          ExportService.importFromTTContent(jsonEncode(map)),
          throwsA(predicate((e) => e.toString().contains('must be lists'))),
        );
      }
    });

    test('throws on missing version', () async {
      final map = validTtMap()..remove('version');
      expect(() => ExportService.importFromTTContent(jsonEncode(map)),
          throwsA(isA<Exception>()));
    });

    test('throws on missing timetable', () async {
      final map = validTtMap()..remove('timetable');
      expect(() => ExportService.importFromTTContent(jsonEncode(map)),
          throwsA(isA<Exception>()));
    });

    test('throws on malformed JSON', () async {
      expect(() => ExportService.importFromTTContent('{not valid json'),
          throwsA(isA<Exception>()));
    });

    test('throws on an unknown section type', () async {
      final map = validTtMap();
      ((map['timetable'] as Map)['selectedSections'] as List).first['section']
          ['type'] = 'Z';
      expect(() => ExportService.importFromTTContent(jsonEncode(map)),
          throwsA(isA<Exception>()));
    });
  });
}

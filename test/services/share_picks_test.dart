// Links from the MCP server; workers/tabulr-mcp/test/tools.test.mjs checks
// that it writes these same ones.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/data/timetable_sharing_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';

void main() {
  final snap = jsonDecode(
    File('workers/tabulr-mcp/test/fixtures/hyderabad-mini.json').readAsStringSync(),
  ) as Map;
  final courses = [
    for (final e in (snap['courses'] as Map).entries)
      Course.fromJson(Map<String, dynamic>.from(e.value as Map), courseCode: e.key as String),
  ];
  Future<SharedTimetableData?> open(String link, {Campus campus = Campus.hyderabad, List<Course>? from}) =>
      TimetableSharingService.sharedFromPicks(
        AppRoutes.shareCodeInText(link)!, campus, () async => from ?? courses);
  Matcher refuses(String text) =>
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains(text)));

  test('opens the sections named in the link', () async {
    final data = await open('https://tabulr.net/s/hyderabad.CSF212_L1_P1.MATHF211_L1_T1');
    expect([for (final s in data!.sections) '${s.courseCode} ${s.sectionId}'],
        ['CS F212 L1', 'CS F212 P1', 'MATH F211 L1', 'MATH F211 T1']);
    expect(data.creditBasis, CreditBasis.units);
  });

  test('finds codes and ids printed with spaces and brackets', () async {
    final source = courses.first;
    final odd = Course.fromJson({
      ...source.toJson(),
      'sections': [
        {...source.sections.first.toJson(), 'sectionId': 'L2R\nM'},
      ],
    }, courseCode: 'BITS F240 (RMIT)');
    final data = await open('https://tabulr.net/s/goa.BITSF240%28RMIT%29_L2RM', campus: Campus.goa, from: [odd]);
    expect(data!.sections.single.courseCode, 'BITS F240 (RMIT)');
    expect(data.sections.single.sectionId, 'L2R\nM');
  });

  test('says what is wrong instead of importing part of it', () async {
    await expectLater(open('https://tabulr.net/s/pilani.CSF212_L1'), refuses('is for Pilani'));
    await expectLater(open('https://tabulr.net/s/hyderabad.CSF212_L1_P99'), refuses('CSF212 P99'));
    await expectLater(open('https://tabulr.net/s/hyderabad.CSF999_L1'), refuses('CSF999 L1'));
  });

  test('an ordinary share code is left to Firestore', () async {
    expect(await open('https://tabulr.net/s/5f2c9b1a-0000-4000-8000-abcdefabcdef'), isNull);
    expect(await open('hyderabad'), isNull);
  });
}

// The MCP server runs a JS build of this generator (tool/mcp_generator.dart).
// Both must give the same options on workers/tabulr-mcp's golden file; the
// node test there checks the JS side.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';

void main() {
  test('the app generator gives the MCP golden options', () async {
    const dir = 'workers/tabulr-mcp/test/fixtures';
    final snap = jsonDecode(File('$dir/hyderabad-mini.json').readAsStringSync()) as Map;
    final golden = jsonDecode(File('$dir/generator-golden.json').readAsStringSync()) as Map;
    final req = golden['request'] as Map;
    final courses = [
      for (final e in (snap['courses'] as Map).entries)
        Course.fromJson(Map<String, dynamic>.from(e.value as Map), courseCode: e.key as String),
    ];
    final out = await TimetableGenerator.generateTimetables(
      courses,
      TimetableConstraints(
        mandatoryCourses: [for (final c in req['mandatory'] as List) c as String],
        freeDayPreference: [DayOfWeek.S],
        requireFreeDays: true,
      ),
      maxTimetables: req['limit'] as int,
    );
    final got = [
      for (final tt in out) [for (final s in tt.sections) '${s.courseCode} ${s.sectionId}']..sort(),
    ];
    expect(got, golden['options']);
  });
}

// The app's timetable generator, compiled to JS for the MCP server
// (workers/tabulr-mcp). Same code as the app, so the two can't drift.
//
//   dart compile js -O2 --no-source-maps -o workers/tabulr-mcp/src/generator.js tool/mcp_generator.dart
//
// Exposes globalThis.tabulrGenerate(coursesJson, requestJson) -> Promise<string>
// and globalThis.tabulrSolutions(filesJson) -> string ({paperId: solutionId}).
// coursesJson: {code: timetableDoc} as stored in campuses/<c>/timetable.
// requestJson: {mandatory, optional?, optionalTarget?, freeDays?, earliest?,
//   latest?, maxHoursPerDay?, preferredInstructors?, avoidedInstructors?,
//   minimizeGaps?, protectLunch?, campus, limit?, hours?}  (hours: count in credit hours)
import 'dart:convert';
import 'dart:js_interop';

import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/acad_file.dart';
import 'package:timetable_maker/models/acad_resource_type.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/credit_mix.dart';
import 'package:timetable_maker/services/core/timetable_repair_service.dart';
import 'package:timetable_maker/services/core/week_options.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';

@JS('tabulrGenerate')
external set _tabulrGenerate(JSFunction f);

@JS('tabulrSolutions')
external set _tabulrSolutions(JSFunction f);

@JS('tabulrRepair')
external set _tabulrRepair(JSFunction f);

void main() {
  _tabulrRepair = ((JSString input) => _repair(input.toDart).toJS).toJS;
  _tabulrGenerate =
      ((JSString courses, JSString request) =>
              _generate(
                courses.toDart,
                request.toDart,
              ).then((s) => s.toJS).toJS)
          .toJS;
  _tabulrSolutions =
      ((JSString files) =>
              jsonEncode({
                for (final e
                    in acadSolutionsFor([
                      for (final f in jsonDecode(files.toDart) as List)
                        AcadFile.fromJson(Map<String, dynamic>.from(f as Map)),
                    ]).entries)
                  e.key: e.value.id,
              }).toJS)
          .toJS;
}

String _repair(String input) {
  try {
    final req = jsonDecode(input) as Map;
    final courses = {
      for (final e in (req['courses'] as Map).entries)
        e.key as String: Course.fromJson(e.value, courseCode: e.key),
    };
    final current = [
      for (final pair in req['picks'] as List)
        SelectedSection(
          courseCode: pair[0],
          sectionId: pair[1],
          section: courses[pair[0]]!.sections.firstWhere(
            (s) => s.sectionId == pair[1],
          ),
        ),
    ];
    var limited = false;
    var unlock = <String>{};
    final plans = TimetableRepairService.planSectionRepair(
      currentSections: current,
      availableCourses: courses.values.toList(),
      courseCode: req['course'],
      unavailableSectionIds: _strings(req['unavailable']).toSet(),
      preferences: TimetableRepairPreferences(
        lockedCourseCodes: _strings(req['locked']).toSet(),
        maxAdditionalChanges: req['maxAdditionalChanges'] ?? 2,
        preserveInstructors: req['preserveInstructors'] ?? true,
        preserveFreeDays: req['preserveFreeDays'] ?? true,
      ),
      onUnlockSuggestion: (codes) => unlock = codes,
      onLimit: () => limited = true,
    );
    final before = WeekShape.of(current.map((p) => p.section));
    return jsonEncode({
      'limited': limited,
      if (unlock.isNotEmpty) 'unlock': unlock.toList(),
      'plans': [
        for (final plan in plans.take(5))
          {
            'picks': [
              for (final p in plan.newSections) [p.courseCode, p.sectionId],
            ],
            'changes': [
              for (final c in plan.changes)
                {
                  'course': c.courseCode,
                  'from': c.fromSectionId,
                  'to': c.toSectionId,
                  'requested': c.requested,
                  'instructor_changed': c.instructorChanged,
                },
            ],
            'gained_free_days': [
              for (final d in WeekShape.of(
                plan.newSections.map((s) => s.section),
              ).freeDays.difference(before.freeDays))
                d.name,
            ],
            'lost_free_days': [for (final d in plan.lostFreeDays) d.name],
            'gap_hours_change':
                WeekShape.of(plan.newSections.map((s) => s.section)).gapHours -
                before.gapHours,
          },
      ],
    });
  } catch (e) {
    return jsonEncode({'error': e.toString()});
  }
}

List<DayOfWeek> _days(Object? v) => [
  for (final d in (v as List? ?? const []))
    DayOfWeek.values.firstWhere(
      (x) => x.name == d,
      orElse:
          () =>
              throw FormatException(
                'Unknown day "$d"; use M, T, W, Th, F or S.',
              ),
    ),
];

List<String> _strings(Object? v) => [
  for (final s in (v as List? ?? const [])) s.toString(),
];

Future<String> _generate(String coursesJson, String requestJson) async {
  try {
    final docs = (jsonDecode(coursesJson) as Map).cast<String, dynamic>();
    final req = (jsonDecode(requestJson) as Map).cast<String, dynamic>();
    final courses = [
      for (final e in docs.entries)
        Course.fromJson(
          Map<String, dynamic>.from(e.value as Map),
          courseCode: e.key,
        ),
    ];
    final basis = req['hours'] == true ? CreditBasis.hours : CreditBasis.units;
    final ceiling = req['maxCredits'] as num?;
    final must = _strings(req['mandatory']);
    final blocked = _strings(req['blockedTimes']).toSet();
    final labs = _strings(req['blockedLabs']).toSet();
    final lunch = req['requireLunch'] == true;
    if (blocked.isNotEmpty || labs.isNotEmpty || lunch) {
      bool excluded(Section section) =>
          section.isUnscheduled ||
          WeekShape.slotsOf(section).any((slot) {
            final (day, hour) = slot;
            final key = '${day.name} $hour';
            return blocked.contains(key) ||
                (section.type == SectionType.P && labs.contains(key)) ||
                (lunch && ScheduleConstants.lunchHours.contains(hour));
          });
      for (final c in courses) {
        final types = c.sections.map((s) => s.type).toSet();
        c.sections.removeWhere(excluded);
        if (types.any((t) => !c.sections.any((s) => s.type == t))) {
          if (must.contains(c.courseCode)) {
            throw FormatException(
              'No section combination for ${c.courseCode} meets the required time exclusions.',
            );
          }
          c.sections.clear();
        }
      }
    }
    if (ceiling != null) {
      final required = courses.where((c) => must.contains(c.courseCode));
      if (required.any((c) => !c.offersBasis(basis))) {
        throw FormatException(
          'Cannot verify the load in ${basis.label} for all mandatory courses.',
        );
      }
      final load = required.fold(0.0, (n, c) => n + c.variantOn(basis)!.amount);
      if (ceiling > capFor(basis) || load > ceiling) {
        throw FormatException(
          'Mandatory load is $load ${basis.label}. Requested limit $ceiling, campus limit ${capFor(basis)}.',
        );
      }
    }
    final constraints = TimetableConstraints(
      maxCredits: ceiling?.toDouble(),
      mandatoryCourses: _strings(req['mandatory']),
      optionalCourses: _strings(req['optional']),
      optionalTarget: req['optionalTarget'] as int?,
      freeDayPreference: _days(req['freeDays']),
      requireFreeDays: _days(req['freeDays']).isNotEmpty,
      earliestStartSlot: req['earliest'] as int?,
      latestEndSlot: req['latest'] as int?,
      requireHoursWindow: req['earliest'] != null || req['latest'] != null,
      maxHoursPerDay: (req['maxHoursPerDay'] as int?) ?? 10,
      preferredInstructors: _strings(req['preferredInstructors']),
      avoidedInstructors: _strings(req['avoidedInstructors']),
      minimizeGaps: req['minimizeGaps'] == true,
      protectLunchBreak: req['protectLunch'] == true,
      creditBasis: basis,
    );
    final campus = (req['campus'] ?? 'hyderabad').toString();
    final out = await TimetableGenerator.generateTimetables(
      courses,
      constraints,
      maxTimetables: (req['limit'] as int?) ?? 5,
    );
    String exam(ExamSchedule? e) =>
        e == null
            ? '-'
            : '${e.date.toIso8601String().substring(0, 10)} '
                '${ExamSlotConstants.campusTimeSlotNames[campus]?[e.timeSlot] ?? e.timeSlot.name}';
    final byCode = {for (final c in courses) c.courseCode: c};
    return jsonEncode({
      'options': [
        for (final (i, tt) in out.indexed)
          {
            'rank': i + 1,
            'credits': tt.totalCredits,
            'pros': tt.pros,
            'cons': tt.cons,
            'sections': [
              for (final s in tt.sections)
                {
                  'course': s.courseCode,
                  'section': s.sectionId,
                  'instructor': s.section.instructor,
                  'room': s.section.room,
                  'times': [
                    for (final e in s.section.schedule)
                      '${e.days.map((d) => d.name).join()} '
                          '${e.hours.map((h) => ScheduleConstants.hourLabels[h] ?? '$h').join(',')}',
                  ],
                },
            ],
            'exams': {
              for (final code in {for (final s in tt.sections) s.courseCode})
                code: {
                  'midsem': exam(byCode[code]?.midSemExam),
                  'compre': exam(byCode[code]?.endSemExam),
                },
            },
          },
      ],
    });
  } catch (e) {
    return jsonEncode({'error': e.toString().replaceFirst('Exception: ', '')});
  }
}

part of 'timetable_generator_controller.dart';

/// Preferences are independent of the current registration load. A preset
/// never swaps out the student's course choices or their credit basis.
class GeneratorPreset {
  const GeneratorPreset(this.name, this.settings, this.weights);
  final String name;
  final TimetableConstraints settings;
  final Map<RankAxis, AxisImportance> weights;

  factory GeneratorPreset.capture(
    String name,
    TimetableGeneratorController controller,
  ) => GeneratorPreset(
    name,
    controller.buildConstraints(),
    controller.axisImportance,
  );

  static final examples = [
    GeneratorPreset(
      'Start at 10 or later',
      TimetableConstraints(earliestStartSlot: 3, requireHoursWindow: true),
      const {},
    ),
    GeneratorPreset(
      'Keep Friday free',
      TimetableConstraints(
        freeDayPreference: [DayOfWeek.F],
        requireFreeDays: true,
      ),
      const {},
    ),
    GeneratorPreset(
      'Compact week',
      TimetableConstraints(minimizeGaps: true, protectLunchBreak: true),
      const {RankAxis.freeDays: AxisImportance.high},
    ),
  ];

  String encode() {
    final s = settings;
    return jsonEncode({
      'name': name,
      'hours': s.maxHoursPerDay,
      'start': s.earliestStartSlot,
      'end': s.latestEndSlot,
      'strictWindow': s.requireHoursWindow,
      'strictDays': s.requireFreeDays,
      'strictLunch': s.requireLunchFree,
      'lunch': s.protectLunchBreak,
      'days': s.freeDayPreference.map((d) => d.name).toList(),
      'gaps': s.minimizeGaps,
      'backToBack': s.avoidBackToBackClasses,
      'time': s.timeOfDayPreference.name,
      'mid': s.preferredMidsemSlot?.name,
      'endsem': s.preferredCompreSlot?.name,
      'avoid': [
        for (final t in s.avoidTimes) [t.day.name, t.hours],
      ],
      'labs': [
        for (final t in s.avoidLabs) [t.day.name, t.hours],
      ],
      'preferred': s.preferredInstructors,
      'excluded': s.avoidedInstructors,
      'instructors': {
        for (final e in s.instructorRankings.entries)
          e.key: [
            e.value.lectureInstructors,
            e.value.practicalInstructors,
            e.value.tutorialInstructors,
          ],
      },
      'weights': {for (final e in weights.entries) e.key.name: e.value.name},
    });
  }

  static GeneratorPreset? decode(String row) {
    try {
      final data = jsonDecode(row) as Map<String, dynamic>;
      List<String> names(dynamic list) => List<String>.from(list as List);
      // Saved before names were all written one way.
      List<String> people(dynamic list) => [
        for (final who in list as List) readableNames(who as String),
      ];
      int slot(dynamic n) {
        if (n is! int || n < 1 || n > 12) throw const FormatException();
        return n;
      }

      List<int> hours(dynamic list) => (list as List).map(slot).toList();
      final start = data['start'] == null ? null : slot(data['start']);
      final end = data['end'] == null ? null : slot(data['end']);
      if ((start ?? 1) > (end ?? 12)) return null;
      final s = TimetableConstraints(
        maxHoursPerDay: slot(data['hours']),
        earliestStartSlot: start,
        latestEndSlot: end,
        requireHoursWindow: data['strictWindow'],
        requireFreeDays: data['strictDays'],
        requireLunchFree: data['strictLunch'],
        protectLunchBreak: data['lunch'],
        freeDayPreference:
            names(data['days']).map(DayOfWeek.values.byName).toList(),
        minimizeGaps: data['gaps'],
        avoidBackToBackClasses: data['backToBack'],
        timeOfDayPreference: TimeOfDayPreference.values.byName(data['time']),
        preferredMidsemSlot:
            data['mid'] == null
                ? null
                : TimeSlotInfo.getMidSemSlots().byName(data['mid']),
        preferredCompreSlot:
            data['endsem'] == null
                ? null
                : TimeSlotInfo.getEndSemSlots().byName(data['endsem']),
        avoidTimes: [
          for (final t in data['avoid'])
            TimeAvoidance(
              day: DayOfWeek.values.byName(t[0]),
              hours: hours(t[1]),
            ),
        ],
        avoidLabs: [
          for (final t in data['labs'])
            LabAvoidance(
              day: DayOfWeek.values.byName(t[0]),
              hours: hours(t[1]),
            ),
        ],
        preferredInstructors: people(data['preferred']),
        avoidedInstructors: people(data['excluded']),
        instructorRankings: {
          for (final e in (data['instructors'] as Map).entries)
            e.key as String: InstructorRankings(
              lectureInstructors: people(e.value[0]),
              practicalInstructors: people(e.value[1]),
              tutorialInstructors: people(e.value[2]),
            ),
        },
      );
      return GeneratorPreset(data['name'], s, {
        for (final e in (data['weights'] as Map).entries)
          RankAxis.values.byName(e.key): AxisImportance.values.byName(e.value),
      });
    } catch (_) {
      return null;
    }
  }
}

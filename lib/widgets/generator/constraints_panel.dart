import '../common/app_button_styles.dart';
import '../../utils/name_utils.dart';
import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../models/timetable_constraints.dart';
import '../../services/core/timetable_generator_controller.dart';
import '../../services/core/week_options.dart';
import '../../services/data/campus_service.dart';
import '../../utils/datetime_utils.dart';
import '../common/app_dropdown.dart';
import 'constraint_controls.dart';
import 'instructor_avoidance_dialog.dart';
import 'instructor_ranking_dialog.dart';
import '../common/app_dialog.dart';
import 'slot_picker_dialog.dart';

/// Every preference the generator understands, shared with the trim screen.
class ConstraintsPanel extends StatefulWidget {
  const ConstraintsPanel({
    super.key,
    required this.controller,
    required this.availableCourses,
    this.showInstructors = true,
    this.title,
  });

  final TimetableGeneratorController controller;
  final List<Course> availableCourses;

  /// Off when trimming, which has no mandatory courses to read instructors
  /// from.
  final bool showInstructors;

  final String? title;

  @override
  State<ConstraintsPanel> createState() => _ConstraintsPanelState();
}

class _ConstraintsPanelState extends State<ConstraintsPanel> {
  TimetableGeneratorController get _c => widget.controller;

  /// Always every preference, in the open: what is set is where it is set.
  @override
  Widget build(BuildContext context) {
    final noCourses = _c.mandatoryCourses.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.title case final title?)
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        const ConstraintHeading('Days and times'),
        _freeDays(),
        ConstraintRow(
          label: 'I’d like',
          below: _c.protectLunchBreak
              ? RequireToggle(
                  value: _c.requireLunchFree,
                  onChanged: (v) => _c.requireLunchFree = v,
                )
              : null,
          child: _wrap([
            _chip('Fewer gaps', _c.minimizeGaps, (v) => _c.minimizeGaps = v),
            // Clearing it also drops requireLunchFree; that is in the
            // controller's setter.
            _chip('Lunch free, 12 to 2 PM', _c.protectLunchBreak, (v) => _c.protectLunchBreak = v),
            _chip('No back-to-back classes', _c.avoidBackToBack, (v) => _c.avoidBackToBack = v),
          ]),
        ),
        _hoursWindow(),
        ConstraintRow(
          label: 'Prefer classes in the',
          child: _wrap([
            for (final (label, value) in const [
              ('Morning', TimeOfDayPreference.morning),
              ('Afternoon', TimeOfDayPreference.afternoon),
            ])
              _chip(label, _c.timeOfDayPreference == value,
                  (v) => _c.timeOfDayPreference = v ? value : TimeOfDayPreference.none),
          ]),
        ),
        ConstraintRow(
          label: 'Most hours in a day',
          isSmall: true,
          child: NumberStepper(
            label: '${_c.maxHoursPerDay}',
            onLess: _c.maxHoursPerDay <= 1 ? null : () => _c.maxHoursPerDay--,
            onMore: _c.maxHoursPerDay >= 12 ? null : () => _c.maxHoursPerDay++,
          ),
        ),
        _list('Times to avoid', _addTimeAvoidance, [
          for (final (index, a) in _c.avoidTimes.indexed)
            RemovableChip(
              label: '${getDayName(a.day, abbreviated: true)} ${_formatAvoidTimeHours(a.hours)}',
              onRemove: () => _c.removeTimeAvoidance(index),
            ),
        ]),
        _list('Times to avoid labs', _addLabAvoidance, [
          for (final (index, a) in _c.avoidLabs.indexed)
            RemovableChip(
              label: '${getDayName(a.day, abbreviated: true)} ${_formatAvoidTimeHours(a.hours)}',
              onRemove: () => _c.removeLabAvoidance(index),
            ),
        ]),
        if (widget.showInstructors) ...[
          const ConstraintHeading('Instructors'),
          _list('Avoid', noCourses ? null : _addInstructorAvoidance, [
            for (final (index, name) in _c.avoidedInstructors.indexed)
              RemovableChip(
                label: name,
                onRemove: () => _c.removeAvoidedInstructor(index),
              ),
          ], hint: noCourses ? 'Choose courses first' : null),
          _list('Prefer', noCourses ? null : _showInstructorRankingDialog, [
            for (final MapEntry(key: code, value: ranked) in _c.instructorRankings.entries)
              RemovableChip(
                label: '$code · ${_topOf(ranked)}',
                onRemove: () => _c.setInstructorRankings({..._c.instructorRankings}..remove(code)),
              ),
          ], action: _c.instructorRankings.isEmpty ? 'Rank' : 'Change', hint: noCourses ? 'Choose courses first' : null),
        ],
        const ConstraintHeading('Exams'),
        _exam('Midsem time', _c.preferredMidsemSlot, TimeSlotInfo.getMidSemSlots(),
            (slot) => _c.preferredMidsemSlot = slot),
        _exam('Compre time', _c.preferredCompreSlot, TimeSlotInfo.getEndSemSlots(),
            (slot) => _c.preferredCompreSlot = slot),
      ],
    );
  }

  Widget _wrap(List<Widget> children) => Wrap(
    spacing: 6,
    runSpacing: 6,
    alignment: WrapAlignment.end,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: children,
  );

  Widget _chip(String label, bool value, ValueChanged<bool> onChanged) => FilterChip(
    label: Text(label),
    labelPadding: const EdgeInsets.symmetric(horizontal: 3),
    selected: value,
    onSelected: onChanged,
  );

  /// Things added one at a time, and the button that adds them.
  Widget _list(
    String label,
    VoidCallback? onAdd,
    List<Widget> chips, {
    String action = 'Add',
    String? hint,
  }) => ConstraintRow(
    label: label,
    hint: hint,
    isSmall: chips.isEmpty,
    child: _wrap([
      ...chips,
      TextButton.icon(
        onPressed: onAdd,
        icon: Icon(action == 'Add' ? Icons.add : Icons.sort, size: 18),
        label: Text(action),
        style: AppButtonStyles.compact,
      ),
    ]),
  );

  Widget _exam(
    String label,
    TimeSlot? value,
    List<TimeSlot> slots,
    ValueChanged<TimeSlot?> onChanged,
  ) {
    // Too wide for a phone once the text is large, so it takes a line and fills it.
    final large = MediaQuery.textScalerOf(context).scale(1) > 1.2;
    return ConstraintRow(
    label: label,
    isSmall: !large,
    child: AppDropdown<TimeSlot?>(
      isExpanded: large,
      value: value,
      items: [
        const DropdownMenuItem<TimeSlot?>(value: null, child: Text('Any')),
        for (final slot in slots)
          DropdownMenuItem(
            value: slot,
            child: Text(TimeSlotInfo.getTimeSlotName(slot, campus: CampusService.campusId)),
          ),
      ],
      onChanged: onChanged,
    ),
    );
  }

  /// Numbered in the order they were tapped, which is how much each is wanted.
  Widget _freeDays() {
    final wanted = _c.freeDayPreference;
    return ConstraintRow(
      label: 'Days you want free',
      hint: 'Tap the one you want most first',
      below: wanted.isEmpty
          ? null
          : RequireToggle(
              value: _c.requireFreeDays,
              onChanged: (v) => _c.requireFreeDays = v,
            ),
      child: _wrap([
        for (final day in DayOfWeek.values)
          FilterChip(
            label: Text([
              if (wanted.length > 1 && wanted.contains(day)) '${wanted.indexOf(day) + 1}.',
              getDayName(day, abbreviated: true),
            ].join(' ')),
            labelPadding: const EdgeInsets.symmetric(horizontal: 3),
            showCheckmark: false,
            selected: wanted.contains(day),
            onSelected: (_) => _c.toggleFreeDayPreference(day),
          ),
      ]),
    );
  }

  /// Soft "no classes before X / after Y" window. The first and last hour are
  /// no bound at all.
  Widget _hoursWindow() {
    final start = _c.earliestStartSlot ?? 1, end = _c.latestEndSlot ?? 12;
    Widget pick(int value, int from, int to, String Function(int) label, ValueChanged<int> onChanged) =>
        AppDropdown<int>(
          value: value,
          items: [
            for (var h = from; h <= to; h++) DropdownMenuItem(value: h, child: Text(label(h))),
          ],
          onChanged: (h) => onChanged(h ?? value),
        );
    return ConstraintRow(
      label: 'Classes between',
      hint: _c.requireHoursWindow ? null : 'Others can still appear, but rank lower',
      below: _c.hasHoursWindow
          ? RequireToggle(
              value: _c.requireHoursWindow,
              onChanged: (v) => _c.requireHoursWindow = v,
            )
          : null,
      child: _wrap([
        pick(start, 1, end, WeekShape.clock, (h) => _c.setHoursWindow(startSlot: h, endSlot: end)),
        const Text('to'),
        // An hour ends where the next begins.
        pick(end, start, 12, (h) => WeekShape.clock(h + 1), (h) => _c.setHoursWindow(startSlot: start, endSlot: h)),
      ]),
    );
  }

  static String _topOf(InstructorRankings r) => [
    for (final (kind, names) in [
      ('L', r.lectureInstructors),
      ('P', r.practicalInstructors),
      ('T', r.tutorialInstructors),
    ])
      if (names.isNotEmpty) '$kind: ${names.first}${names.length > 1 ? ' +${names.length - 1}' : ''}',
  ].join(', ');

  String _formatAvoidTimeHours(List<int> hours) {
    if (hours.isEmpty) return '';

    // Picked slots can be disjoint, so format each run separately.
    final sorted = [...hours]..sort();
    final runs = <List<int>>[];
    for (final h in sorted) {
      if (runs.isNotEmpty && h == runs.last.last + 1) {
        runs.last.add(h);
      } else {
        runs.add([h]);
      }
    }
    return runs
        .map((run) => run.length == 1
            ? TimeSlotInfo.getHourSlotName(run.first)
            : TimeSlotInfo.getHourRangeName(run))
        .join(', ');
  }

  Future<void> _addTimeAvoidance() async {
    // Existing avoided hours per day → the dialog locks them, and we merge into
    // the same-day entry so there's one clean chip per day.
    final existing = <DayOfWeek, Set<int>>{};
    for (final a in widget.controller.avoidTimes) {
      existing.putIfAbsent(a.day, () => <int>{}).addAll(a.hours);
    }

    final result = await AppDialog.open<({DayOfWeek day, List<int> hours})>(
      context: context,
      builder:
          (_) => SlotPickerDialog(
            title: 'Times to avoid',
            subtitle: 'Keep these hours free of classes',
            icon: Icons.event_busy_outlined,
            taken: existing,
          ),
    );

    // Merging into the same-day entry lives in the controller.
    if (result != null && mounted) {
      widget.controller.addTimeAvoidance(
        TimeAvoidance(day: result.day, hours: result.hours),
      );
    }
  }

  Future<void> _addLabAvoidance() async {
    // Existing avoided lab hours per day → the dialog locks them, and we merge
    // into the same-day entry so there's one clean chip per day.
    final existing = <DayOfWeek, Set<int>>{};
    for (final a in widget.controller.avoidLabs) {
      existing.putIfAbsent(a.day, () => <int>{}).addAll(a.hours);
    }

    final result = await AppDialog.open<({DayOfWeek day, List<int> hours})>(
      context: context,
      builder:
          (_) => SlotPickerDialog(
            title: 'Lab times to avoid',
            subtitle: 'Keep these hours free of labs only',
            icon: Icons.science_outlined,
            taken: existing,
          ),
    );

    if (result != null && mounted) {
      widget.controller.addLabAvoidance(
        LabAvoidance(day: result.day, hours: result.hours),
      );
    }
  }

  Future<void> _addInstructorAvoidance() async {
    // Get instructors organized by course and section type to avoid duplicates
    final Map<String, Map<String, List<String>>> courseSectionInstructors = {};
    final Set<String> seenInstructorsLower = <String>{};

    for (final courseCode in [...widget.controller.mandatoryCourses, ...widget.controller.optionalCourses]) {
      final course = widget.availableCourses.firstWhere(
        (c) => c.courseCode == courseCode,
        orElse: () => Course(
          courseCode: courseCode,
          courseTitle: 'Unknown',
          lectureCredits: 0,
          practicalCredits: 0,
          totalCredits: 0,
          sections: [],
        ),
      );

      final sectionTypeInstructors = <String, Set<String>>{
        'Lecture': <String>{},
        'Tutorial': <String>{},
        'Practical': <String>{},
      };

      // Track seen instructors per section type to avoid duplicates within each section type
      final sectionTypeSeenLower = <String, Set<String>>{
        'Lecture': <String>{},
        'Tutorial': <String>{},
        'Practical': <String>{},
      };

      for (final section in course.sections) {
        if (section.instructor.isNotEmpty) {
          String sectionType = 'Lecture'; // default
          if (section.type.toString().contains('SectionType.L')) {
            sectionType = 'Lecture';
          } else if (section.type.toString().contains('SectionType.T')) {
            sectionType = 'Tutorial';
          } else if (section.type.toString().contains('SectionType.P')) {
            sectionType = 'Practical';
          }

          // Split comma-separated instructors into individual instructors
          final instructorList = section.instructor.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty && !isPlaceholderName(s));
          for (final instructor in instructorList) {
            final instructorLower = instructor.toLowerCase();

            // Only add if we haven't seen this instructor in this section type before
            if (!sectionTypeSeenLower[sectionType]!.contains(instructorLower)) {
              sectionTypeSeenLower[sectionType]!.add(instructorLower);
              sectionTypeInstructors[sectionType]!.add(instructor);

              // Also track globally to avoid duplicates across courses
              seenInstructorsLower.add(instructorLower);
            }
          }
        }
      }

      // Convert sets to sorted lists and filter out empty section types
      final filteredSectionInstructors = <String, List<String>>{};
      for (final entry in sectionTypeInstructors.entries) {
        if (entry.value.isNotEmpty) {
          filteredSectionInstructors[entry.key] = entry.value.toList()..sort();
        }
      }

      if (filteredSectionInstructors.isNotEmpty) {
        courseSectionInstructors[courseCode] = filteredSectionInstructors;
      }
    }

    final result = await AppDialog.open<List<String>>(
      context: context,
      builder: (context) => InstructorAvoidanceDialog(
        courseSectionInstructors: courseSectionInstructors,
        currentlyAvoided: widget.controller.avoidedInstructors,
      ),
    );

    if (result != null && mounted) {
      // Keys are "courseCode-sectionType-instructorName"; the name is rejoined
      // in case it contained hyphens of its own.
      widget.controller.addAvoidedInstructors(result
          .map((key) => key.split('-'))
          .where((parts) => parts.length >= 3)
          .map((parts) => parts.sublist(2).join('-')));
    }
  }

  Future<void> _showInstructorRankingDialog() async {
    final Map<String, Map<String, List<String>>> courseSectionInstructors = {};

    for (final courseCode in [...widget.controller.mandatoryCourses, ...widget.controller.optionalCourses]) {
      final course = widget.availableCourses
          .where((c) => c.courseCode == courseCode)
          .firstOrNull;
      if (course == null) continue; // from a preset, not offered now

      courseSectionInstructors[courseCode] = {
        'L': [],
        'P': [],
        'T': [],
      };

      for (final section in course.sections) {
        final sectionTypeStr = section.type.toString().split('.').last;
        if (courseSectionInstructors[courseCode]!.containsKey(sectionTypeStr)) {
          final instructor = section.instructor.trim();
          if (instructor.isNotEmpty &&
              !isPlaceholderName(instructor) &&
              !courseSectionInstructors[courseCode]![sectionTypeStr]!.contains(instructor)) {
            courseSectionInstructors[courseCode]![sectionTypeStr]!.add(instructor);
          }
        }
      }
    }

    final result = await AppDialog.open<Map<String, InstructorRankings>>(
      context: context,
      builder: (context) => InstructorRankingDialog(
        courseSectionInstructors: courseSectionInstructors,
        currentRankings: Map.from(widget.controller.instructorRankings),
      ),
    );

    if (result != null && mounted) widget.controller.setInstructorRankings(result);
  }

}

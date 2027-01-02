import 'dart:convert';
import 'plan_journal.dart';
import 'package:flutter/foundation.dart';
import '../../models/course.dart';
import '../../models/timetable_constraints.dart';
import '../ui/secure_logger.dart';
import 'timetable_generator.dart';
import 'timetable_ranker.dart';
import '../../utils/name_utils.dart';

part 'generator_preset.dart';

enum ConstraintRelaxation { hoursWindow, freeDays, lunchBreak }

extension ConstraintRelaxationLabel on ConstraintRelaxation {
  String get label => switch (this) {
    ConstraintRelaxation.hoursWindow => 'Allow classes outside the window',
    ConstraintRelaxation.freeDays => 'Make preferred free days optional',
    ConstraintRelaxation.lunchBreak => 'Allow classes during lunch',
  };

  String get detail => switch (this) {
    ConstraintRelaxation.hoursWindow =>
      'Classes outside your hours can appear, but come lower.',
    ConstraintRelaxation.freeDays =>
      'Tabulr still tries to keep those days free, but can use them if it has to.',
    ConstraintRelaxation.lunchBreak =>
      'Tabulr still tries to keep lunch free, but can use it if it has to.',
  };
}

/// Holds everything the generator form collects, and runs the generation.
/// Listen to the whole controller or to one [slice]. Collections are
/// unmodifiable, so every change goes through a setter.
class TimetableGeneratorController extends ChangeNotifier {
  /// Narrow subscriptions, so a panel only rebuilds for the state it reads.
  final ChangeNotifier courses = _Slice();
  final ChangeNotifier constraints = _Slice();
  final ChangeNotifier importance = _Slice();
  final ChangeNotifier results = _Slice();

  /// Notifies the whole-controller listeners plus each affected slice.
  void _changed(List<ChangeNotifier> slices) {
    for (final slice in slices) {
      (slice as _Slice).fire();
    }
    notifyListeners();
  }

  @override
  void dispose() {
    for (final slice in [courses, constraints, importance, results]) {
      slice.dispose();
    }
    super.dispose();
  }

  final List<String> _mandatoryCourses = [];
  final List<String> _optionalCourses = [];
  final List<TimeAvoidance> _avoidTimes = [];
  final List<LabAvoidance> _avoidLabs = [];
  final List<String> _preferredInstructors = [];
  final List<String> _avoidedInstructors = [];
  final List<DayOfWeek> _freeDayPreference = [];
  final Map<String, InstructorRankings> _instructorRankings = {};
  final Map<RankAxis, AxisImportance> _axisImportance = {};

  List<String> get mandatoryCourses => List.unmodifiable(_mandatoryCourses);
  List<String> get optionalCourses => List.unmodifiable(_optionalCourses);
  List<TimeAvoidance> get avoidTimes => List.unmodifiable(_avoidTimes);
  List<LabAvoidance> get avoidLabs => List.unmodifiable(_avoidLabs);
  List<String> get preferredInstructors => List.unmodifiable(_preferredInstructors);
  List<String> get avoidedInstructors => List.unmodifiable(_avoidedInstructors);
  List<DayOfWeek> get freeDayPreference => List.unmodifiable(_freeDayPreference);
  Map<String, InstructorRankings> get instructorRankings =>
      Map.unmodifiable(_instructorRankings);

  /// Per-axis importance for the ranker's TOPSIS weights. Absent = Normal.
  Map<RankAxis, AxisImportance> get axisImportance =>
      Map.unmodifiable(_axisImportance);

  int? _optionalTarget;
  int _maxHoursPerDay = 8;
  bool _avoidBackToBack = false;
  bool _minimizeGaps = false;
  bool _protectLunchBreak = false;
  int? _earliestStartSlot;
  int? _latestEndSlot;
  bool _requireHoursWindow = false;
  bool _requireFreeDays = false;
  bool _requireLunchFree = false;
  TimeOfDayPreference _timeOfDayPreference = TimeOfDayPreference.none;
  TimeSlot? _preferredMidsemSlot;
  TimeSlot? _preferredCompreSlot;

  /// "Any N of M electives", clamped to the number of optionals selected.
  int? get optionalTarget {
    final t = _optionalTarget;
    if (t == null) return null;
    return _optionalCourses.isEmpty ? null : t.clamp(1, _optionalCourses.length);
  }

  set optionalTarget(int? value) {
    if (_optionalTarget == value) return;
    _optionalTarget = value;
    _changed([courses]);
  }

  int get maxHoursPerDay => _maxHoursPerDay;
  set maxHoursPerDay(int value) {
    if (_maxHoursPerDay == value) return;
    _maxHoursPerDay = value;
    _changed([constraints]);
  }

  bool get avoidBackToBack => _avoidBackToBack;
  set avoidBackToBack(bool value) {
    if (_avoidBackToBack == value) return;
    _avoidBackToBack = value;
    _changed([constraints]);
  }

  bool get minimizeGaps => _minimizeGaps;
  set minimizeGaps(bool value) {
    if (_minimizeGaps == value) return;
    _minimizeGaps = value;
    _changed([constraints]);
  }

  /// Turning lunch protection off also drops its "require", which would
  /// otherwise still filter.
  bool get protectLunchBreak => _protectLunchBreak;
  set protectLunchBreak(bool value) {
    if (_protectLunchBreak == value) return;
    _protectLunchBreak = value;
    if (!value) _requireLunchFree = false;
    _changed([constraints]);
  }

  bool get requireLunchFree => _requireLunchFree;
  set requireLunchFree(bool value) {
    if (_requireLunchFree == value) return;
    _requireLunchFree = value;
    _changed([constraints]);
  }

  int? get earliestStartSlot => _earliestStartSlot;
  set earliestStartSlot(int? value) {
    if (_earliestStartSlot == value) return;
    _earliestStartSlot = value;
    _syncHoursWindowRequirement();
    _changed([constraints]);
  }

  int? get latestEndSlot => _latestEndSlot;
  set latestEndSlot(int? value) {
    if (_latestEndSlot == value) return;
    _latestEndSlot = value;
    _syncHoursWindowRequirement();
    _changed([constraints]);
  }

  bool get hasHoursWindow =>
      _earliestStartSlot != null || _latestEndSlot != null;

  void _syncHoursWindowRequirement() {
    if (!hasHoursWindow) _requireHoursWindow = false;
  }

  /// Sets both ends of the class-hours window in one notification. A full 1–12
  /// range means "no bound", which is represented as nulls.
  void setHoursWindow({required int startSlot, required int endSlot}) {
    final start = startSlot <= 1 ? null : startSlot;
    final end = endSlot >= 12 ? null : endSlot;
    if (_earliestStartSlot == start && _latestEndSlot == end) return;
    _earliestStartSlot = start;
    _latestEndSlot = end;
    _syncHoursWindowRequirement();
    _changed([constraints]);
  }

  void clearHoursWindow() {
    if (!hasHoursWindow && !_requireHoursWindow) return;
    _earliestStartSlot = null;
    _latestEndSlot = null;
    _requireHoursWindow = false;
    _changed([constraints]);
  }

  bool get requireHoursWindow => _requireHoursWindow;
  set requireHoursWindow(bool value) {
    if (_requireHoursWindow == value) return;
    _requireHoursWindow = value;
    _changed([constraints]);
  }

  bool get requireFreeDays => _requireFreeDays;
  set requireFreeDays(bool value) {
    if (_requireFreeDays == value) return;
    _requireFreeDays = value;
    _changed([constraints]);
  }

  TimeOfDayPreference get timeOfDayPreference => _timeOfDayPreference;
  set timeOfDayPreference(TimeOfDayPreference value) {
    if (_timeOfDayPreference == value) return;
    _timeOfDayPreference = value;
    _changed([constraints]);
  }

  TimeSlot? get preferredMidsemSlot => _preferredMidsemSlot;
  set preferredMidsemSlot(TimeSlot? value) {
    if (_preferredMidsemSlot == value) return;
    _preferredMidsemSlot = value;
    _changed([constraints]);
  }

  TimeSlot? get preferredCompreSlot => _preferredCompreSlot;
  set preferredCompreSlot(TimeSlot? value) {
    if (_preferredCompreSlot == value) return;
    _preferredCompreSlot = value;
    _changed([constraints]);
  }

  RankingResult? rankingResult;
  List<RankedTimetable> get rankedTimetables => rankingResult?.ranked ?? const [];
  bool isGenerating = false;

  /// What generated timetables are counted in. Set from the screen's toggle.
  CreditBasis creditBasis = CreditBasis.units;

  void setCreditBasis(CreditBasis basis) {
    if (creditBasis == basis) return;
    creditBasis = basis;
    // Courses of the other basis can't be part of this run. The getters are
    // unmodifiable, so clear the private lists.
    _mandatoryCourses.clear();
    _optionalCourses.clear();
    _changed([courses, constraints]);
  }

  /// Empties one of the two course lists.
  void clearCourses({required bool mandatory}) {
    final list = mandatory ? _mandatoryCourses : _optionalCourses;
    if (list.isEmpty) return;
    list.clear();
    _changed([courses]);
  }

  TimetableConstraints buildConstraints() {
    return TimetableConstraints(
      creditBasis: creditBasis,
      mandatoryCourses: mandatoryCourses,
      optionalCourses: optionalCourses,
      optionalTarget: optionalTarget,
      avoidTimes: avoidTimes,
      avoidLabs: avoidLabs,
      maxHoursPerDay: _maxHoursPerDay,
      preferredInstructors: preferredInstructors,
      avoidedInstructors: avoidedInstructors,
      avoidBackToBackClasses: _avoidBackToBack,
      instructorRankings: instructorRankings,
      freeDayPreference: freeDayPreference,
      minimizeGaps: _minimizeGaps,
      timeOfDayPreference: _timeOfDayPreference,
      protectLunchBreak: _protectLunchBreak,
      earliestStartSlot: _earliestStartSlot,
      latestEndSlot: _latestEndSlot,
      requireHoursWindow: _requireHoursWindow,
      requireFreeDays: _requireFreeDays,
      requireLunchFree: _requireLunchFree,
      preferredMidsemSlot: _preferredMidsemSlot,
      preferredCompreSlot: _preferredCompreSlot,
    );
  }

  Future<RankingResult> generate(List<Course> availableCourses) async {
    isGenerating = true;
    _changed([results]);

    try {
      final constraints = buildConstraints();
      final timetables = await SecureLogger.measureAsync(
        'timetable_generation',
        () => TimetableGenerator.generateTimetables(
          availableCourses,
          constraints,
          maxTimetables: 50,
          // The shortlist is chosen with the same weights the ranking uses.
          importance: _axisImportance,
        ),
        {
          'mandatory_count': _mandatoryCourses.length,
          'optional_count': _optionalCourses.length,
        },
      );

      // If the hard constraints leave nothing, return the reasons so the UI can
      // explain.
      var pool = timetables;
      if (TimetableRanker.hasHardConstraints(constraints)) {
        pool = timetables.where((tt) => TimetableRanker.meetsHardConstraints(tt, constraints)).toList();
        if (pool.isEmpty) {
          rankingResult = RankingResult(
            ranked: const [],
            activeAxes: const [],
            axisWeights: const {},
            unmetIntents: TimetableRanker.hardConflictDiagnosis(timetables, constraints),
          );
          isGenerating = false;
          _changed([results]);
          return rankingResult!;
        }
      }

      // Survivors are ordered by intent (Pareto tiers + TOPSIS), not by an
      // opaque linear score. Axis weights come from the user's importance picks.
      rankingResult = TimetableRanker.rank(pool, constraints, availableCourses, importance: _axisImportance);
      isGenerating = false;
      _changed([results]);
      return rankingResult!;
    } catch (e) {
      isGenerating = false;
      _changed([results]);
      rethrow;
    }
  }

  // ── Courses ────────────────────────────────────────────────────────────────

  void addMandatoryCourse(String courseCode) {
    if (_mandatoryCourses.contains(courseCode)) return;
    _mandatoryCourses.add(courseCode);
    _optionalCourses.remove(courseCode);
    _changed([courses]);
  }

  void removeMandatoryCourse(String courseCode) {
    if (!_mandatoryCourses.remove(courseCode)) return;
    _changed([courses]);
  }

  void addOptionalCourse(String courseCode) {
    if (_optionalCourses.contains(courseCode) ||
        _mandatoryCourses.contains(courseCode)) {
      return;
    }
    _optionalCourses.add(courseCode);
    _changed([courses]);
  }

  void removeOptionalCourse(String courseCode) {
    if (!_optionalCourses.remove(courseCode)) return;
    _changed([courses]);
  }

  /// Promotes a batch of codes to mandatory (the auto-CDC path). Returns how
  /// many were newly added, and notifies once rather than per course.
  int addMandatoryCourses(Iterable<String> courseCodes) {
    var added = 0;
    var changed = false;
    for (final code in courseCodes) {
      // A promotion out of the optional list is a change even when the code is
      // already mandatory, so `added` alone can't decide whether to notify.
      if (_optionalCourses.remove(code)) changed = true;
      if (!_mandatoryCourses.contains(code)) {
        _mandatoryCourses.add(code);
        added++;
        changed = true;
      }
    }
    if (changed) _changed([courses]);
    return added;
  }

  /// Reorders one optional course, expressed in whole-list indices. Priority
  /// within a clash cluster is just its order in this list.
  void moveOptionalCourse(String courseCode, {required String beforeCode}) {
    final from = _optionalCourses.indexOf(courseCode);
    final to = _optionalCourses.indexOf(beforeCode);
    if (from < 0 || to < 0 || from == to) return;
    _optionalCourses.insert(to, _optionalCourses.removeAt(from));
    _changed([courses]);
  }

  // ── Avoidance lists ────────────────────────────────────────────────────────

  /// Merges into the existing entry for that day so there is one chip per day.
  Future<void> loadWeekPreferences(bool Function() mounted) async {
    final values = await StudentStore.current().list('avoid');
    if (!mounted()) return;
    for(final d in DayOfWeek.values) {
      final hours=[for(int h=1;h<=12;h++) if(values.contains('${d.name} $h'))h];
      if(hours.isNotEmpty) addTimeAvoidance(TimeAvoidance(day:d,hours:hours));
    }
  }

  void addTimeAvoidance(TimeAvoidance avoidance) {
    final idx = _avoidTimes.indexWhere((a) => a.day == avoidance.day);
    if (idx >= 0) {
      final merged = {..._avoidTimes[idx].hours, ...avoidance.hours}.toList()..sort();
      _avoidTimes[idx] = TimeAvoidance(day: avoidance.day, hours: merged);
    } else {
      _avoidTimes.add(avoidance);
    }
    _changed([constraints]);
  }

  void removeTimeAvoidance(int index) {
    if (index < 0 || index >= _avoidTimes.length) return;
    _avoidTimes.removeAt(index);
    _changed([constraints]);
  }

  static List<(DayOfWeek, List<int>)> _byDay(Set<WeekHour> hours) => [
    for (final d in DayOfWeek.values)
      if ([for (var h = 1; h <= 12; h++) if (hours.contains((d, h))) h] case final list when list.isNotEmpty)
        (d, list),
  ];

  void setAvoidTimes(Set<WeekHour> hours) {
    _avoidTimes
      ..clear()
      ..addAll([for (final (day, list) in _byDay(hours)) TimeAvoidance(day: day, hours: list)]);
    _changed([constraints]);
  }

  void setAvoidLabs(Set<WeekHour> hours) {
    _avoidLabs
      ..clear()
      ..addAll([for (final (day, list) in _byDay(hours)) LabAvoidance(day: day, hours: list)]);
    _changed([constraints]);
  }

  void removeLabAvoidance(int index) {
    if (index < 0 || index >= _avoidLabs.length) return;
    _avoidLabs.removeAt(index);
    _changed([constraints]);
  }

  void setAvoidedInstructors(Iterable<String> instructors) {
    _avoidedInstructors
      ..clear()
      ..addAll(instructors.toSet());
    _changed([constraints]);
  }

  void removeAvoidedInstructor(int index) {
    if (index < 0 || index >= _avoidedInstructors.length) return;
    _avoidedInstructors.removeAt(index);
    _changed([constraints]);
  }

  void setInstructorRankings(Map<String, InstructorRankings> rankings) {
    _instructorRankings
      ..clear()
      ..addAll({
        for (final MapEntry(key: code, value: r) in rankings.entries)
          if (r.lectureInstructors.isNotEmpty ||
              r.practicalInstructors.isNotEmpty ||
              r.tutorialInstructors.isNotEmpty)
            code: r,
      });
    _changed([constraints]);
  }

  // ── Free days ──────────────────────────────────────────────────────────────

  void toggleFreeDayPreference(DayOfWeek day) {
    if (!_freeDayPreference.remove(day)) _freeDayPreference.add(day);
    if (_freeDayPreference.isEmpty) _requireFreeDays = false;
    _changed([constraints]);
  }

  void removeFreeDayPreference(DayOfWeek day) {
    if (!_freeDayPreference.remove(day)) return;
    if (_freeDayPreference.isEmpty) _requireFreeDays = false;
    _changed([constraints]);
  }

  void reorderFreeDayPreference(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= _freeDayPreference.length) return;
    _freeDayPreference.insert(newIndex, _freeDayPreference.removeAt(oldIndex));
    _changed([constraints]);
  }

  void clearFreeDayPreference() {
    if (_freeDayPreference.isEmpty) return;
    _freeDayPreference.clear();
    _requireFreeDays = false;
    _changed([constraints]);
  }

  // ── Ranking importance ─────────────────────────────────────────────────────

  /// A null [value] removes the override, putting the axis back to its implicit
  /// Normal. The refine chips need that to undo themselves.
  void setAxisImportance(RankAxis axis, AxisImportance? value) {
    if (value == null) {
      if (_axisImportance.remove(axis) != null) _changed([importance]);
      return;
    }
    if (_axisImportance[axis] == value) return;
    _axisImportance[axis] = value;
    _changed([importance]);
  }

  void clearAxisImportance() {
    if (_axisImportance.isEmpty) return;
    _axisImportance.clear();
    _changed([importance]);
  }

  List<ConstraintRelaxation> get hardConstraintRelaxations => [
    if (_requireHoursWindow) ConstraintRelaxation.hoursWindow,
    if (_requireFreeDays) ConstraintRelaxation.freeDays,
    if (_requireLunchFree) ConstraintRelaxation.lunchBreak,
  ];

  void applyRelaxation(ConstraintRelaxation relaxation) {
    final changed = switch (relaxation) {
      ConstraintRelaxation.hoursWindow => _requireHoursWindow,
      ConstraintRelaxation.freeDays => _requireFreeDays,
      ConstraintRelaxation.lunchBreak => _requireLunchFree,
    };
    if (!changed) return;
    switch (relaxation) {
      case ConstraintRelaxation.hoursWindow:
        _requireHoursWindow = false;
      case ConstraintRelaxation.freeDays:
        _requireFreeDays = false;
      case ConstraintRelaxation.lunchBreak:
        _requireLunchFree = false;
    }
    _changed([constraints]);
  }

  /// Turns a strength of [timetable] into a hard constraint for the next run.
  /// False for instructors and exams, which only rank.
  bool protectStrength(RankAxis axis, GeneratedTimetable timetable) {
    switch (axis) {
      case RankAxis.freeDays:
        final free =
            DayOfWeek.values
                .where((day) => (timetable.hoursPerDay[day] ?? 0) == 0)
                .toList();
        if (free.isEmpty) return false;
        final day = free.contains(DayOfWeek.F) ? DayOfWeek.F : free.first;
        if (!_freeDayPreference.contains(day)) _freeDayPreference.add(day);
        _requireFreeDays = true;
      case RankAxis.lightLoad:
        final busiest = timetable.hoursPerDay.values.fold<int>(
          0,
          (a, b) => a > b ? a : b,
        );
        if (busiest <= 0) return false;
        _maxHoursPerDay = busiest;
      case RankAxis.timeFit:
        final hours =
            timetable.sections
                .expand((selection) => selection.section.schedule)
                .expand((entry) => entry.hours)
                .toList();
        if (hours.isEmpty) return false;
        final earliest = hours.reduce((a, b) => a < b ? a : b);
        final latest = hours.reduce((a, b) => a > b ? a : b);
        _earliestStartSlot = earliest <= 1 ? null : earliest;
        _latestEndSlot = latest >= 12 ? null : latest;
        if (!hasHoursWindow) return false;
        _requireHoursWindow = true;
      case RankAxis.coursesFitted:
        final fitted = timetable.optionalCourseCodes.length;
        if (fitted == 0) return false;
        if (_optionalCourses.isEmpty) return false; // removed since
        _optionalTarget = fitted.clamp(1, _optionalCourses.length);
      case RankAxis.instructors:
      case RankAxis.examComfort:
        return false;
    }
    _axisImportance[axis] = AxisImportance.high;
    _changed([constraints, courses, importance]);
    return true;
  }

  List<RankAxis> protectableStrengths(RankedTimetable ranked) => [
    for (final entry in ranked.axisSatisfaction.entries)
      if (entry.value >= 0.75 &&
          switch (entry.key) {
            RankAxis.freeDays ||
            RankAxis.lightLoad ||
            RankAxis.timeFit ||
            RankAxis.coursesFitted => true,
            RankAxis.instructors || RankAxis.examComfort => false,
          })
        entry.key,
  ];

  void applyPreset(GeneratorPreset preset) {
    if (isGenerating) return;
    _applyPreferences(preset.settings, preset.weights);
    rankingResult = null;
    _changed([constraints, importance, results]);
  }

  void _applyPreferences(TimetableConstraints s, Map<RankAxis, AxisImportance> weights) {
    _avoidTimes..clear()..addAll(s.avoidTimes);
    _avoidLabs..clear()..addAll(s.avoidLabs);
    _maxHoursPerDay = s.maxHoursPerDay;
    _preferredInstructors..clear()..addAll(s.preferredInstructors);
    _avoidedInstructors..clear()..addAll(s.avoidedInstructors);
    _avoidBackToBack = s.avoidBackToBackClasses;
    _minimizeGaps = s.minimizeGaps;
    _protectLunchBreak = s.protectLunchBreak;
    _earliestStartSlot = s.earliestStartSlot;
    _latestEndSlot = s.latestEndSlot;
    _requireHoursWindow = s.requireHoursWindow;
    _requireFreeDays = s.requireFreeDays;
    _requireLunchFree = s.requireLunchFree;
    _timeOfDayPreference = s.timeOfDayPreference;
    _freeDayPreference..clear()..addAll(s.freeDayPreference);
    _preferredMidsemSlot = s.preferredMidsemSlot;
    _preferredCompreSlot = s.preferredCompreSlot;
    _instructorRankings..clear()..addAll(s.instructorRankings);
    _axisImportance..clear()..addAll(weights);
  }

  void reset() {
    _mandatoryCourses.clear();
    _optionalCourses.clear();
    _optionalTarget = null;
    _applyPreferences(TimetableConstraints(), const {});
    rankingResult = null;
    isGenerating = false;
    _changed([courses, constraints, importance, results]);
  }
}

/// A [ChangeNotifier] only its owner can fire.
class _Slice extends ChangeNotifier {
  void fire() => notifyListeners();
}

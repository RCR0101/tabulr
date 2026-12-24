import 'course.dart';

/// A selected section that no longer matches the live catalogue. A null
/// [newSection] means it is no longer offered: with [courseDropped] the whole
/// course is, and it has been taken off the timetable; otherwise only this
/// section is, and the selection is kept and flagged.
class SectionChange {
  SectionChange({
    required this.courseCode,
    required this.courseTitle,
    required this.sectionId,
    required this.changedFields,
    required this.oldSection,
    required this.newSection,
    this.courseDropped = false,
  });

  final String courseCode;
  final String courseTitle;
  final String sectionId;

  /// Human-readable labels for what moved, e.g. `['Room', 'Timing']`. Empty
  /// when the section was removed rather than edited.
  final List<String> changedFields;

  /// As the student had it saved.
  final Section oldSection;

  /// From the fresh catalogue, or null when it is no longer offered.
  final Section? newSection;

  final bool courseDropped;

  bool get isRemoved => newSection == null;
}

/// The set of differences between a timetable's saved selections and the
/// catalogue just loaded. Attached transiently to the timetable during load;
/// never serialized.
class TimetableReconciliation {
  const TimetableReconciliation(this.changes);

  final List<SectionChange> changes;

  bool get hasChanges => changes.isNotEmpty;

  int get updatedCount => changes.where((c) => !c.isRemoved).length;
  int get removedCount => changes.where((c) => c.isRemoved).length;

  /// Codes of the courses taken off the timetable.
  Set<String> get droppedCourses => {
    for (final c in changes)
      if (c.courseDropped) c.courseCode,
  };
}

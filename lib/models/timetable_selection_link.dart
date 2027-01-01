import 'package:flutter/foundation.dart';
import 'course.dart';
import 'timetable.dart';

/// Lets a screen pushed over the editor add sections to its timetable.
/// [selectedSections] is the editor's live list and [revision] fires when it
/// changes. A null link leaves those screens read-only.
class TimetableSelectionLink {
  final List<SelectedSection> selectedSections;

  /// The timetable's own catalogue, which may be from a past term.
  final List<Course> availableCourses;

  /// Called with the section's current state; the editor decides whether that
  /// means add or remove, and may refuse (clashes, credit cap).
  final void Function(String courseCode, String sectionId, bool isSelected)
      onSectionToggle;

  /// Puts a whole new week on the timetable, as one step to undo. [done] says
  /// what it did. False when the editor refused it.
  final bool Function(List<SelectedSection> sections, {String? done})? onReplace;

  final Listenable revision;

  /// Shown in the browser so it's clear which timetable is being edited.
  final String timetableName;

  /// What the timetable counts in, for screens that re-run the generator over
  /// it.
  final CreditBasis creditBasis;

  /// Hours the student wants free, as 'M 3'.
  final Set<String> avoid;

  const TimetableSelectionLink({
    required this.selectedSections,
    required this.availableCourses,
    required this.onSectionToggle,
    this.onReplace,
    required this.revision,
    required this.timetableName,
    this.creditBasis = CreditBasis.units,
    this.avoid = const {},
  });
}

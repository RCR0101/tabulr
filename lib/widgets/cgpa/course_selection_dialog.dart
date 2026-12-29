import 'package:flutter/material.dart';
import '../../models/all_course.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';

import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/app_dropdown.dart';

class CourseSelectionDialog extends StatefulWidget {
  final List<Timetable> timetables;
  final List<String> semesters;

  /// The semester the student was looking at.
  final String? initialSemester;

  const CourseSelectionDialog({
    super.key,
    required this.timetables,
    required this.semesters,
    this.initialSemester,
  });

  @override
  State<CourseSelectionDialog> createState() => _CourseSelectionDialogState();
}

class _CourseSelectionDialogState extends State<CourseSelectionDialog> {
  Timetable? _selectedTimetable;
  late String? _selectedSemester = widget.initialSemester;
  final Set<String> _selectedCourses = {};

  static String _nameOf(Timetable t, int index) =>
      t.name.isNotEmpty && t.name != 'Untitled Timetable'
          ? t.name
          : 'Timetable ${index + 1}';

  /// Courses, not sections: a course can hold a lecture, a tutorial and a lab.
  static String _courseCount(Timetable t) {
    final n = {for (final s in t.selectedSections) s.courseCode}.length;
    return '$n ${n == 1 ? 'course' : 'courses'}';
  }

  @override
  Widget build(BuildContext context) {
    final n = _selectedCourses.length;
    return AppDialogFrame(
      title: 'Import from a timetable',
      subtitle: 'Pick which courses to add to a semester',
      icon: Icons.playlist_add_rounded,
      content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppDropdown<Timetable>(
                  value: _selectedTimetable,
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Timetable',
                    hint: 'Pick a timetable',
                  ),
                  onChanged: (timetable) {
                    setState(() {
                      _selectedTimetable = timetable;
                      // All of them, as most people want: tap to leave one out.
                      _selectedCourses
                        ..clear()
                        ..addAll({
                          for (final s in timetable?.selectedSections ?? const [])
                            s.courseCode,
                        });
                    });
                  },
                  items: [
                    for (final (i, t) in widget.timetables.indexed)
                      DropdownMenuItem(
                        value: t,
                        child: Text(
                          '${_nameOf(t, i)}  ·  ${_courseCount(t)}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
                if (_selectedTimetable != null) ...[
                  const SizedBox(height: 16),
                  AppDropdown<String>(
                    value: _selectedSemester,
                    decoration: AppDesign.inputDecoration(
                      context,
                      label: 'Add to semester',
                      hint: 'Pick a semester',
                    ),
                    onChanged:
                        (semester) =>
                            setState(() => _selectedSemester = semester),
                    items: [
                      for (final semester in widget.semesters)
                        DropdownMenuItem(value: semester, child: Text(semester)),
                    ],
                  ),
                  if (_selectedSemester != null) ...[
                    const SizedBox(height: 20),
                    ..._buildCourseList(),
                  ],
                ],
              ],
            ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: n == 0 ? 'Import' : 'Import $n',
          onTap: n == 0 ? null : _importCourses,
        ),
      ],
    );
  }

  List<Widget> _buildCourseList() {
    if (_selectedTimetable == null) return [];

    final uniqueCourses = <String, Course>{};
    for (final selectedSection in _selectedTimetable!.selectedSections) {
      if (!uniqueCourses.containsKey(selectedSection.courseCode)) {
        final course = _selectedTimetable!.availableCourses.firstWhere(
          (c) => c.courseCode == selectedSection.courseCode,
          orElse: () => Course(
            courseCode: selectedSection.courseCode,
            courseTitle: 'Unknown Course',
            lectureCredits: 0,
            practicalCredits: 0,
            totalCredits: 3,
            sections: [],
          ),
        );
        uniqueCourses[selectedSection.courseCode] = course;
      }
    }

    if (uniqueCourses.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No courses found in this timetable',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ];
    }

    return [
      for (final MapEntry(key: code, value: course) in uniqueCourses.entries)
        AppDialogOption(
          title: code,
          subtitle: course.courseTitle,
          selected: _selectedCourses.contains(code),
          onTap:
              () => setState(
                () =>
                    _selectedCourses.contains(code)
                        ? _selectedCourses.remove(code)
                        : _selectedCourses.add(code),
              ),
        ),
    ];
  }

  void _importCourses() {
    if (_selectedTimetable == null || _selectedCourses.isEmpty || _selectedSemester == null) return;

    final coursesToImport = <String, List<AllCourse>>{};
    coursesToImport[_selectedSemester!] = [];

    for (final courseCode in _selectedCourses) {
      final course = _selectedTimetable!.availableCourses.firstWhere(
        (c) => c.courseCode == courseCode,
        orElse: () => Course(
          courseCode: courseCode,
          courseTitle: 'Unknown Course',
          lectureCredits: 0,
          practicalCredits: 0,
          totalCredits: 3,
          sections: [],
        ),
      );

      coursesToImport[_selectedSemester!]!.add(
        AllCourse(
          courseCode: course.courseCode,
          courseTitle: course.courseTitle,
          creditValue: course.totalCredits,
          creditHours: course.totalCreditHours,
          type: 'Normal',
        ),
      );
    }

    Navigator.pop(context, coursesToImport);
  }
}

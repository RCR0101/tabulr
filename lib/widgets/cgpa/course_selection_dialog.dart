import 'package:flutter/material.dart';
import '../../models/all_course.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';

import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/app_dropdown.dart';

class CourseSelectionDialog extends StatefulWidget {
  static Future<Map<String, List<AllCourse>>?> open(
    BuildContext context, {
    required List<Timetable> timetables,
    required List<String> semesters,
    String? initialSemester,
  }) => AppDialog.open<Map<String, List<AllCourse>>>(
    context: context,
    builder:
        (_) => CourseSelectionDialog(
          timetables: timetables,
          semesters: semesters,
          initialSemester: initialSemester,
        ),
  );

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
  final _courses = <String, Course?>{};

  void _choose(Timetable? timetable) => setState(() {
    _selectedTimetable = timetable;
    _selectedCourses.clear();
    _courses.clear();
    if (timetable == null) return;
    final catalog = {
      for (final course in timetable.availableCourses)
        course.courseCode: course,
    };
    for (final s in timetable.selectedSections) {
      final code = s.courseCode;
      _courses[code] = catalog[code];
      if (catalog.containsKey(code)) _selectedCourses.add(code);
    }
  });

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
    final compact = MediaQuery.sizeOf(context).width < 400;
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
            onChanged: _choose,
            items: [
              for (final (i, t) in widget.timetables.indexed)
                DropdownMenuItem(
                  value: t,
                  child: Text(
                    compact
                        ? _nameOf(t, i)
                        : '${_nameOf(t, i)}  ·  ${_courseCount(t)}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          if (_selectedTimetable != null) ...[
            if (compact)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  _courseCount(_selectedTimetable!),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 16),
            AppDropdown<String>(
              value: _selectedSemester,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Add to semester',
                hint: 'Pick a semester',
              ),
              onChanged:
                  (semester) => setState(() => _selectedSemester = semester),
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
          onTap: n == 0 || _selectedSemester == null ? null : _importCourses,
        ),
      ],
    );
  }

  List<Widget> _buildCourseList() {
    if (_selectedTimetable == null) return [];

    if (_courses.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Text(
            'No courses found in this timetable',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.6),
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
      ];
    }

    return [
      for (final MapEntry(key: code, value: course) in _courses.entries)
        if (course == null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(code),
            subtitle: const Text(
              'Skipped. This timetable has no course details to verify credits.',
            ),
          )
        else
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
    if (_selectedTimetable == null ||
        _selectedCourses.isEmpty ||
        _selectedSemester == null) {
      return;
    }

    final coursesToImport = <String, List<AllCourse>>{};
    coursesToImport[_selectedSemester!] = [];

    for (final courseCode in _selectedCourses) {
      final course = _courses[courseCode]!;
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

import 'package:flutter/material.dart';
import '../../constants/app_constants.dart';
import '../../models/all_course.dart';
import '../../services/parsers/performance_sheet_parser.dart';
import '../../utils/grade_utils.dart' as grade_utils;

import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

class PerformanceSheetPreviewDialog extends StatelessWidget {
  final ParsedPerformanceSheet parsed;
  final List<AllCourse> allCourses;

  const PerformanceSheetPreviewDialog({
    super.key,
    required this.parsed,
    required this.allCourses,
  });

  @override
  Widget build(BuildContext context) {
    final courseMap = <String, AllCourse>{};
    for (final course in allCourses) {
      courseMap[course.courseCode.toUpperCase()] = course;
    }

    final scheme = Theme.of(context).colorScheme;
    return AppDialogFrame(
      title: 'Import your performance sheet',
      subtitle: [
        if (parsed.studentName != null) parsed.studentName!,
        '${parsed.totalCourses} course${parsed.totalCourses == 1 ? '' : 's'}',
        if (parsed.cgpa != null) 'CGPA ${parsed.cgpa!.toStringAsFixed(2)}',
      ].join('  ·  '),
      icon: Icons.description_outlined,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final warning in [
            'What you have saved for these semesters will be replaced.',
            ...parsed.warnings,
          ]) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: AppDesign.warning(context),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    warning,
                    style: TextStyle(color: scheme.onSurface),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          for (final semester in [...parsed.semesters]
            ..sort((a, b) => SemesterConstants.compare(a.normalizedName, b.normalizedName)))
            ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                title: Text(semester.normalizedName),
                subtitle: Text('${semester.courses.length} course${semester.courses.length == 1 ? '' : 's'}', style: Theme.of(context).textTheme.bodySmall),
                children: semester.courses.map((course) {
                  final lookup = courseMap[course.courseCode.toUpperCase()];
                  final notFound = lookup == null;
                  final gradeLabel = course.grade ?? 'Pending';
                  final gradeTextColor = course.grade == null
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : Theme.of(context).colorScheme.onPrimary;

                  return ListTile(
                    dense: true,
                    leading: notFound
                        ? Icon(Icons.warning_amber, color: Theme.of(context).colorScheme.error, size: 18)
                        : null,
                    title: Text(
                      course.courseCode,
                      style: TextStyle(color: notFound ? Theme.of(context).colorScheme.error : null),
                    ),
                    subtitle: Text(
                      lookup?.courseTitle ?? 'Course not found in database',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: _getGradeColor(course.grade, context),
                        borderRadius: AppDesign.innerBorderRadius(context),
                      ),
                      child: Text(
                        gradeLabel,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: gradeTextColor,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context, false),
        ),
        AppButton(label: 'Import', onTap: () => Navigator.pop(context, true)),
      ],
    );
  }

  Color _getGradeColor(String? grade, BuildContext context) => grade == null
      ? Theme.of(context).colorScheme.surfaceContainerHighest
      : grade_utils.getGradeColor(grade, scheme: Theme.of(context).colorScheme);
}

import 'package:flutter/material.dart';

import '../../models/acad_file.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';

/// The Bulletin's names for its course prefixes. One not listed shows as is.
const _departments = {
  'AN': 'Aeronautics',
  'AUE': 'Architecture and Urban Engineering',
  'BBA': 'Business Administration',
  'BIO': 'Biological Sciences',
  'BIOT': 'Biotechnology',
  'BITS': 'Open to every branch',
  'CE': 'Civil Engineering',
  'CHE': 'Chemical Engineering',
  'CHEM': 'Chemistry',
  'CS': 'Computer Science',
  'ECE': 'Electronics and Communication',
  'ECOM': 'Electronics and Computer',
  'ECON': 'Economics',
  'EEE': 'Electrical and Electronics',
  'ENGL': 'English',
  'ENVS': 'Environment and Sustainability',
  'ES': 'Engineering Science',
  'FIN': 'Finance',
  'GS': 'General Studies',
  'HSS': 'Humanities and Social Sciences',
  'INSTR': 'Electronics and Instrumentation',
  'IS': 'Information Systems',
  'MAC': 'Mathematics and Computing',
  'MATH': 'Mathematics',
  'MBA': 'Business Administration (MBA)',
  'ME': 'Mechanical Engineering',
  'MF': 'Manufacturing Engineering',
  'MGTS': 'Management',
  'MPH': 'Public Health',
  'MST': 'Material Science and Technology',
  'PHA': 'Pharmacy',
  'PHY': 'Physics',
  'QT': 'Quantum Technology',
  'SAN': 'Sanitation Science',
  'SNS': 'Semiconductor and Nano Science',
  'SS': 'Software Systems',
  'TA': 'Technical Arts',
};

String departmentName(String prefix) => _departments[prefix] ?? prefix;

/// A course with several codes is in each of their departments.
Set<String> departmentsOf(AcadCourse course) => {
  for (final code in course.codes) code.split(' ').first,
};

/// Each department among [courses] and how many it has, the largest first.
List<(String, int)> departmentCounts(Iterable<AcadCourse> courses) {
  final counts = <String, int>{};
  for (final c in courses) {
    for (final d in departmentsOf(c)) {
      counts[d] = (counts[d] ?? 0) + 1;
    }
  }
  return [for (final e in counts.entries) (e.key, e.value)]..sort((a, b) {
    final by = b.$2.compareTo(a.$2);
    return by != 0 ? by : a.$1.compareTo(b.$1);
  });
}

class DepartmentGrid extends StatelessWidget {
  const DepartmentGrid({
    super.key,
    required this.departments,
    required this.onOpen,
  });

  final List<(String, int)> departments;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final radius = AppDesign.cardBorderRadius(context);
    Widget tile((String, int) d) => AppTappable(
      onTap: () => onOpen(d.$1),
      borderRadius: radius,
      child: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: AppDesign.cardColor(context),
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    d.$1,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text('${d.$2}', style: quiet),
              ],
            ),
            if (_departments[d.$1] case final name?) Text(name, style: quiet),
          ],
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final text = MediaQuery.textScalerOf(context).scale(1);
        final columns = (box.maxWidth / (165 * text)).floor().clamp(1, 5);
        return Column(
          spacing: 8,
          children: [
            for (var i = 0; i < departments.length; i += columns)
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    for (var j = i; j < i + columns; j++)
                      Expanded(
                        child:
                            j < departments.length
                                ? tile(departments[j])
                                : const SizedBox(),
                      ),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

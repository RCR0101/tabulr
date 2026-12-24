import 'package:flutter/material.dart';

import '../models/academic_record.dart';
import '../models/prerequisite.dart';
import '../models/prerequisite_status.dart';
import '../services/data/courses_master_service.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import 'prerequisite_chain.dart';

/// What a course needs first and what it opens up, checked against the
/// student's record.
class CourseRequirements extends StatelessWidget {
  const CourseRequirements({
    super.key,
    required this.course,
    required this.byCode,
    required this.record,
    required this.onOpen,
  });

  final CoursePrerequisites course;

  /// The whole catalogue by normalised code, to follow a chain further.
  final Map<String, CoursePrerequisites> byCode;
  final AcademicRecord record;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('What it needs', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      ..._buildSources(context),
      ..._buildUnlocks(context),
    ],
  );

  /// Courses that name this one among their requirements.
  List<Widget> _buildUnlocks(BuildContext context) {
    final code = normalizeCourseCode(course.courseCode);
    final unlocks = [
      for (final c in byCode.values)
        if (c.groups.any(
          (g) =>
              g.options.any((o) => normalizeCourseCode(o.courseCode) == code),
        ))
          c,
    ]..sort((a, b) => a.courseCode.compareTo(b.courseCode));
    if (unlocks.isEmpty) return const [];
    return [
      const SizedBox(height: 28),
      Text('What it opens up', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in unlocks)
            ActionChip(
              label: Text(
                '${c.courseCode} · ${CoursesMasterService().getTitle(c.courseCode)}',
              ),
              onPressed: () => onOpen(c.courseCode),
            ),
        ],
      ),
    ];
  }

  /// The requirements, or both versions of them when the published list and the
  /// ERP disagree: side by side where there is room, stacked on a phone.
  List<Widget> _buildSources(
    BuildContext context,
  ) {
    final erp = course.erpVariant;
    if (erp == null) return _buildRequirements(context, course);

    final published = _buildSource(
      context,
      Icons.description_outlined,
      'Published list',
      'The prerequisite list BITS puts out',
      course,
    );
    final inErp = _buildSource(
      context,
      Icons.dns_outlined,
      'ERP',
      'What the registration system has',
      erp,
    );

    return [
      _buildSourcesDifferNotice(context),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 720) {
            return Column(
              children: [published, const SizedBox(height: 16), inErp],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: published),
              const SizedBox(width: 24),
              Expanded(child: inErp),
            ],
          );
        },
      ),
    ];
  }

  Widget _buildSourcesDifferNotice(BuildContext context) {
    final color = AppDesign.warning(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.compare_arrows, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BITS lists two different sets of prerequisites',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "The published list and the ERP don't match for this course. "
                  'Check with the academic office (AUGSD) before you register.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSource(
    BuildContext context,
    IconData icon,
    String name,
    String explanation,
    CoursePrerequisites course,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              name,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          explanation,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        ..._buildRequirements(context, course),
      ],
    );
  }

  List<Widget> _buildRequirements(
    BuildContext context,
    CoursePrerequisites course,
  ) {
    return [
      _buildEligibilityBanner(context, course),
      if (course.hasPrerequisites) ...[
        Text(
          course.courseCode,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        PrerequisiteChain(
          // A new course starts with its branches closed.
          key: ValueKey(course.courseCode),
          course: course,
          lookup: (code) => byCode[normalizeCourseCode(code)],
          record: record,
          onOpen: onOpen,
        ),
      ] else
        Text(
          'No prerequisites listed.',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
    ];
  }

  /// One-line verdict against the student's record. Hidden when there is
  /// nothing to say.
  Widget _buildEligibilityBanner(
    BuildContext context,
    CoursePrerequisites course,
  ) {
    final status = PrerequisiteStatus.of(course, record);
    final met = status.isMet;
    if (met == null) return const SizedBox.shrink();

    final missing = status.outstanding.map((g) => g.label).join(', ');
    final color = met ? AppDesign.success(context) : Theme.of(context).colorScheme.error;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                met ? Icons.task_alt : Icons.pending_outlined,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  met
                      ? "You've met the prerequisites for this course."
                      : 'You still need $missing.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (status.concurrent.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Can be taken alongside: '
              '${status.concurrent.map((g) => g.label).join(', ')}.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (status.unclear.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Check for yourself: the requirement type is unrecorded for '
              '${status.unclear.map((g) => g.label).join(', ')}.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Based on the grades in your CGPA calculator.',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

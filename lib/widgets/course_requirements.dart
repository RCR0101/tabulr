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
      Text('Prerequisites', style: Theme.of(context).textTheme.titleMedium),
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

  /// AUGSD's list, which is the one to go by, then what the ERP has instead
  /// where the two disagree.
  List<Widget> _buildSources(BuildContext context) {
    final erp = course.erpVariant;
    return [
      ..._buildRequirements(context, course),
      if (erp != null) _buildErpNote(context, erp),
    ];
  }

  Widget _buildErpNote(BuildContext context, CoursePrerequisites erp) {
    final theme = Theme.of(context);
    final color = AppDesign.warning(context);
    final here = PrerequisiteStatus.of(course, record).isMet;
    final there = PrerequisiteStatus.of(erp, record);
    // Only when going by the ERP would change the answer above.
    final verdict = switch (there.isMet) {
      false when here != false =>
        "By the ERP you still need "
            "${there.outstanding.map((g) => g.label).join(', ')}, so it may "
            'stop you at registration.',
      true when here == false => "By the ERP you've met them.",
      _ => null,
    };
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          Icon(Icons.compare_arrows, size: 20, color: color),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 4,
              children: [
                Text(
                  'The ERP asks for something else',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'ERP: ${erp.inWords}',
                  style: theme.textTheme.bodyMedium,
                ),
                if (verdict != null)
                  Text(
                    verdict,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                Text(
                  "The list above is AUGSD's, from January 2026. Ask AUGSD if "
                  'the ERP stops you.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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

import 'package:flutter/material.dart';
import 'common/app_notice.dart';
import 'elective_progress_summary.dart';
import 'requirement_status.dart';
import '../services/core/degree_audit_loader.dart';
import '../services/core/degree_auditor.dart';
import '../utils/area_accent.dart';

class SemesterOutlook extends StatelessWidget {
  const SemesterOutlook({
    super.key,
    required this.data,
    required this.projected,
    required this.checks,
    required this.unknown,
  });
  final LoadedDegreeAudit data;
  final DegreeAudit projected;
  final int checks;
  final bool unknown;
  @override
  Widget build(BuildContext context) {
    final req = data.electiveReq;
    final completed =
        projected.total > 0 && data.audit.cleared == projected.total;
    final accent = AreaAccent.of(context);
    final planned = projected.cleared - data.audit.cleared;
    final remaining = projected.total - projected.cleared;
    final scheme = Theme.of(context).colorScheme;
    final count = '${projected.cleared}/${projected.total}';
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: SizedBox.square(
        dimension: 28,
        child:
            completed
                ? Icon(
                  Icons.check_circle_outline_rounded,
                  color: accent,
                  size: 28,
                )
                : CircularProgressIndicator(
                  value:
                      projected.total == 0
                          ? 0
                          : projected.cleared / projected.total,
                  color: accent,
                  backgroundColor: accent.withValues(alpha: .15),
                  strokeCap: StrokeCap.round,
                ),
      ),
      title: Text(
        'Graduation outlook',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      subtitle: Text(
        [
          if (projected.total > 0)
            planned == 0 ? '$count cores passed' : '$count cores projected'
          else
            'Core targets unavailable',
          if (checks > 0) '$checks to check',
        ].join(' · '),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 1),
        const SizedBox(height: 14),
        if (!completed && projected.total > 0) ...[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (data.audit.cleared > 0)
                RequirementBadge(
                  '${data.audit.cleared} passed',
                  state: RequirementState.met,
                ),
              if (planned > 0)
                RequirementBadge(
                  '$planned planned',
                  state: RequirementState.planned,
                ),
              if (remaining > 0)
                RequirementBadge(
                  '$remaining unplanned',
                  state: RequirementState.remaining,
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        if (req != null)
          ElectiveProgressGroup(
            audit: projected,
            actual: data.audit,
            compare: data.audit,
            requirements: req,
          )
        else
          const AppNotice.inline('Elective targets unavailable'),
        if (unknown) ...[
          const SizedBox(height: 12),
          const AppNotice(
            'Some credits cannot be projected. Check your degree audit.',
            tone: NoticeTone.warning,
          ),
        ],
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.info_outline_rounded,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                'Projections assume you pass planned courses. Confirm prerequisites, CGPA, PS or thesis and graduation eligibility with your department.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

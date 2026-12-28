import 'package:flutter/material.dart';
import '../models/elective_pool.dart';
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
            completed ? '$count cores passed' : '$count cores projected'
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
        Text(
          '${data.audit.cleared} passed · ${projected.cleared - data.audit.cleared} planned',
        ),
        if (req != null)
          for (final pool in ElectivePool.values)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${pool.short} · ${electivesLeft(pool, projected, req)}',
              ),
            ),
        if (req == null) const Text('Elective targets unavailable'),
        if (projected.pending + projected.failed > 0)
          Text("${projected.pending + projected.failed} cores still unplanned"),
        if (unknown)
          const Text(
            'Some credits cannot be projected. Check your degree audit.',
          ),
        const SizedBox(height: 6),
        Text(
          'Assumes planned courses pass. Verify prerequisites, CGPA, PS or thesis and final eligibility with your department.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

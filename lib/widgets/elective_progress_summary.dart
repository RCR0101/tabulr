import 'package:flutter/material.dart';

import '../models/elective_pool.dart';
import '../models/elective_requirements.dart';
import '../services/core/degree_auditor.dart';
import '../services/core/elective_progress.dart';
import '../utils/area_accent.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import 'requirement_status.dart';

/// A plan and a What if comparison use the same targets as the saved audit.
/// [actual] distinguishes a projected pass from work already completed.
class ElectiveProgressSummary extends StatelessWidget {
  const ElectiveProgressSummary({
    super.key,
    required this.pool,
    required this.audit,
    required this.requirements,
    this.actual,
    this.compare,
    this.compact = false,
  });

  final ElectivePool pool;
  final DegreeAudit audit;
  final ElectiveRequirement? requirements;
  final DegreeAudit? actual, compare;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final req = requirements;
    final progress = ElectiveProgress(pool, audit, req);
    final previous =
        compare == null ? null : ElectiveProgress(pool, compare!, req);
    final planned =
        progress.met &&
        actual != null &&
        !ElectiveProgress(pool, actual!, req).met;
    final state =
        !progress.hasTarget || progress.optional
            ? RequirementState.neutral
            : !progress.met
            ? RequirementState.remaining
            : planned
            ? RequirementState.planned
            : RequirementState.met;
    final gap = [
      if (progress.coursesLeft > 0)
        '${progress.coursesLeft} course${progress.coursesLeft == 1 ? "" : "s"}',
      if (progress.unitsLeft > 0) '${wholeOrDecimal(progress.unitsLeft)} U',
    ];
    final status = switch (state) {
      RequirementState.neutral => 'No minimum',
      RequirementState.met => 'Met',
      RequirementState.planned => 'Planned',
      RequirementState.remaining => '${gap.join(" · ")} left',
    };
    String metric(num? old, num value, int? target, String label) {
      final change =
          old != null && old != value ? '${wholeOrDecimal(old)} → ' : '';
      final goal = target != null && target > 0 ? '/$target' : '';
      return '$change${wholeOrDecimal(value)}$goal $label';
    }

    final facts = [
      metric(
        previous?.courses,
        progress.courses,
        progress.courseTarget,
        (progress.courseTarget ?? progress.courses) == 1 ? 'course' : 'courses',
      ),
      metric(previous?.units, progress.units, progress.unitTarget, 'units'),
    ];
    final detail = switch (pool) {
      ElectivePool.discipline when req?.secondDelUnitsMin != null =>
        '${req!.delUnitsMin} + ${req.secondDelUnitsMin} units across both degrees',
      ElectivePool.open when req?.isDual == true && progress.optional =>
        'Covered by dual degree electives',
      _ => null,
    };
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final badge = RequirementBadge(status, state: state);
    final metrics = Wrap(
      spacing: 14,
      runSpacing: 4,
      children: [for (final fact in facts) Text(fact, style: muted)],
    );
    if (compact) {
      return Wrap(
        spacing: 12,
        runSpacing: 5,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (progress.hasTarget) badge,
          metrics,
          if (detail != null) Text(detail, style: muted),
        ],
      );
    }
    final accent = AreaAccent.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 7,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(pool.icon, size: 18, color: accent),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(pool.label, style: theme.textTheme.titleSmall),
                ),
              ],
            ),
            if (progress.hasTarget) badge,
          ],
        ),
        metrics,
        if (progress.fraction case final fraction?)
          LinearProgressIndicator(
            value: fraction,
            minHeight: 4,
            color:
                state == RequirementState.met
                    ? RequirementBadge.color(context, state)
                    : accent,
            backgroundColor: scheme.onSurface.withValues(alpha: .09),
            borderRadius: AppDesign.chipBorderRadius(context),
            semanticsLabel: '${pool.label} elective progress',
          ),
        if (detail != null) Text(detail, style: muted),
      ],
    );
  }
}

class ElectiveProgressGroup extends StatelessWidget {
  const ElectiveProgressGroup({
    super.key,
    required this.audit,
    required this.actual,
    required this.requirements,
    this.compare,
  });
  final DegreeAudit audit, actual;
  final DegreeAudit? compare;
  final ElectiveRequirement? requirements;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide =
          box.maxWidth >= 780 * MediaQuery.textScalerOf(context).scale(14) / 14;
      final summaries = [
        for (final pool in ElectivePool.values)
          ElectiveProgressSummary(
            pool: pool,
            audit: audit,
            requirements: requirements,
            actual: actual,
            compare: compare,
          ),
      ];
      if (wide) {
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 24,
          children: [for (final summary in summaries) Expanded(child: summary)],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, summary) in summaries.indexed) ...[
            if (i > 0) const Divider(height: 24),
            summary,
          ],
        ],
      );
    },
  );
}

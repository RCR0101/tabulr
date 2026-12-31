import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/cgpa_data.dart';
import '../utils/design_constants.dart';
import '../widgets/app_workspaces.dart';
import '../widgets/charts/cgpa_trajectory_chart.dart';
import '../widgets/common/tabulr_surface.dart';
import '../utils/page_info_helper.dart';
import 'cgpa_target_screen.dart';

/// SGPA per semester, the CGPA line and the spread of grades.
class CgpaTrajectoryScreen extends StatefulWidget {
  const CgpaTrajectoryScreen({
    super.key,
    required this.cgpaData,
    this.profileId,
  });

  final CGPAData cgpaData;
  final String? profileId;

  @override
  State<CgpaTrajectoryScreen> createState() => _CgpaTrajectoryScreenState();
}

class _CgpaTrajectoryScreenState extends State<CgpaTrajectoryScreen> {
  /// Set on "Reach a target"; only drawn here.
  double? _target;

  @override
  void initState() {
    super.initState();
    CgpaTargetScreen.savedTarget(widget.profileId).then((t) {
      if (mounted && t != null) setState(() => _target = t);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final points = widget.cgpaData.trajectory();
    final cgpa = widget.cgpaData.cgpa;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          area: AppWorkspace.degree,
          icon: Icons.show_chart_rounded,
          title: 'CGPA Trends',
          subtitle: 'Your SGPA and CGPA so far',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.cgpaTrajectory),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            children: [
              _headerCard(context, scheme, cgpa, points),
              const SizedBox(height: AppDesign.spacingMd),
              _card(
                context,
                title: 'SGPA per semester · cumulative CGPA',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CgpaTrajectoryChart(
                      points: points,
                      targetCgpa: _target,
                      unit:
                          widget.cgpaData.isInCreditHours == true
                              ? 'hours'
                              : 'units',
                    ),
                    const SizedBox(height: 8),
                    _legend(context, scheme),
                  ],
                ),
              ),
              const SizedBox(height: AppDesign.spacingMd),
              _card(
                context,
                title: 'Grades held',
                child: _distribution(context, scheme),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _headerCard(
    BuildContext context,
    ColorScheme scheme,
    double cgpa,
    List<CgpaTrajectoryPoint> points,
  ) {
    final trend =
        points.length >= 2
            ? points.last.cumulativeCgpa -
                points[points.length - 2].cumulativeCgpa
            : 0.0;
    final up = trend >= 0;
    return TabulrSurface(
      level: TabulrSurfaceLevel.raised,
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 4,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current CGPA',
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
              Text(
                cgpa.toStringAsFixed(2),
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          if (points.length >= 2)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  up ? Icons.trending_up : Icons.trending_down,
                  color: up ? scheme.primary : scheme.error,
                  size: 18,
                ),
                const SizedBox(width: 4),
                Text(
                  '${up ? '+' : ''}${trend.toStringAsFixed(2)} last sem',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: up ? scheme.primary : scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _distribution(BuildContext context, ColorScheme scheme) {
    final dist = widget.cgpaData.gradeDistribution();
    if (dist.isEmpty) {
      return Text(
        'No letter grades entered yet.',
        style: TextStyle(color: scheme.onSurfaceVariant),
      );
    }
    final grades =
        GradeConstants.gradePoints.keys
            .where((g) => (dist[g] ?? 0) > 0)
            .toList();
    final maxCount = dist.values.fold(0, (a, b) => a > b ? a : b);

    return Column(
      children: [
        for (final g in grades)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                SizedBox(
                  width: 26,
                  child: Text(
                    g,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, c) {
                      final w = (c.maxWidth * (dist[g]! / maxCount)).clamp(
                        6.0,
                        c.maxWidth,
                      );
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          height: 16,
                          width: w,
                          decoration: BoxDecoration(
                            color: _gradeColor(scheme, g),
                            borderRadius: AppDesign.innerBorderRadius(context),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${dist[g]}',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Color _gradeColor(ColorScheme scheme, String grade) {
    final pts = GradeConstants.pointsFor(grade);
    if (pts >= 9) return scheme.primary;
    if (pts >= 7) return scheme.secondary;
    if (pts >= 5) return Color.lerp(scheme.secondary, scheme.error, 0.5)!;
    return scheme.error;
  }

  Widget _legend(BuildContext context, ColorScheme scheme) {
    // Colours come from the chart itself so the key can't drift from it.
    Widget item(Color c, String label, {bool line = false}) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: line ? 3 : 10,
          decoration: BoxDecoration(
            color: c,
            borderRadius: AppDesign.borderRadiusXxs,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.6),
          ),
        ),
      ],
    );
    return Wrap(
      spacing: 16,
      runSpacing: 6,
      children: [
        item(CgpaTrajectoryChart.barColorOf(scheme), 'SGPA, that semester'),
        item(
          CgpaTrajectoryChart.lineColorOf(scheme),
          'CGPA, overall',
          line: true,
        ),
        if (_target case final t? when t > 0 && t <= 10)
          item(
            CgpaTrajectoryChart.targetColorOf(scheme),
            'Target ${t.toStringAsFixed(2)}',
            line: true,
          ),
      ],
    );
  }

  Widget _card(
    BuildContext context, {
    required String title,
    required Widget child,
  }) {
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

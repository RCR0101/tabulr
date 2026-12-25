import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../../services/core/timetable_ranker.dart';
import '../common/app_tappable.dart';

import '../../utils/design_constants.dart';
import 'constraint_controls.dart';

/// How much each intent axis counts when ordering results, feeding the ranker's
/// TOPSIS weights. One Low/Normal/High segmented control per [RankAxis].
class RankingImportancePanel extends StatelessWidget {
  const RankingImportancePanel({
    super.key,
    required this.importance,
    required this.onChanged,
    required this.onReset,
    this.folded = false,
  });

  final Map<RankAxis, AxisImportance> importance;
  final void Function(RankAxis axis, AxisImportance value) onChanged;
  final VoidCallback onReset;

  /// Starts as one line, for forms where most people leave this alone.
  final bool folded;

  @override
  Widget build(BuildContext context) {
    final anyChanged =
        importance.values.any((v) => v != AxisImportance.normal);

    return FoldGroup(
      icon: Icons.tune,
      title: 'What matters most',
      summary: anyChanged ? 'Changed by you' : 'Everything counts the same',
      isSet: anyChanged,
      initiallyOpen: !folded,
      children: [
        for (final axis in RankAxis.values)
          _ImportanceRow(
            axis: axis,
            value: importance[axis] ?? AxisImportance.normal,
            onChanged: (v) => onChanged(axis, v),
          ),
        if (anyChanged)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onReset, child: const Text('Reset')),
          ),
      ],
    );
  }
}

class _ImportanceRow extends StatelessWidget {
  const _ImportanceRow({
    required this.axis,
    required this.value,
    required this.onChanged,
  });

  final RankAxis axis;
  final AxisImportance value;
  final ValueChanged<AxisImportance> onChanged;

  @override
  Widget build(BuildContext context) {
    const values = AxisImportance.values;
    final scheme = Theme.of(context).colorScheme;
    final idx = values.indexOf(value);
    final scaler = MediaQuery.textScalerOf(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final pillHeight = math.max(30.0, scaler.scale(24) + 6);
    final pillWidth = math.max(156.0, scaler.scale(156));
    final animDuration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 220);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
              child: Text(axis.label, style: const TextStyle(fontSize: 13))),
          const SizedBox(width: 8),
          Container(
            width: pillWidth,
            height: pillHeight,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest.withValues(alpha: 0.6),
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final segWidth = c.maxWidth / values.length;
                return Stack(
                  children: [
                    // Sliding selection pill — animates between segments.
                    AnimatedAlign(
                      duration: animDuration,
                      curve: Curves.easeOutCubic,
                      alignment:
                          Alignment(-1 + 2 * (idx / (values.length - 1)), 0),
                      child: Container(
                        width: segWidth,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: AppDesign.innerBorderRadius(context),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < values.length; i++)
                          Expanded(
                            child: AppTappable(
                              behavior: HitTestBehavior.opaque,
                              borderRadius: AppDesign.innerBorderRadius(context),
                              onTap: () => onChanged(values[i]),
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: animDuration,
                                  curve: Curves.easeOutCubic,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: i == idx
                                        ? FontWeight.w700
                                        : FontWeight.w400,
                                    color: i == idx
                                        ? scheme.onPrimary
                                        : scheme.onSurface
                                            .withValues(alpha: 0.7),
                                  ),
                                  child: Text(
                                    values[i].label,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.fade,
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

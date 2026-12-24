import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../models/timetable_constraints.dart';
import '../utils/design_constants.dart';
import 'timetable_widget.dart';

/// One sample timetable: its week, and the button that takes it.
class SampleTimetableCard extends StatelessWidget {
  const SampleTimetableCard({
    super.key,
    required this.generated,
    required this.slots,
    required this.onUse,
    this.title,
    this.subtitle,
    this.chips,
    this.chipsAreLosses = false,
    this.useLabel = 'Use this',
  });

  final GeneratedTimetable generated;

  /// The week to draw, already resolved against a catalog by the caller.
  final List<TimetableSlot> slots;

  final VoidCallback onUse;

  /// Header overrides. Default to the generator's name and a section count.
  final String? title;
  final String? subtitle;

  /// The chip strip. Defaults to the generated timetable's pros.
  final List<String>? chips;

  /// Whether the chips are courses being dropped, which tints them with the
  /// error colour.
  final bool chipsAreLosses;

  final String useLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final strip = chips ?? generated.pros;
    final chipColor = chipsAreLosses ? scheme.error : scheme.primary;
    return Card(
      // Matches the page inset of the header above it — the two stacked on
      // different left edges, which read as a misalignment rather than depth.
      margin: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingXs,
        AppDesign.spacingMd,
        AppDesign.spacingSm,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title ?? generated.id,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        // No credit total: a sample is the published package.
                        subtitle ?? '${generated.sections.length} sections',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurface
                              .withValues(alpha: AppDesign.opacityMedium),
                        ),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: onUse,
                  icon: const Icon(Icons.check, size: 18),
                  label: Text(useLabel),
                ),
              ],
            ),
          ),
          if (strip.isNotEmpty)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    // Gains show three, losses four.
                    for (final chip in strip.take(chipsAreLosses ? 4 : 3))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: chipColor.withValues(alpha: 0.10),
                          borderRadius: AppDesign.chipBorderRadius(context),
                        ),
                        child: Text(
                          chip,
                          style: TextStyle(fontSize: 11, color: chipColor),
                        ),
                      ),
                    if (strip.length > (chipsAreLosses ? 4 : 3))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        child: Text(
                          '+${strip.length - (chipsAreLosses ? 4 : 3)} more',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurface
                                .withValues(alpha: AppDesign.opacityMedium),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: TimetableWidget(
              timetableSlots: slots,
              size: TimetableSize.compact,
              incompleteSelectionWarnings: const [],
              readOnly: true,
            ),
          ),
        ],
      ),
    );
  }
}

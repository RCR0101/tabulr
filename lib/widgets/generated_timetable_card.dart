import 'common/app_tappable.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../models/timetable_constraints.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'timetable/course_palette.dart';
import 'week_print.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

class GeneratedTimetableCard extends StatelessWidget {
  final RankedTimetable ranked;
  final VoidCallback onSelect;

  /// Instead of the list of sections that set it apart.
  final String? title;

  /// When non-null, a compare checkbox is shown and toggling it calls this.
  final VoidCallback? onToggleCompare;
  final bool selectedForCompare;

  /// Axes this result can turn into an honest hard constraint for the next run.
  final List<RankAxis> protectableAxes;
  final ValueChanged<RankAxis>? onProtectAxis;

  const GeneratedTimetableCard({
    super.key,
    required this.ranked,
    required this.onSelect,
    this.title,
    this.onToggleCompare,
    this.selectedForCompare = false,
    this.protectableAxes = const [],
    this.onProtectAxis,
  });

  GeneratedTimetable get timetable => ranked.timetable;

  String get _weekFacts {
    if (timetable.sections.isEmpty || timetable.sections.any((s) => s.section.isUnscheduled)) {
      return 'Some class times unknown';
    }
    final week = WeekShape.of(timetable.sections.map((s) => s.section));
    final early = week.earlyDays.length;
    final free = week.freeDays;
    final days = free.isEmpty ? 'No free days' : free.length == 1
        ? '${getDayName(free.first)} free' : '${free.length} free days';
    return '$days · 8 AM starts: ${early == 0 ? 'none' : early}';
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      if (onToggleCompare != null)
                        Padding(
                          padding: const EdgeInsets.only(right: 4),
                          child: Tooltip(
                            message: 'Select to compare',
                            child: Semantics(
                              checked: selectedForCompare,
                              child: AppTappable(
                                onTap: onToggleCompare,
                                borderRadius: AppDesign.innerBorderRadius(context),
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    selectedForCompare ? Icons.check_box : Icons.check_box_outline_blank,
                                    size: 20,
                                    color: selectedForCompare ? scheme.primary : scheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      Flexible(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              title ?? timetable.id,
                              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (timetable.totalCredits > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.secondaryContainer,
                                  borderRadius: AppDesign.chipBorderRadius(context),
                                ),
                                child: Text(
                                  '${timetable.totalCredits.toStringAsFixed(timetable.totalCredits % 1 == 0 ? 0 : 1)}'
                                  ' ${timetable.creditBasis.label}',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSecondaryContainer),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: onSelect,
                  child: const Text('Select'),
                ),
              ],
            ),
            const SizedBox(height: 10),

            Tooltip(
              message: 'Why this rank?',
              child: InkWell(
                onTap: () => _showTradeoff(context),
                borderRadius: AppDesign.buttonBorderRadius(context),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(child: Text(_weekFacts, style: Theme.of(context).textTheme.titleSmall)),
                        const SizedBox(width: 4),
                        Icon(Icons.info_outline, size: 15, color: AppDesign.muted(context)),
                      ],
                    ),
                    _tierBadge(context),
                    if (ranked.weakAxes.isNotEmpty)
                      Text(
                        'relaxes ${ranked.weakAxes.map((a) => a.shortLabel).join(', ')}',
                        style: TextStyle(fontSize: 11, color: AppDesign.warning(context)),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),

            LayoutBuilder(
              builder: (context, box) {
                final print = WeekPrint(
                  sections: _selected,
                  tile: const Size(19, 12),
                  dayLetters: true,
                );
                if (box.maxWidth < 480) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [print, _sections(context)],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 18,
                  children: [print, Expanded(child: _sections(context))],
                );
              },
            ),

            const SizedBox(height: 12),

            if (timetable.pros.isNotEmpty) ...[
              Row(
                children: [
                  Icon(Icons.check_circle, color: AppDesign.success(context), size: 16),
                  const SizedBox(width: 4),
                  Text('Pros:', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: AppDesign.opacityMedium))),
                ],
              ),
              const SizedBox(height: 4),
              ...timetable.pros.map((pro) => Padding(
                padding: const EdgeInsets.only(left: 20, bottom: 2),
                child: Text('• $pro', style: TextStyle(fontSize: 12, color: AppDesign.success(context))),
              )),
            ],

            if (timetable.cons.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.warning, color: AppDesign.warning(context), size: 16),
                  const SizedBox(width: 4),
                  Text('Cons:', style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: AppDesign.opacityMedium))),
                ],
              ),
              const SizedBox(height: 4),
              ...timetable.cons.map((con) => Padding(
                padding: const EdgeInsets.only(left: 20, bottom: 2),
                child: Text('• $con', style: TextStyle(fontSize: 12, color: AppDesign.warning(context))),
              )),
            ],
          ],
        ),
      ),
    );
  }

  List<SelectedSection> get _selected => [
    for (final s in timetable.sections)
      SelectedSection(
        courseCode: s.courseCode,
        sectionId: s.sectionId,
        section: s.section,
      ),
  ];

  /// Every section, its colour matching the week beside it.
  Widget _sections(BuildContext context) {
    final palette = CoursePalette.forSections(context, _selected);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: timetable.sections.map((section) {
        final isOptional = timetable.optionalCourseCodes.contains(section.courseCode);
        final schedule = TimeSlotInfo.getFormattedSchedule(section.section.schedule);
        final instructor = section.section.instructor;

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isOptional
                ? Theme.of(context).colorScheme.tertiaryContainer.withValues(alpha: AppDesign.opacityLow)
                : Theme.of(context).colorScheme.primaryContainer.withValues(alpha: AppDesign.opacityLow),
            borderRadius: AppDesign.innerBorderRadius(context),
            border: Border.all(
              color: isOptional
                  ? Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.3)
                  : Theme.of(context).colorScheme.primary.withValues(alpha: 0.3),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${section.courseCode} - ${section.sectionId}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: palette.colorFor(section.courseCode),
                ),
              ),
              if (instructor.isNotEmpty)
                Text(instructor, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: AppDesign.opacityMedium))),
              if (schedule.isNotEmpty)
                Text(schedule, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _tierBadge(BuildContext context) {
    final (label, color) = switch (ranked.tier) {
      1 => ('Best trade-off', AppDesign.success(context)),
      2 => ('Strong', Theme.of(context).colorScheme.primary),
      _ => ('Tier ${ranked.tier}', AppDesign.muted(context)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color, borderRadius: AppDesign.chipBorderRadius(context)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (ranked.tier == 1) ...[
            Icon(Icons.star, size: 12, color: Theme.of(context).colorScheme.onPrimary),
            const SizedBox(width: 3),
          ],
          Text(
            label,
            style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  /// Explains why this option ranks where it does.
  void _showTradeoff(BuildContext context) {
    final axes = ranked.axisSatisfaction.keys.toList();
    AppDialog.adaptive(
      context: context,
      title: 'Why this rank?',
      icon: Icons.insights_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [_tierBadge(context), const SizedBox(width: 8), Text('Fit ${(ranked.closeness * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.w600))]),
          const SizedBox(height: 6),
          Text(
            ranked.tier == 1
                ? 'No other option is better in every way.'
                : 'Another option does better on everything below. This one is a compromise.',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 12),
          if (axes.isEmpty)
            Text('All the options are the same on what you asked for.',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)))
          else
            ...axes.map((a) => _axisBar(context, a, ranked.axisSatisfaction[a]!, ranked.weakAxes.contains(a))),
          if (axes.isNotEmpty) Text(
            'Each bar compares this with the best option here.',
            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          if (onProtectAxis != null && protectableAxes.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Keep something you like next time',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final axis in protectableAxes)
                  ActionChip(
                    avatar: const Icon(Icons.lock_outline, size: 16),
                    label: Text('Keep ${axis.shortLabel}'),
                    onPressed: () {
                      Navigator.of(context).pop();
                      onProtectAxis!(axis);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Makes this a must-have and looks again.',
              style: TextStyle(
                fontSize: 11,
                color: Theme.of(
                  context,
                ).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
      actions: [
        AppButton(label: 'Got it', onTap: () => Navigator.of(context).pop()),
      ],
    );
  }

  Widget _axisBar(BuildContext context, RankAxis axis, double value, bool weak) {
    final color = weak ? AppDesign.warning(context) : AppDesign.success(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 130,
            child: Text(axis.label, style: const TextStyle(fontSize: 12)),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: AppDesign.innerBorderRadius(context),
              child: LinearProgressIndicator(
                value: value.clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('${(value * 100).round()}%', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

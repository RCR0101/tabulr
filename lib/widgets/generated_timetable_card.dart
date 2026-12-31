import 'dart:math' show min;

import 'common/app_tappable.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../models/timetable_constraints.dart';
import '../services/core/option_notes.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'timetable/course_palette.dart';
import 'week_print.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

class GeneratedTimetableCard extends StatefulWidget {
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

  /// How it differs from the other options it is listed with.
  final OptionNotes notes;

  const GeneratedTimetableCard({
    super.key,
    required this.ranked,
    required this.onSelect,
    this.title,
    this.onToggleCompare,
    this.selectedForCompare = false,
    this.protectableAxes = const [],
    this.onProtectAxis,
    this.notes = const OptionNotes(),
  });

  @override
  State<GeneratedTimetableCard> createState() => _GeneratedTimetableCardState();
}

class _GeneratedTimetableCardState extends State<GeneratedTimetableCard> {
  bool _open = false;

  RankedTimetable get ranked => widget.ranked;
  GeneratedTimetable get timetable => ranked.timetable;
  OptionNotes get notes => widget.notes;
  List<RankAxis> get protectableAxes => widget.protectableAxes;
  ValueChanged<RankAxis>? get onProtectAxis => widget.onProtectAxis;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final credits = timetable.totalCredits;
    // No LayoutBuilder in here: cards side by side are measured to match.
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        widget.title ?? timetable.id,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Tooltip(
                        message: 'Why this rank?',
                        child: AppTappable(
                          onTap: () => _showTradeoff(context),
                          borderRadius: AppDesign.chipBorderRadius(context),
                          child: _tierBadge(context, info: true),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: widget.onSelect,
                  child: const Text('Select'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 18,
              children: [
                WeekPrint(
                  sections: _selected,
                  outlined: [for (final c in notes.changed) c.now.section],
                  tile: const Size(21, 13),
                  dayLetters: true,
                ),
                Expanded(child: _facts(context)),
              ],
            ),
            if (notes.likeOption case final like? when notes.changed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: _changes(context, like),
              ),
            for (final con in notes.cons)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: _note(
                  Icons.warning_amber_rounded,
                  con,
                  AppDesign.warning(context),
                ),
              ),
            if (ranked.weakAxes.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'relaxes ${ranked.weakAxes.map((a) => a.shortLabel).join(', ')}',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppDesign.warning(context),
                  ),
                ),
              ),
            const SizedBox(height: 6),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (widget.onToggleCompare != null)
                  Semantics(
                    checked: widget.selectedForCompare,
                    child: TextButton.icon(
                      style: _quiet,
                      onPressed: widget.onToggleCompare,
                      icon: Icon(
                        widget.selectedForCompare
                            ? Icons.check_box
                            : Icons.check_box_outline_blank,
                        size: 18,
                      ),
                      label: const Text('Compare'),
                    ),
                  ),
                TextButton.icon(
                  style: _quiet,
                  onPressed: () => setState(() => _open = !_open),
                  iconAlignment: IconAlignment.end,
                  icon: Icon(
                    _open ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                  ),
                  label: Text(
                    _open
                        ? 'Hide sections'
                        : timetable.sections.length == 1
                        ? 'See 1 section'
                        : 'See ${timetable.sections.length} sections',
                  ),
                ),
              ],
            ),
            if (_open) ...[
              const SizedBox(height: 4),
              if (credits > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '${credits.toStringAsFixed(credits % 1 == 0 ? 0 : 1)}'
                    ' ${timetable.creditBasis.label}',
                    style: TextStyle(
                      fontSize: 13,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              _sections(context),
              for (final pro in timetable.pros)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _note(Icons.check, pro, AppDesign.success(context)),
                ),
              const SizedBox(height: 8),
            ],
          ],
        ),
      ),
    );
  }

  /// Close to the card's left edge, in line with the rest.
  static final _quiet = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 8),
  );

  Widget _note(IconData icon, String text, Color color) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 6,
    children: [
      Icon(icon, size: 16, color: color),
      Expanded(child: Text(text, style: TextStyle(fontSize: 13, color: color))),
    ],
  );

  /// The same four lines on every card, so the eye can run across them. What
  /// this option does best is named, in bold.
  Widget _facts(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final week = weekOf(timetable);
    if (week == null) {
      return const Text(
        'Some class times unknown',
        style: TextStyle(fontSize: 13),
      );
    }
    final free = week.freeDays;
    final early = week.earlyDays.length;
    final gaps = week.gapHours;
    final facts = <WeekFact, (String, String, String)>{
      WeekFact.freeDays: (
        'Days off',
        free.isEmpty
            ? 'None'
            : [for (final d in free) getDayName(d, abbreviated: true)].join(', '),
        'most',
      ),
      WeekFact.start: (
        'Starts',
        early > 0
            ? '8 AM, $early ${early == 1 ? 'day' : 'days'}'
            : WeekShape.clock(week.earliest),
        'latest',
      ),
      WeekFact.finish: (
        'Ends by',
        WeekShape.clock(week.latest + 1),
        'earliest',
      ),
      WeekFact.gaps: (
        'Gaps',
        gaps == 0 ? 'None' : '$gaps ${gaps == 1 ? 'hour' : 'hours'}',
        'fewest',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 7,
      children: [
        for (final MapEntry(key: fact, value: (label, value, word))
            in facts.entries)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(62),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    text: value,
                    children: [
                      if (notes.best.contains(fact))
                        TextSpan(
                          text: ' · $word',
                          style: TextStyle(color: AppDesign.success(context)),
                        ),
                    ],
                  ),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        notes.best.contains(fact)
                            ? FontWeight.w700
                            : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// What sets it apart from the earlier option it could be mistaken for: the
  /// classes ringed in the week above, and where they were.
  Widget _changes(BuildContext context, int like) {
    final scheme = Theme.of(context).colorScheme;
    final all = notes.changed;
    // One more line would take the room "and 1 more" does.
    final shown = all.length > 4 ? all.take(3) : all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(
          notes.sameHours
              ? 'Same hours as Option ${like + 1}. Only this changes:'
              : 'Outlined: different from Option ${like + 1}',
          style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
        ),
        for (final (:now, :was) in shown)
          Text.rich(
            TextSpan(
              text: '${now.courseCode} ${now.sectionId}  ',
              style: const TextStyle(fontWeight: FontWeight.w700),
              children: [
                TextSpan(
                  text: _change(now.section, was?.section),
                  style: const TextStyle(fontWeight: FontWeight.w400),
                ),
              ],
            ),
            style: const TextStyle(fontSize: 13),
          ),
        if (all.length > shown.length)
          Text(
            'and ${all.length - shown.length} more',
            style: const TextStyle(fontSize: 13),
          ),
      ],
    );
  }

  static String _change(Section now, Section? was) {
    final (time, before) = (_when(now), was == null ? null : _when(was));
    if (before != null && time != before) return '$time, was $before';
    final (who, whoBefore) = (now.instructor, was?.instructor ?? '');
    if (who.isEmpty) return time;
    return whoBefore.isEmpty || whoBefore == who
        ? '$time, $who'
        : '$who, was $whoBefore';
  }

  /// "Tue Thu 10 AM", each run of days at the hour it starts.
  static String _when(Section section) => [
    for (final entry in section.schedule)
      if (entry.hours.isNotEmpty)
        '${[for (final d in entry.days) getDayName(d, abbreviated: true)].join(' ')}'
            ' ${WeekShape.clock(entry.hours.reduce(min))}',
  ].join(', ');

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

  Widget _tierBadge(BuildContext context, {bool info = false}) {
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
          Flexible(
            child: Text(
              label,
              style: TextStyle(color: Theme.of(context).colorScheme.onPrimary, fontSize: 12, fontWeight: FontWeight.w600),
            ),
          ),
          if (info) ...[
            const SizedBox(width: 4),
            Icon(Icons.info_outline, size: 13, color: Theme.of(context).colorScheme.onPrimary),
          ],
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

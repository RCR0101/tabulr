import 'dart:math' show min;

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
import 'common/app_button_styles.dart';

/// Another option with the same hours as the card it is listed on.
class OptionCopy {
  const OptionCopy({
    required this.title,
    required this.notes,
    required this.onSelect,
    required this.onToggleCompare,
    required this.isCompared,
  });

  final String title;

  /// What it changes from the card's own option.
  final OptionNotes notes;
  final VoidCallback onSelect;
  final VoidCallback onToggleCompare;

  /// Asked each time: it changes while the pop-up listing this is open.
  final bool Function() isCompared;
}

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

  /// How it differs from the other options it is listed with.
  final OptionNotes notes;

  /// Options with this very week, listed here rather than as cards.
  final List<OptionCopy> copies;

  /// Fills the height it is given, so buttons line up across a row.
  final bool fill;

  /// For a phone, where the facts need the width more than the week does.
  final bool narrow;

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
    this.copies = const [],
    this.fill = false,
    this.narrow = false,
  });

  GeneratedTimetable get timetable => ranked.timetable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final print = WeekPrint(
      sections: _selected,
      outlined: [for (final c in notes.changed) c.now.section],
      tile: Size(narrow ? 16 : 20, 12),
      dayLetters: true,
    );
    // No LayoutBuilder in here: cards side by side are measured to match.
    return Card(
      margin: const EdgeInsets.all(6),
      shape: selectedForCompare
          ? RoundedRectangleBorder(
              borderRadius: AppDesign.cardBorderRadius(context),
              side: BorderSide(color: scheme.primary, width: 2),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title ?? timetable.id,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  style: AppButtonStyles.compact,
                  onPressed: onSelect,
                  child: const Text('Select'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Large text leaves no room beside the week on a phone.
            if (narrow && MediaQuery.textScalerOf(context).scale(1) > 1.2) ...[
              print,
              const SizedBox(height: 12),
              _facts(context),
            ] else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: narrow ? 12 : 16,
                children: [print, Expanded(child: _facts(context))],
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
                  'Weaker on ${ranked.weakAxes.map((a) => a.shortLabel).join(', ')}',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppDesign.warning(context),
                  ),
                ),
              ),
            if (fill) const Spacer(),
            const SizedBox(height: 6),
            Transform.translate(
              // The buttons' own padding, so their words line up with the rest.
              offset: const Offset(-8, 0),
              child: Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (onToggleCompare case final toggle?)
                    _compare(selectedForCompare, toggle),
                  TextButton(
                    style: _quiet,
                    onPressed: () => _showDetails(context),
                    child: Text(
                      copies.isEmpty
                          ? 'Details'
                          : 'Details, ${copies.length} more like it',
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compare(bool selected, VoidCallback toggle) => Semantics(
    checked: selected,
    child: TextButton.icon(
      style: _quiet,
      onPressed: toggle,
      icon: Icon(
        selected ? Icons.check_box : Icons.check_box_outline_blank,
        size: 18,
      ),
      label: const Text('Compare'),
    ),
  );

  Widget _copy(BuildContext context, OptionCopy copy) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                copy.title,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            StatefulBuilder(
              builder:
                  (context, setState) => _compare(
                    copy.isCompared(),
                    () => setState(copy.onToggleCompare),
                  ),
            ),
            const SizedBox(width: 4),
            FilledButton.tonal(
              style: AppButtonStyles.compact,
              onPressed: () {
                Navigator.of(context).pop();
                copy.onSelect();
              },
              child: const Text('Select'),
            ),
          ],
        ),
        for (final change in copy.notes.changed) _changed(change),
      ],
    ),
  );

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
        for (final change in shown) _changed(change),
        if (all.length > shown.length)
          Text(
            'and ${all.length - shown.length} more',
            style: const TextStyle(fontSize: 13),
          ),
      ],
    );
  }

  static Widget _changed(
    ({ConstraintSelectedSection now, ConstraintSelectedSection? was}) change,
  ) => Text.rich(
    TextSpan(
      text: '${change.now.courseCode} ${change.now.sectionId}  ',
      style: const TextStyle(fontWeight: FontWeight.w700),
      children: [
        TextSpan(
          text: _change(change.now.section, change.was?.section),
          style: const TextStyle(fontWeight: FontWeight.w400),
        ),
      ],
    ),
    style: const TextStyle(fontSize: 13),
  );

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

  /// Every section, its colour matching the week above.
  Widget _sections(BuildContext context) {
    final palette = CoursePalette.forSections(context, _selected);
    final quiet = TextStyle(
      fontSize: 13,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final s in timetable.sections)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Container(
                width: 12,
                height: 12,
                margin: const EdgeInsets.only(top: 3),
                decoration: BoxDecoration(
                  color: palette.colorFor(s.courseCode),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: '${s.courseCode} ${s.sectionId}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                        children: [
                          if (timetable.optionalCourseCodes.contains(
                            s.courseCode,
                          ))
                            TextSpan(text: '  Optional', style: quiet),
                        ],
                      ),
                    ),
                    Text(
                      [
                        if (_when(s.section).isNotEmpty) _when(s.section),
                        if (s.section.instructor.isNotEmpty)
                          s.section.instructor,
                      ].join(' · '),
                      style: quiet,
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }

  Widget _tierBadge(BuildContext context) {
    final (label, color) = switch (ranked.tier) {
      1 => ('Best match', AppDesign.success(context)),
      2 => ('Strong', Theme.of(context).colorScheme.primary),
      _ => ('Compromise', AppDesign.muted(context)),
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
        ],
      ),
    );
  }

  /// What it holds, what else has the same hours, and why it ranks where it
  /// does.
  void _showDetails(BuildContext context) {
    final axes = ranked.axisSatisfaction.keys.toList();
    final credits = timetable.totalCredits;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
    AppDialog.adaptive(
      context: context,
      title: title ?? timetable.id,
      subtitle:
          credits > 0
              ? '${credits.toStringAsFixed(credits % 1 == 0 ? 0 : 1)}'
                  ' ${timetable.creditBasis.label}'
              : null,
      icon: Icons.calendar_view_week_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sections(context),
          for (final pro in timetable.pros)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _note(Icons.check, pro, AppDesign.success(context)),
            ),
          if (copies.isNotEmpty) ...[
            heading('Same hours, other sections'),
            for (final copy in copies) _copy(context, copy),
          ],
          heading('Why this rank?'),
          Row(children: [_tierBadge(context), const SizedBox(width: 8), Text('Fit ${(ranked.closeness * 100).round()}%', style: const TextStyle(fontWeight: FontWeight.w600))]),
          const SizedBox(height: 6),
          Text(
            ranked.tier == 1
                ? 'No other option is better in every way.'
                : 'Another option does better on everything below. This one is a compromise.',
            style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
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
        AppButton(
          label: 'Close',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(),
        ),
        AppButton(
          label: 'Select',
          onTap: () {
            Navigator.of(context).pop();
            onSelect();
          },
        ),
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

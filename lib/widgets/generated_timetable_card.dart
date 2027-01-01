import 'dart:math' show min;

import 'package:flutter/material.dart';
import '../models/week_fact.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../models/timetable_constraints.dart';
import '../services/core/option_notes.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'timetable/course_palette.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

/// One option's name, what its week is like and how it differs from another. The
/// week itself is drawn below it.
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

  /// How it stands out among all the options.
  final OptionNotes notes;

  /// What it changes from the option called [against], and how to show that one.
  /// Null for the one the others are compared with.
  final OptionNotes? changes;
  final String against;
  final VoidCallback? onAgainst;

  /// Options with this very week, one button each.
  final List<Widget> copies;

  /// Before the other buttons.
  final List<Widget> leading;

  /// For a phone, where choosing it is a button at the foot of the page.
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
    this.changes,
    this.against = '',
    this.onAgainst,
    this.copies = const [],
    this.leading = const [],
    this.narrow = false,
  });

  GeneratedTimetable get timetable => ranked.timetable;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final warning = AppDesign.warning(context);
    final quiet = TextStyle(fontSize: 13, color: scheme.onSurfaceVariant);
    // Read out as it changes.
    final name = Semantics(
      container: true,
      header: true,
      liveRegion: true,
      child: Text(
        title ?? timetable.id,
        style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
      ),
    );
    final standing = Text(
      ranked.tier == 1 ? 'Best match' : 'Also worth a look',
      style: quiet,
    );
    final buttons = [
      ...leading,
      if (onToggleCompare case final toggle?)
        _compare(selectedForCompare, toggle),
      TextButton(
        style: _quiet,
        onPressed: () => _showDetails(context),
        child: const Text('Details'),
      ),
      if (!narrow)
        FilledButton(
          onPressed: onSelect,
          child: Text('Use ${title ?? 'this'}'),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        if (narrow) ...[
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [name, ...buttons],
          ),
          standing,
        ] else
          Row(
            spacing: 4,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [name, standing],
                ),
              ),
              ...buttons,
            ],
          ),
        _facts(context),
        if (copies.isNotEmpty)
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [Text('Same hours:', style: quiet), ...copies],
          ),
        // All in one line where it fits, so the week below keeps its place from
        // one option to the next.
        Wrap(
          spacing: 18,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (changes case final changes?) ...[
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    changes.changed.isEmpty
                        ? 'The same as '
                        : changes.sameHours
                        ? 'Same hours, other sections than '
                        : 'Outlined: different from ',
                    style: quiet,
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      minimumSize: const Size(0, 28),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: onAgainst,
                    child: Text(
                      against,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              for (final change in changes.changed.take(6)) _changed(change),
              if (changes.changed.length > 6)
                Text('and ${changes.changed.length - 6} more', style: quiet),
            ] else if (!narrow)
              Text('', style: quiet), // the line the other options have
            for (final con in notes.cons)
              Text(con, style: TextStyle(fontSize: 13, color: warning)),
            if (ranked.weakAxes.isNotEmpty)
              Text(
                'Weaker on ${ranked.weakAxes.map((a) => a.shortLabel).join(', ')}',
                style: TextStyle(fontSize: 13, color: warning),
              ),
          ],
        ),
      ],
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

  /// The same facts for every option, in the same places, so the eye can stay
  /// put while flipping. What this one does best is named, in bold.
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
    final busiest = DayOfWeek.values.reduce(
      (a, b) => week.hours[b]!.length > week.hours[a]!.length ? b : a,
    );
    final facts = <(WeekFact?, String, String)>[
      (
        WeekFact.freeDays,
        'Days off',
        free.isEmpty
            ? 'None'
            : [for (final d in free) getDayName(d, abbreviated: true)].join(', '),
      ),
      (
        WeekFact.start,
        'Starts',
        early > 0
            ? '8 AM, $early ${early == 1 ? 'day' : 'days'}'
            : WeekShape.clock(week.earliest),
      ),
      (WeekFact.finish, 'Ends by', WeekShape.clock(week.latest + 1)),
      (WeekFact.gaps, 'Gaps', gapsIn(week)),
      (
        null,
        'Busiest',
        '${getDayName(busiest, abbreviated: true)}, ${week.hours[busiest]!.length} h',
      ),
    ];
    final width = MediaQuery.textScalerOf(context).scale(narrow ? 104 : 132);
    return Wrap(
      spacing: 10,
      runSpacing: 6,
      children: [
        for (final (fact, label, value) in facts)
          SizedBox(
            width: width,
            child: Text.rich(
              TextSpan(
                text: '$label\n',
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                children: [
                  TextSpan(
                    text: value,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  if (notes.best.contains(fact))
                    TextSpan(
                      text: ' · ${fact!.best}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppDesign.success(context),
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static String gapsIn(WeekShape week) => switch (week.gapHours) {
    0 => 'None',
    1 => '1 hour',
    final n => '$n hours',
  };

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

  List<SelectedSection> _selected(BuildContext context) =>
      CoursePalette.coloured(context, [
        for (final s in timetable.sections)
          SelectedSection(
            courseCode: s.courseCode,
            sectionId: s.sectionId,
            section: s.section,
          ),
      ]);

  /// Every section, its colour matching the week above.
  Widget _sections(BuildContext context) {
    final palette = CoursePalette.forSections(context, _selected(context));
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
          label: 'Use ${title ?? 'this'}',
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

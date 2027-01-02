import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/registration.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/guided_steps.dart';
import 'common/tabulr_mark.dart';
import 'missing_parts.dart' show partName;
import 'registration_tools.dart';
import 'week_print.dart';

/// Asks "if this fills up, what next?" for each of [items], riskiest first. Every answer is saved as it is given.
Future<void> chooseBackups(
  BuildContext context,
  Registration session, {
  required List<SelectedSection> items,
  required Set<String> shortlist,
  required Future<bool> Function(SelectedSection item, Backups order) save,
}) => AppDialog.panel<void>(
  context: context,
  title: 'Choose backups',
  maxWidth: 480,
  maxHeight: 620,
  builder: (_) => BackupPlanner(
    session: session,
    items: items,
    shortlist: shortlist,
    save: save,
  ),
);

class BackupPlanner extends StatefulWidget {
  const BackupPlanner({
    super.key,
    required this.session,
    required this.items,
    required this.shortlist,
    required this.save,
  });

  final Registration session;
  final List<SelectedSection> items;
  final Set<String> shortlist;
  final Future<bool> Function(SelectedSection item, Backups order) save;

  @override
  State<BackupPlanner> createState() => _BackupPlannerState();
}

class _BackupPlannerState extends State<BackupPlanner> {
  static const _shown = 4;

  /// The questions, with what fits for each. Null while still looking.
  List<({SelectedSection item, List<HotSwap> fits})>? _steps;

  /// Where nothing but another course would help.
  final _alone = <SelectedSection>[];
  int _at = 0;
  bool _saving = false;
  final _picked = <String>[];

  @override
  void initState() {
    super.initState();
    _look();
  }

  bool _has(SelectedSection item) =>
      widget.session.chain(item).isNotEmpty ||
      (widget.session.courseBackups[item.courseCode]?.isNotEmpty ?? false);

  Future<void> _look() async {
    final steps = <({SelectedSection item, List<HotSwap> fits})>[];
    for (final item in widget.items) {
      if (widget.session.status(Registration.id(item)) != 'open' || _has(item)) continue;
      // Let the pop-up draw: a course with many sections takes a moment.
      await Future<void>.delayed(const Duration(milliseconds: 4));
      if (!mounted) return;
      final fits = widget.session.sectionSwaps(item);
      if (fits.isEmpty) {
        _alone.add(item);
      } else {
        steps.add((item: item, fits: fits));
      }
    }
    // Riskiest first: the fewer that fit, the sooner it matters.
    steps.sort((a, b) => a.fits.length.compareTo(b.fits.length));
    setState(() => _steps = steps);
  }

  String _title(SelectedSection s) =>
      widget.session.week.availableCourses
          .where((c) => c.courseCode == s.courseCode)
          .firstOrNull
          ?.courseTitle ??
      '';

  Future<void> _save(SelectedSection item, Backups order, {bool next = true}) async {
    setState(() => _saving = true);
    final ok = await widget.save(item, order);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (ok && next) _next();
    });
  }

  void _next() {
    _at++;
    _picked.clear();
  }

  /// The full list, with every section and any other course.
  Future<void> _more(SelectedSection item, {bool next = true}) async {
    final order = await editFallbacks(
      context,
      widget.session,
      item,
      shortlist: widget.shortlist,
    );
    if (order == null || !mounted) return;
    await _save(item, order, next: next && order.sections.length + order.courses.length > 0);
  }

  @override
  Widget build(BuildContext context) {
    final steps = _steps;
    if (steps == null) return const Center(child: TileLoader());
    final step = _at < steps.length ? steps[_at] : null;
    final scheme = Theme.of(context).colorScheme;
    return GuidedSteps(
      progress: [
        for (final (i, s) in steps.indexed)
          i == _at
              ? scheme.primary
              : _has(s.item)
              ? AppDesign.success(context)
              : i < _at
              ? scheme.onSurface.withAlpha(80)
              : GuidedSteps.waiting(context),
      ],
      progressLabel: step == null ? 'Done' : 'Section ${_at + 1} of ${steps.length}',
      step: step == null ? '' : Registration.id(step.item),
      actions: step == null
          ? AppButton(label: 'Done', expand: true, onTap: () => Navigator.pop(context))
          : StepButtons(
              AppButton(
                label: 'Skip',
                variant: AppButtonVariant.secondary,
                expand: true,
                onTap: _saving ? null : () => setState(_next),
              ),
              AppButton(
                label: _at == steps.length - 1 ? 'Save' : 'Save and next',
                expand: true,
                isLoading: _saving,
                onTap: _picked.isEmpty
                    ? null
                    : () => _save(step.item, (
                        sections: [..._picked],
                        courses: const [],
                      )),
              ),
            ),
      child: step == null ? _done(context) : _ask(context, step.item, step.fits),
    );
  }

  Widget _ask(BuildContext context, SelectedSection item, List<HotSwap> fits) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          Registration.id(item),
          over: 'If this fills up, what next?',
          under: [
            [_title(item), partName(item.section.type)].where((t) => t.isNotEmpty).join(' · '),
            TimeSlotInfo.compactSchedule(item.section.schedule, longDays: true),
            [item.section.instructor, roomOf(item.section.room)].where((t) => t.isNotEmpty).join(' · '),
          ].where((t) => t.isNotEmpty).join('\n'),
        ),
        const SizedBox(height: 16),
        for (final swap in fits.take(_shown))
          ChoiceCard(
            title: swap.section!,
            detail: swap.lines,
            selected: _picked.contains(swap.section),
            strong: _picked.contains(swap.section),
            onTap: () => setState(() {
              if (!_picked.remove(swap.section)) _picked.add(swap.section!);
            }),
            leading: CircleAvatar(
              radius: 14,
              backgroundColor: _picked.contains(swap.section)
                  ? scheme.primary
                  : scheme.onSurface.withAlpha(20),
              foregroundColor: scheme.onPrimary,
              child: _picked.contains(swap.section)
                  ? Text('${_picked.indexOf(swap.section!) + 1}')
                  : null,
            ),
            trailing: WeekPrint(
              sections: swap.plan!.newSections,
              compareWith: widget.session.week.selectedSections,
              tile: const Size(13, 7),
              dayLetters: true,
              semanticLabel: '',
            ),
          ),
        Text(
          fits.length == 1
              ? 'Tap it to make it your backup.'
              : 'Tap your first choice, then your second.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        TextButton(
          onPressed: _saving ? null : () => _more(item),
          child: Text(
            fits.length > _shown
                ? '${fits.length - _shown} more, or another course'
                : 'Another course instead',
          ),
        ),
      ],
    );
  }

  Widget _done(BuildContext context) {
    final theme = Theme.of(context);
    final ready = widget.items.where(_has).length;
    // Two exams at once: no change of section can make a week that fits.
    final stuck = _steps!.isEmpty ? widget.session.explainFailure() : null;
    final left = stuck != null ? const <SelectedSection>[] : _alone.where((s) => !_has(s)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Icon(
          stuck != null
              ? Icons.warning_amber_rounded
              : ready > 0
              ? Icons.task_alt_rounded
              : Icons.low_priority_rounded,
          size: 64,
          color: stuck != null
              ? AppDesign.warning(context)
              : ready > 0
              ? AppDesign.success(context)
              : theme.colorScheme.onSurfaceVariant,
        ),
        const SizedBox(height: 12),
        StepHeading(
          stuck != null
              ? 'Fix the exam clash first'
              : ready == 0
              ? 'No backups yet'
              : '$ready ${ready == 1 ? 'section has' : 'sections have'} a backup',
          under: stuck ??
              (ready == 0
              ? 'You can come back to this any time before registration.'
              : 'If one fills up, mark it Full and swap in one tap.'),
        ),
        if (left.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('No other section fits', style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            'Try to get these first. If it is an elective, you can line up another course.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          for (final item in left)
            Row(
              children: [
                Expanded(
                  child: Text(Registration.id(item), style: theme.textTheme.titleMedium),
                ),
                TextButton(
                  onPressed: _saving ? null : () => _more(item, next: false),
                  child: Text('Add a course', semanticsLabel: 'Add a course to back up ${Registration.id(item)}'),
                ),
              ],
            ),
        ],
      ],
    );
  }
}

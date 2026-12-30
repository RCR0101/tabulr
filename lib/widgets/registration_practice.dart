import 'dart:math';

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/registration.dart';
import '../services/data/user_settings_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/guided_steps.dart';
import 'registration_tools.dart';
import 'week_print.dart';

/// True when they went on to choose backups.
Future<bool> practiseRegistration(BuildContext context, Registration source) async =>
    await AppDialog.panel<bool>(
      context: context,
      title: 'Practise registration',
      maxWidth: 480,
      maxHeight: 580,
      builder: (_) => RegistrationPractice(source: source),
    ) ??
    false;

/// Getting ready for the day. A newcomer is asked to practise, then to choose
/// backups; in the page and never over it, since some will first open it with
/// the clock running.
class RegistrationPrepare extends StatelessWidget {
  const RegistrationPrepare(this.session, {super.key, required this.onBackups});
  final Registration session;

  /// Null until the course list is here.
  final Future<void> Function()? onBackups;

  static const _all = [TutorialSections.registration, TutorialSections.backups];

  Future<void> _practise(BuildContext context) async {
    final more = await practiseRegistration(context, session);
    await _seen(const [TutorialSections.registration]);
    if (more) await _backups();
  }

  Future<void> _backups() async {
    await onBackups?.call();
    await _seen(_all);
  }

  Future<void> _seen(List<String> sections) async {
    for (final s in sections) {
      if (!UserSettingsService().isTutorialCompleted(s)) {
        await UserSettingsService().markTutorialCompleted(s);
      }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UserSettingsService(),
    builder: (context, _) {
      Widget tool(IconData icon, String label, VoidCallback? run) => TextButton.icon(
        style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
        onPressed: run,
        icon: Icon(icon, size: 18),
        label: Text(label),
      );
      final usual = Wrap(
        children: [
          tool(Icons.sports_esports_outlined, 'Practise', () => _practise(context)),
          tool(Icons.low_priority_rounded, 'Backups', onBackups == null ? null : _backups),
          tool(Icons.fact_check_outlined, 'Review', () => reviewRegistration(context, session)),
        ],
      );
      final settings = UserSettingsService();
      final practised = settings.isTutorialCompleted(TutorialSections.registration);
      final hasBackups = session.fallbacks.values.any((b) => b.isNotEmpty) ||
          session.week.selectedSections.any(
            (s) => session.courseBackups[s.courseCode]?.isNotEmpty ?? false,
          );
      if (!settings.isReady ||
          practised &&
              (hasBackups || settings.isTutorialCompleted(TutorialSections.backups))) {
        return usual;
      }
      final theme = Theme.of(context);
      final intro = Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  practised ? 'No backups yet' : 'First time here?',
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  practised
                      ? 'Choose what to take if one fills up.'
                      : 'Take a one-minute practice run.',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          FilledButton.tonal(
            onPressed: practised
                ? onBackups == null ? null : _backups
                : () => _practise(context),
            child: Text(practised ? 'Choose' : 'Practise'),
          ),
          IconButton(
            tooltip: 'Not now',
            onPressed: () => _seen(_all),
            icon: const Icon(Icons.close_rounded, size: 20),
          ),
        ],
      );
      // As tall as both, or the first real mark would move the buttons below.
      return IndexedStack(
        alignment: AlignmentDirectional.centerStart,
        index: session.locked.isEmpty && session.blocked.isEmpty ? 0 : 1,
        children: [intro, usual],
      );
    },
  );
}

typedef _Way = ({String title, String detail, bool yours, List<SelectedSection> week});

/// Registration day, one section at a time. An isolated copy: no editor
/// commands, storage writes or companion updates.
class RegistrationPractice extends StatefulWidget {
  const RegistrationPractice({super.key, required this.source, this.random});
  final Registration source;
  final Random? random;
  @override
  State<RegistrationPractice> createState() => _PracticeState();
}

class _PracticeState extends State<RegistrationPractice> {
  late final _random = widget.random ?? Random();
  late Registration _trial = _fresh();
  final _left = <String>[];
  int _swapped = 0;

  Registration _fresh() => widget.source.practice()
    ..registered.clear()
    ..closed.clear();

  List<SelectedSection> get _rows => _trial.week.selectedSections;

  /// A full section comes first: it is what needs dealing with.
  SelectedSection? get _now =>
      _rows.where((s) => _trial.blocked.contains(Registration.id(s))).firstOrNull ??
      _rows.where((s) => _trial.status(Registration.id(s)) == 'open').firstOrNull;

  void _restart() => setState(() {
    _trial = _fresh();
    _left.clear();
    _swapped = 0;
  });

  void _take(List<SelectedSection> week) => setState(() {
    final sections = [...week];
    _rows
      ..clear()
      ..addAll(sections);
    _swapped++;
  });

  /// What to do about [item] being full, the student's own backups first.
  List<_Way> _ways(SelectedSection item) {
    final id = Registration.id(item);
    final own = [for (final s in _trial.hotSwaps(id)) if (s.plan != null) s];
    String alsoMoves(Iterable<String> moved) =>
        moved.isEmpty ? 'Nothing else moves' : 'Also moves ${moved.join(', ')}';
    return [
      for (final s in own)
        (
          title: s.section == null ? 'Take ${s.code}' : 'Take ${s.section}',
          detail: s.detail,
          yours: true,
          week: s.plan!.newSections,
        ),
      for (final plan in _trial.options())
        if (plan.changes.where((c) => c.requested).firstOrNull case final change?
            when !own.any((s) => s.section == change.toSectionId))
          (
            title: 'Take ${change.toSectionId}',
            detail: [
              if (plan.newSections.where((s) =>
                      s.courseCode == change.courseCode &&
                      s.sectionId == change.toSectionId).firstOrNull
                  case final to?)
                TimeSlotInfo.compactSchedule(to.section.schedule),
              alsoMoves(plan.collateralChanges.map((c) => '${c.courseCode} to ${c.toSectionId}')),
            ].join(' · '),
            yours: false,
            week: plan.newSections,
          ),
    ].take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final item = _now;
    final full = item != null && _trial.blocked.isNotEmpty;
    return GuidedSteps(
      progress: _progress(context, item),
      progressLabel: '${_trial.locked.length} of ${_rows.length + _left.length} selected',
      step: (item == null ? '' : Registration.id(item), full),
      actions: item == null
              ? StepButtons(
                  AppButton(label: 'Practise again', variant: AppButtonVariant.secondary, expand: true, onTap: _restart),
                  AppButton(
                    label: 'Choose backups',
                    expand: true,
                    onTap: () => Navigator.pop(context, true),
                  ),
                )
              : full
              ? StepButtons(
                  AppButton(
                    label: 'Go back',
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onTap: () => setState(() => _trial.mark(Registration.id(item), 'open')),
                  ),
                  AppButton(
                    label: 'Drop course',
                    variant: _ways(item).isEmpty
                        ? AppButtonVariant.primary
                        : AppButtonVariant.secondary,
                    expand: true,
                    onTap: () => setState(() {
                      // The whole course: ERP won't keep a lecture without its lab.
                      final gone = _rows.where((s) => s.courseCode == item.courseCode);
                      _left.addAll(gone.map(Registration.id));
                      _rows.removeWhere((s) => s.courseCode == item.courseCode);
                    }),
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    StepButtons(
                      AppButton(
                        label: 'Full',
                        icon: Icons.block,
                        variant: AppButtonVariant.danger,
                        expand: true,
                        onTap: () => _answer(item, false),
                      ),
                      AppButton(
                        label: 'Selected',
                        icon: Icons.check_rounded,
                        expand: true,
                        onTap: () => _answer(item, true),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _answer(item, _random.nextDouble() > .4),
                      child: const Text('Surprise me'),
                    ),
                  ],
                ),
      child: item == null
          ? _done(context)
          : full
          ? _fullStep(context, item)
          : _askStep(context, item),
    );
  }

  void _answer(SelectedSection item, bool got) => setState(
    () => _trial.mark(Registration.id(item), got ? 'registered' : 'full'),
  );

  List<Color> _progress(BuildContext context, SelectedSection? now) {
    final scheme = Theme.of(context).colorScheme;
    return [
      for (final s in _rows)
        switch (_trial.status(Registration.id(s))) {
          'registered' => AppDesign.success(context),
          'full' => scheme.error,
          _ => identical(s, now) ? scheme.primary : GuidedSteps.waiting(context),
        },
      for (final _ in _left) scheme.error.withAlpha(90),
    ];
  }

  String _title(SelectedSection s) =>
      _trial.week.availableCourses
          .where((c) => c.courseCode == s.courseCode)
          .firstOrNull
          ?.courseTitle ??
      '';

  Widget _askStep(BuildContext context, SelectedSection item) {
    final done = _trial.locked.length + _left.length;
    return Column(
      children: [
        StepHeading(
          Registration.id(item),
          over: done == 0 ? 'Pretend you just added this on ERP' : 'Next on ERP',
          under: [
            _title(item),
            TimeSlotInfo.compactSchedule(item.section.schedule),
          ].where((t) => t.isNotEmpty).join('\n'),
        ),
        const SizedBox(height: 20),
        WeekPrint(
          sections: _rows,
          candidates: [item],
          tile: const Size(30, 15),
          dayLetters: true,
        ),
        const SizedBox(height: 20),
        Text('Did you get it?', style: Theme.of(context).textTheme.titleMedium),
      ],
    );
  }

  Widget _fullStep(BuildContext context, SelectedSection item) {
    final scheme = Theme.of(context).colorScheme;
    final ways = _ways(item);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepHeading(
          Registration.id(item),
          over: 'Full',
          under: ways.isEmpty
              ? 'No other section fits your week.'
              : 'Tabulr found what still fits. Pick one.',
          color: scheme.error,
        ),
        const SizedBox(height: 20),
        if (ways.isEmpty)
          Text(
            'On the day, take another course instead. Choose it as a backup now and it shows up right here.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        for (final (i, way) in ways.indexed)
          ChoiceCard(
            title: way.yours ? '${way.title} · your backup' : way.title,
            detail: way.detail,
            strong: i == 0,
            onTap: () => _take(way.week),
            trailing: WeekPrint(
              sections: way.week,
              compareWith: _rows,
              tile: const Size(11, 6),
              semanticLabel: '',
            ),
          ),
      ],
    );
  }

  Widget _done(BuildContext context) {
    final theme = Theme.of(context);
    Widget figure(int n, String label) => Expanded(
      child: Column(
        children: [
          Text('$n', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
    return Column(
      children: [
        const SizedBox(height: 12),
        Icon(Icons.task_alt_rounded, size: 64, color: AppDesign.success(context)),
        const SizedBox(height: 12),
        Text(
          "That's all of it",
          style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            figure(_trial.locked.length, 'selected'),
            figure(_swapped, 'swapped'),
            figure({for (final id in _left) id.split(' ').take(2).join(' ')}.length, 'dropped'),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          _swapped + _left.length == 0
              ? 'Now choose what to take if one fills up.'
              : 'Choose backups now, and on the day they are one tap away.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium,
        ),
      ],
    );
  }
}

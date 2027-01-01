import '../utils/page_info_helper.dart';
import 'dart:math' show min;
import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/credit_mix.dart';
import '../models/elective_pool.dart';
import '../models/timetable.dart';
import '../services/core/elective_finder.dart';
import '../services/core/elective_fit.dart';
import '../services/core/timetable_service.dart';
import '../services/core/week_options.dart';
import '../services/ui/secure_logger.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_tab_bar.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/week_print.dart';
import '../widgets/common/tabulr_mark.dart';

/// Asks how many electives of each kind, and offers whole weeks with them in.
class ElectiveFinderScreen extends StatefulWidget {
  const ElectiveFinderScreen({
    super.key,
    required this.fit,
    required this.catalog,
    required this.loadPool,
    required this.basis,
    required this.onUse,
    required this.useLabel,
    this.shortlist = const {},
    this.fromShortlist = false,
  });

  final ElectiveFit fit;
  final List<Course> catalog;

  /// The electives in one pool the student could still take.
  final Future<List<Course>> Function(ElectivePool pool) loadPool;
  final CreditBasis basis;

  /// Takes the week. True closes the page.
  final Future<bool> Function(List<SelectedSection> sections, String name)
  onUse;
  final String useLabel;
  final Set<String> shortlist;

  /// Opens with only shortlisted electives.
  final bool fromShortlist;

  @override
  State<ElectiveFinderScreen> createState() => _ElectiveFinderScreenState();
}

class _ElectiveFinderScreenState extends State<ElectiveFinderScreen> {
  static const _most = 4;

  final Map<ElectivePool, int> _want = {
    ElectivePool.discipline: 1,
    ElectivePool.humanities: 1,
    ElectivePool.open: 0,
  };
  final Set<WeekWish> _wishes = {};
  late bool _onlyShortlist = widget.fromShortlist;

  /// Pools already fetched.
  final Map<ElectivePool, List<Course>> _pools = {};

  /// Null while weeks are being worked out.
  ElectiveSearch? _found;
  ElectiveWeek? _week;
  bool _saving = false;
  bool _failed = false;
  bool _editPreferences = false;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    _find();
  }

  Future<void> _find() async {
    final seq = ++_seq;
    setState(() {
      _found = null;
      _week = null;
    });
    ElectiveSearch? found;
    var failed = false;
    try {
      for (final pool in ElectivePool.values) {
        if (_want[pool]! > 0 && !_pools.containsKey(pool)) {
          _pools[pool] = await widget.loadPool(pool);
          // Coming from the shortlist: don't ask for a kind it doesn't have.
          if (widget.fromShortlist) {
            final starred =
                _pools[pool]!
                    .where((c) => widget.shortlist.contains(c.courseCode))
                    .length;
            if (_want[pool]! > starred) _want[pool] = starred;
          }
        }
      }
      // Let the tap paint first: the search runs on this thread.
      await Future<void>.delayed(const Duration(milliseconds: 16));
      if (!mounted || seq != _seq) return;
      found = await ElectiveFinder.find(
        fit: widget.fit,
        pools:
            _onlyShortlist
                ? {
                  for (final MapEntry(:key, :value) in _pools.entries)
                    key: [
                      for (final c in value)
                        if (widget.shortlist.contains(c.courseCode)) c,
                    ],
                }
                : _pools,
        want: _want,
        catalog: widget.catalog,
        basis: widget.basis,
        load: CreditMix.of(
          widget.fit.selected,
          widget.catalog,
        ).amountFor(widget.basis),
        wishes: _wishes,
        shortlist: widget.shortlist,
        cancelled: () => !mounted || seq != _seq,
      );
    } catch (e) {
      failed = true;
      SecureLogger.error('ELECTIVES', 'Elective finder failed', e);
      found = (
        weeks: const [],
        problem:
            'The electives could not be loaded. Check your connection and try '
            'again.',
      );
    }
    if (!mounted || seq != _seq || found == null) return;
    setState(() {
      _failed = failed;
      _found = found;
      _week = found!.weeks.firstOrNull;
    });
  }

  void _change(VoidCallback update) {
    update();
    _find();
  }

  Future<void> _use() async {
    final week = _week!;
    setState(() => _saving = true);
    final done = await widget.onUse(
      week.sections,
      [for (final (_, c) in week.electives) c.courseCode].join(' + '),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (done) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Find electives that fit',
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.electiveFinder),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: (box.maxWidth * 0.36).clamp(380.0, 520.0),
                    child: Column(
                      children: [
                        Expanded(child: _buildChoices()),
                        if (_week != null) _buildUseBar(),
                      ],
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildWeek()),
                ],
              );
            }
            return DefaultTabController(
              length: 2,
              child: Column(
                children: [
                  const AppTabBar(
                    tabs: [Tab(text: 'Options'), Tab(text: 'Week')],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [_buildChoices(compact: true), _buildWeek()],
                    ),
                  ),
                  if (_week != null) _buildUseBar(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildUseBar() {
    final codes = _week!.electives.map((e) => e.$2.courseCode).toList();
    final selection = Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        for (final code in codes)
          Text(code, style: Theme.of(context).textTheme.labelLarge),
      ],
    );
    final action = AppButton(
      label: widget.useLabel,
      icon: Icons.check_rounded,
      isLoading: _saving,
      onTap: _saving ? null : _use,
    );
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final many = codes.length > 3;
            final summary =
                many
                    ? TextButton(
                      onPressed:
                          () => AppDialog.adaptive<void>(
                            context: context,
                            title: 'Selected electives',
                            content: selection,
                          ),
                      child: Text('${codes.length} electives'),
                    )
                    : selection;
            if (box.maxWidth < (many ? 320 : 166 + 84 * codes.length) * scale) {
              return Column(
                spacing: 8,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [summary, action],
              );
            }
            return Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Align(alignment: Alignment.centerLeft, child: summary),
                ),
                action,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _problem(String problem) {
    final missing =
        _failed || !_onlyShortlist
            ? null
            : ElectivePool.values
                .where(
                  (pool) =>
                      _want[pool]! > 0 &&
                      !_pools[pool]!.any(
                        (c) => widget.shortlist.contains(c.courseCode),
                      ),
                )
                .firstOrNull;
    return EmptyStateWidget(
      icon: _failed ? Icons.cloud_off_outlined : Icons.event_busy_outlined,
      title: _failed ? 'Couldn’t load electives' : 'No week to show',
      subtitle:
          missing == null
              ? problem
              : 'No ${missing.short} courses are on your shortlist this semester.',
      actionLabel:
          _failed
              ? 'Retry'
              : _onlyShortlist
              ? 'Search all'
              : null,
      onAction:
          _failed
              ? _find
              : _onlyShortlist
              ? () => _change(() => _onlyShortlist = false)
              : null,
      secondaryLabel: missing == null ? null : 'Set ${missing.short} to 0',
      onSecondary:
          missing == null ? null : () => _change(() => _want[missing] = 0),
    );
  }

  Widget _buildWeek() {
    final sections = _week?.sections ?? widget.fit.selected;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Text(
            _week == null ? 'Your week now' : 'Your week with these electives',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        Expanded(
          child: TimetableWidget(
            timetableSlots: TimetableService().generateTimetableSlots(
              sections,
              widget.catalog,
            ),
            selectedSections: sections,
            availableCourses: widget.catalog,
            readOnly: true,
          ),
        ),
      ],
    );
  }

  // -- Left side --

  Widget _buildChoices({bool compact = false}) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: AppDesign.muted(context),
    );
    final found = _found;
    return ListView(
      // Keeps your place while you look at the Week tab.
      key: const PageStorageKey('elective-choices'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        if (compact)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              [
                for (final e in _want.entries)
                  if (e.value > 0) '${e.value} ${e.key.short}',
                if (_want.values.every((count) => count == 0))
                  'Select electives',
                if (_onlyShortlist) 'Shortlist only',
                for (final w in _wishes) w.label,
              ].join(' · '),
            ),
            trailing: Text(
              _editPreferences ? 'Done' : 'Edit',
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
            onTap: () => setState(() => _editPreferences = !_editPreferences),
          ),
        if (!compact || _editPreferences) ...[
          Text('How many do you want?', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final pool in ElectivePool.values) _buildStepper(pool),
          if (widget.shortlist.isNotEmpty)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Only from my shortlist'),
              value: _onlyShortlist,
              onChanged: (v) => _change(() => _onlyShortlist = v),
            ),
          const SizedBox(height: 16),
          Text(
            'Anything you want from the week?',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final wish in WeekWish.values)
                // Nothing here has an instructor yet to keep.
                if (wish != WeekWish.sameInstructor)
                  FilterChip(
                    label: Text(wish.label),
                    selected: _wishes.contains(wish),
                    onSelected:
                        (on) => _change(() {
                          if (on) {
                            _wishes
                              ..remove(wish.opposite)
                              ..add(wish);
                          } else {
                            _wishes.remove(wish);
                          }
                        }),
                  ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        for (final c in widget.fit.leftOut)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              '${c.courseCode} does not fit beside your other courses, so it '
              'is not in these weeks.',
              style: quiet,
            ),
          ),
        if (found == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: TileLoader()),
          )
        else if (found.problem case final problem?)
          _problem(problem)
        else ...[
          Text(
            '${found.weeks.length} ${found.weeks.length == 1 ? 'week' : 'weeks'} '
            'to choose from',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 2),
          Text(
            _wishes.isEmpty
                ? 'No class or exam clashes in any of them.'
                : 'No class or exam clashes. Closest to what you picked first.',
            style: quiet,
          ),
          if (widget.fit.selected.isEmpty)
            Text(
              'Built around your core courses. To fit electives beside a '
              'timetable you already have, open it and find electives there.',
              style: quiet,
            ),
          const SizedBox(height: 10),
          for (final week in found.weeks) _buildOption(week),
        ],
      ],
    );
  }

  Widget _buildStepper(ElectivePool pool) {
    final n = _want[pool]!;
    return Row(
      children: [
        Icon(pool.icon, size: 20, color: AppDesign.muted(context)),
        const SizedBox(width: 12),
        Expanded(child: Text('${pool.label} (${pool.short})')),
        IconButton(
          tooltip: 'Fewer ${pool.short}s',
          onPressed: n == 0 ? null : () => _change(() => _want[pool] = n - 1),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        SizedBox(
          width: 20,
          child: Text(
            '$n',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        IconButton(
          tooltip: 'More ${pool.short}s',
          onPressed:
              n == _most ? null : () => _change(() => _want[pool] = n + 1),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }

  Widget _buildOption(ElectiveWeek week) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = identical(week, _week);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        child: TabulrSurface(
          level:
              selected ? TabulrSurfaceLevel.raised : TabulrSurfaceLevel.panel,
          borderColor: selected ? scheme.primary : null,
          onTap: () => setState(() => _week = week),
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              // The words below it say the same, so it is silent.
              WeekPrint(
                sections: week.sections,
                candidates: [
                  for (final s in week.sections)
                    if (week.electives.any(
                      (e) => e.$2.courseCode == s.courseCode,
                    ))
                      s,
                ],
                tile: const Size(11, 7),
                semanticLabel: '',
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (pool, course) in week.electives)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (Course.usableTitle(course.courseCode, course.courseTitle)
                                      case final title?)
                                    Text(title, style: theme.textTheme.titleSmall),
                                  Text(
                                    '${course.courseCode} · ${pool.short}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                  for (final s in week.sections)
                                    if (s.courseCode == course.courseCode)
                                      _buildSection(s),
                                ],
                              ),
                            ),
                            if (widget.shortlist.contains(course.courseCode))
                              Icon(
                                Icons.star_rounded,
                                size: 18,
                                color: scheme.primary,
                                semanticLabel: 'On your shortlist',
                              ),
                          ],
                        ),
                      ),
                    Text(_facts(week.shape), style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// When it meets and who teaches it: often what decides between two weeks.
  Widget _buildSection(SelectedSection s) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final who = s.section.instructor.trim();
    return Text.rich(
      TextSpan(
        children: [
          if (s.section.type != SectionType.L)
            TextSpan(
              text: s.section.type == SectionType.P ? 'Lab ' : 'Tutorial ',
            ),
          TextSpan(
            text: _times(s),
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (who.isNotEmpty) TextSpan(text: ' · $who'),
        ],
      ),
      style: quiet,
    );
  }

  /// "Tue Thu 12 PM". A time never breaks in the middle.
  static String _times(SelectedSection s) {
    final times = [
      for (final e in s.section.schedule)
        if (e.hours.isNotEmpty)
          '${[for (final d in e.days) getDayName(d, abbreviated: true)].join(' ')}'
              ' ${WeekShape.clock(e.hours.reduce(min))}'
              '${e.hours.length > 1 ? ' for ${e.hours.length} h' : ''}'
                  .replaceAll(' ', '\u00a0'),
    ];
    return times.isEmpty ? 'No fixed time' : times.join(', ');
  }

  /// What the week is like, without calling it good or bad.
  static String _facts(WeekShape week) {
    // Saturday off is most weeks, so it only counts with another day.
    final free = [
      for (final d in week.freeDays)
        if (d != DayOfWeek.S) getDayName(d),
    ];
    final gaps = week.gapHours;
    return [
      free.isEmpty ? 'Classes every weekday' : '${free.join(', ')} free',
      gaps == 0 ? 'no gaps' : '$gaps ${gaps == 1 ? 'hour' : 'hours'} of gaps',
      if (week.earlyDays.length case final n when n > 0)
        '8\u00a0AM on $n ${n == 1 ? 'day' : 'days'}'
      else
        'no 8 AM classes',
    ].join(' · ');
  }
}

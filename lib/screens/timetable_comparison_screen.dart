import '../services/core/week_comparison.dart';
import 'package:flutter/material.dart';
import '../services/ui/secure_logger.dart';
import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../models/timetable_stats.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_tab_bar.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/timetable/course_palette.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/week_print.dart';

class TimetableComparisonScreen extends StatefulWidget {
  /// Compared directly instead of the saved timetables. The first two are
  /// pre-selected.
  final List<Timetable>? presetTimetables;

  const TimetableComparisonScreen({super.key, this.presetTimetables});

  @override
  State<TimetableComparisonScreen> createState() =>
      _TimetableComparisonScreenState();
}

class _TimetableComparisonScreenState extends State<TimetableComparisonScreen> {
  final TimetableService _timetableService = TimetableService();

  List<Timetable> _all = [];
  Timetable? _first;
  Timetable? _second;
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _showSame = false;

  @override
  void initState() {
    super.initState();
    final preset = widget.presetTimetables;
    if (preset != null && preset.isNotEmpty) {
      _setAll(preset);
      _isLoading = false;
    } else {
      _load();
    }
  }

  void _setAll(List<Timetable> all) {
    _all = all;
    // Two with something in them, if there are two.
    final best = [
      ...all.where((t) => t.selectedSections.isNotEmpty),
      ...all.where((t) => t.selectedSections.isEmpty),
    ];
    _first = best.firstOrNull;
    _second = best.length > 1 ? best[1] : null;
  }

  Future<void> _load() async {
    try {
      final timetables = await _timetableService.getAllTimetables();
      if (!mounted) return;
      setState(() {
        _setAll(timetables);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
      SecureLogger.error('UI', 'Error loading timetables', e);
    }
  }

  String _nameOf(Timetable t) =>
      t.name.isNotEmpty && t.name != 'Untitled Timetable'
          ? t.name
          : 'Timetable ${_all.indexOf(t) + 1}';

  Widget _picker(String label, Timetable? value, ValueChanged<Timetable?> set) {
    return AppDropdown<Timetable>(
      value: value,
      decoration: AppDesign.inputDecoration(
        context,
        label: label,
        hint: 'Pick a timetable',
      ),
      items: [
        for (final t in _all)
          DropdownMenuItem(
            value: t,
            child: Text(_nameOf(t), overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (t) => setState(() => set(t)),
    );
  }

  Widget _pickers() => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 900),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(
          children: [
            Expanded(child: _picker('A', _first, (t) => _first = t)),
            IconButton(
              icon: const Icon(Icons.swap_horiz_rounded),
              tooltip: 'Swap sides',
              onPressed:
                  () => setState(() {
                    final first = _first;
                    _first = _second;
                    _second = first;
                  }),
            ),
            Expanded(child: _picker('B', _second, (t) => _second = t)),
          ],
        ),
      ),
    ),
  );

  Widget _differences(Timetable a, Timetable b) {
    final theme = Theme.of(context);
    final rows = compareSections(a, b);
    final changed = rows.where((r) => !r.isSame).toList();
    final same = rows.where((r) => r.isSame).toList();
    final names = (_nameOf(a), _nameOf(b));
    final palette = CoursePalette.comparison(context, [
      ...a.selectedSections,
      ...b.selectedSections,
    ]);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WeekFacts(
                names: names,
                a: a,
                b: b,
                palette: palette,
                hasChanges: changed.isNotEmpty,
              ),
              const SizedBox(height: 24),
              Text(
                changed.isEmpty
                    ? 'Both have the same sections'
                    : '${changed.length} '
                        '${changed.length == 1 ? 'class differs' : 'classes differ'}',
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              for (final row in changed)
                _DifferenceCard(row, names: names, palette: palette),
              if (same.isNotEmpty) ...[
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => setState(() => _showSame = !_showSame),
                    icon: Icon(
                      _showSame ? Icons.expand_less : Icons.expand_more,
                    ),
                    label: Text(
                      '${_showSame ? 'Hide' : 'Show'} the ${same.length} '
                      'that ${same.length == 1 ? 'is' : 'are'} the same',
                    ),
                  ),
                ),
                if (_showSame)
                  for (final row in same)
                    _DifferenceCard(row, names: names, palette: palette),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _weeks(Timetable a, Timetable b) {
    final same = {
      for (final r in compareSections(a, b))
        if (r.isSame) '${r.courseCode}-${r.first!.sectionId}',
    };
    final palette = CoursePalette.comparison(context, [...a.selectedSections, ...b.selectedSections]);
    Widget week(Timetable t) => Expanded(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text(
              _nameOf(t),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          Expanded(
            child: TimetableWidget(
              timetableSlots: _timetableService.generateTimetableSlots(
                t.selectedSections,
                t.availableCourses,
                campus: t.campus,
              ),
              size: TimetableSize.fit,
              readOnly: true,
              comparisonPalette: palette,
              fadedSections: same,
            ),
          ),
        ],
      ),
    );
    return Column(
      children: [
        Text(
          'Classes that are the same in both are faded',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Row(
            children: [week(a), const VerticalDivider(width: 1), week(b)],
          ),
        ),
      ],
    );
  }

  Widget _body() {
    final (a, b) = (_first, _second);
    if (_loadFailed) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load your timetables",
        subtitle: 'Check your connection, then try again.',
        actionLabel: 'Try again',
        actionIcon: Icons.refresh_rounded,
        onAction: () {
          setState(() {
            _isLoading = true;
            _loadFailed = false;
          });
          _load();
        },
      );
    }
    if (_all.length < 2) {
      return const EmptyStateWidget(
        icon: Icons.compare_arrows_rounded,
        title: 'You need two timetables to compare',
        subtitle: 'Make another one, or duplicate this one and change it.',
      );
    }
    if (a == null || b == null || a.id == b.id) {
      return EmptyStateWidget(
        icon: Icons.compare_arrows_rounded,
        title:
            a != null && a.id == b?.id
                ? 'That is the same timetable twice'
                : 'Pick two timetables',
        subtitle: 'Choose a different one above to see what changes.',
      );
    }
    // Two weeks don't fit side by side on a phone.
    if (ResponsiveService.isMobile(context)) return _differences(a, b);
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const AppTabBar(
            tabs: [Tab(text: 'What differs'), Tab(text: 'Both weeks')],
          ),
          Expanded(
            child: TabBarView(children: [_differences(a, b), _weeks(a, b)]),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.compare_arrows_rounded,
          title: 'Compare Timetables',
          subtitle: 'See what changes between two plans',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.timetableComparison),
        ],
      ),
      body:
          _isLoading
              ? const TimetableListSkeleton()
              : Column(
                children: [
                  if (_all.length > 1) _pickers(),
                  Expanded(child: _body()),
                ],
              ),
    );
  }
}

/// One course and kind of class, as each timetable has it.
class SectionDifference {
  const SectionDifference({
    required this.courseCode,
    required this.title,
    required this.type,
    this.first,
    this.second,
  });

  final String courseCode;
  final String title;
  final SectionType type;
  final SelectedSection? first;
  final SelectedSection? second;

  bool get isSame => first != null && first?.sectionId == second?.sectionId;
}

/// Pairs up two timetables' sections, in the order the first one lists them.
@visibleForTesting
List<SectionDifference> compareSections(Timetable a, Timetable b) {
  Map<(String, SectionType), SelectedSection> index(Timetable t) => {
    for (final s in t.selectedSections) (s.courseCode, s.section.type): s,
  };
  String title(String code) =>
      [...a.availableCourses, ...b.availableCourses]
          .where((c) => c.courseCode == code)
          .firstOrNull
          ?.courseTitle ??
      '';

  final (first, second) = (index(a), index(b));
  return [
    for (final key in {...first.keys, ...second.keys})
      SectionDifference(
        courseCode: key.$1,
        title: title(key.$1),
        type: key.$2,
        first: first[key],
        second: second[key],
      ),
  ];
}

/// The two weeks in numbers. Rows that differ are bold; neither is "better".
class _WeekFacts extends StatelessWidget {
  const _WeekFacts({
    required this.names,
    required this.a,
    required this.b,
    required this.palette,
    required this.hasChanges,
  });

  final bool hasChanges;

  final CoursePalette palette;

  final (String, String) names;
  final Timetable a;
  final Timetable b;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final first = WeekComparison(a), second = WeekComparison(b);
    final (x, y) = (first.stats, second.stats);
    final leftRigid = first.withoutBackup, rightRigid = second.withoutBackup;
    // An empty week has no gaps or early starts, which is no advantage.
    final comparable = a.selectedSections.isNotEmpty && b.selectedSections.isNotEmpty;
    final (leftClashes, rightClashes) = (first.clashes, second.clashes);
    String count(Timetable t, int? n) =>
        n?.toString() ?? (t.selectedSections.isEmpty ? '—' : 'Unknown');
    final gaps = x.totalGapHours - y.totalGapHours;
    final early = x.earlyStartDays.length - y.earlyStartDays.length;
    final advantages = <String>[];
    for (final (name, sign) in [(names.$1, 1), (names.$2, -1)]) {
      final reasons = [
        if ((sign > 0 ? leftClashes : rightClashes) == 0 && leftClashes != rightClashes) 'no clashes',
        if (gaps * sign < 0) '${gaps.abs()} fewer gap hour${gaps.abs() == 1 ? "" : "s"}',
        if (early * sign < 0) '${early.abs()} fewer 8 AM start${early.abs() == 1 ? "" : "s"}',
        if (leftRigid != null && rightRigid != null && (leftRigid - rightRigid) * sign < 0)
          'fewer sections without a backup',
      ];
      if (comparable && reasons.isNotEmpty) advantages.add('$name has ${reasons.join(" and ")}.');
    }
    String number(double v) =>
        v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
    String days(List<DayOfWeek> days) =>
        days.isEmpty
            ? 'None'
            : days.map((d) => DayConstants.shortLabels[d.index]).join(', ');
    String hours(int n) => n == 0 ? 'None' : '$n ${n == 1 ? 'hour' : 'hours'}';

    final facts = <(String, String Function(TimetableStats))>[
      ('Course load', (s) => '${number(s.totalCredits)} ${s.creditBasis.label}'),
      ('In class each week', (s) => hours(s.totalHoursPerWeek)),
      ('Free days', (s) => days(s.freeDays)),
      ('8 AM starts', (s) => days(s.earlyStartDays)),
      ('Gaps between classes', (s) => hours(s.totalGapHours)),
      ('Longest stretch', (s) => hours(s.longestStreakHours)),
      (
        'Longest day',
        (s) =>
            s.busiestDayHours == 0
                ? 'None'
                : '${DayConstants.shortLabels[s.busiestDay.index]}, '
                    '${hours(s.busiestDayHours)}',
      ),
    ];

    TableRow row(String label, String left, String right, {bool head = false}) {
      final style = theme.textTheme.bodyMedium?.copyWith(
        fontWeight: head || left != right ? FontWeight.w700 : null,
        color:
            head || left != right ? null : theme.colorScheme.onSurfaceVariant,
      );
      Widget cell(String text, TextStyle? style) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
        child: Text(text, style: style),
      );
      return TableRow(
        decoration:
            head
                ? null
                : BoxDecoration(
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                ),
        children: [
          cell(
            label,
            theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          cell(left, style),
          cell(right, style),
        ],
      );
    }

    // The weeks themselves first: the shapes differ before any number does.
    final prints = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, t, name) in [('A', a, names.$1), ('B', b, names.$2)])
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Column(
                children: [
                  Text(label, style: theme.textTheme.titleSmall),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: WeekPrint(
                      sections: t.selectedSections,
                      comparisonPalette: palette,
                      compareWith: identical(t, a) ? b.selectedSections : a.selectedSections,
                      tile: const Size(15, 10),
                      dayLetters: true,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(name, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ),
      ],
    );

    return TabulrSurface(
      padding: const EdgeInsets.all(8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (advantages.isNotEmpty) Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(advantages.join(' '), style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.primary, fontWeight: FontWeight.w600)),
        ),
        prints,
        if (leftClashes > 0 || rightClashes > 0)
          Table(children: [
            row('', 'A', 'B', head: true),
            row('Clashes', '${leftClashes == 0 ? 'None' : leftClashes}', '${rightClashes == 0 ? 'None' : rightClashes}'),
          ]),
        if (hasChanges)
          Text('Colour marks changes. Grey classes stay put. Stripes show hours free in only one week.',
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ])),
        ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 8),
          childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
          title: const Text('All week stats'),
          children: [
            Table(children: [
              row('', 'A', 'B', head: true),
              if (leftClashes == 0 && rightClashes == 0) row('Clashes', 'None', 'None'),
              for (final (label, of) in facts) row(label, of(x), of(y)),
              row('Latest finish', first.latestFinish, second.latestFinish),
              row('Close exam pairs', count(a, first.closeExamPairs), count(b, second.closeExamPairs)),
              row('No direct backup', count(a, leftRigid), count(b, rightRigid)),
            ]),
            const Divider(),
            Text('Close exams fall on the same or consecutive days. Backups fit without moving another section. Seat availability is unknown.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          ],
        ),
      ]),
    );
  }
}

class _DifferenceCard extends StatelessWidget {
  const _DifferenceCard(this.row, {required this.names, required this.palette});

  final SectionDifference row;
  final (String, String) names;
  final CoursePalette palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final kind = switch (row.type) {
      SectionType.L => 'Lecture',
      SectionType.T => 'Tutorial',
      SectionType.P => 'Lab',
    };

    Widget side(String name, SelectedSection? s) {
      final time =
          s == null
              ? ''
              : TimeSlotInfo.compactSchedule(s.section.schedule, longDays: true);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: quiet, maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          if (s == null)
            Text('Not in this one', style: theme.textTheme.bodyMedium)
          else ...[
            Text(
              s.sectionId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              time.isEmpty ? 'No class times' : time,
              style: theme.textTheme.bodyMedium,
            ),
            if (s.section.instructor.isNotEmpty)
              Text(s.section.instructor, style: quiet),
          ],
        ],
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TabulrSurface(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                text: row.courseCode,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: palette.colorFor(row.courseCode),
                ),
                children: [
                  TextSpan(
                    text: '  $kind',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (row.title.isNotEmpty) Text(row.title, style: quiet),
            const SizedBox(height: 12),
            if (row.isSame)
              side('Both', row.first)
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: side('A · ${names.$1}', row.first)),
                  const SizedBox(width: 16),
                  Expanded(child: side('B · ${names.$2}', row.second)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

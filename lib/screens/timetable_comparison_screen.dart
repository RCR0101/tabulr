import 'dart:math' show min;

import '../services/core/week_comparison.dart';
import 'package:flutter/material.dart';
import '../services/ui/secure_logger.dart';
import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_button_styles.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_tab_bar.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/timetable/course_palette.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/week_print.dart';

class TimetableComparisonScreen extends StatefulWidget {
  /// The most weeks that stay readable side by side.
  static const most = 4;

  /// Compared as they are, up to [most], instead of picking from the saved
  /// timetables.
  final List<Timetable>? presetTimetables;

  /// Offers a Select button under each of [presetTimetables].
  final ValueChanged<int>? onSelect;

  const TimetableComparisonScreen({
    super.key,
    this.presetTimetables,
    this.onSelect,
  });

  @override
  State<TimetableComparisonScreen> createState() =>
      _TimetableComparisonScreenState();
}

class _TimetableComparisonScreenState extends State<TimetableComparisonScreen> {
  final TimetableService _timetableService = TimetableService();

  List<Timetable> _all = [];
  List<Timetable> _picked = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _showSame = false;

  @override
  void initState() {
    super.initState();
    final preset = widget.presetTimetables;
    if (preset != null && preset.isNotEmpty) {
      _all = preset;
      _picked = preset.take(TimetableComparisonScreen.most).toList();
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
    _picked = best.take(2).toList();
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

  bool get _preset => widget.presetTimetables != null;

  /// What a column is headed with. Saved plans can have long names, so those go
  /// by the letter on their dropdown.
  List<String> get _heads => [
    for (final (i, t) in _picked.indexed)
      _preset ? _nameOf(t) : String.fromCharCode(65 + i),
  ];

  Widget _picker(int i) {
    final value = _picked[i];
    return Row(
      children: [
        Expanded(
          child: AppDropdown<Timetable>(
            value: value,
            decoration: AppDesign.inputDecoration(
              context,
              label: _heads[i],
              hint: 'Pick a timetable',
            ),
            items: [
              for (final t in _all)
                if (t == value || !_picked.contains(t))
                  DropdownMenuItem(
                    value: t,
                    child: Text(_nameOf(t), overflow: TextOverflow.ellipsis),
                  ),
            ],
            onChanged: (t) {
              if (t != null) setState(() => _picked[i] = t);
            },
          ),
        ),
        if (_picked.length > 2)
          AppRemoveButton(
            tooltip: 'Remove ${_nameOf(value)}',
            onPressed: () => setState(() => _picked.removeAt(i)),
          ),
      ],
    );
  }

  Widget _pickers() => Center(
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _width),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          children: [
            // Two to a line on a phone, where four names would be cut short.
            for (final row in _inRows(_picked.length))
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  spacing: 12,
                  children: [for (final i in row) Expanded(child: _picker(i))],
                ),
              ),
            Row(
              children: [
                if (_picked.length < TimetableComparisonScreen.most &&
                    _all.length > _picked.length)
                  TextButton.icon(
                    onPressed:
                        () => setState(
                          () => _picked.add(
                            _all.firstWhere((t) => !_picked.contains(t)),
                          ),
                        ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add another'),
                  ),
                if (_picked.length == 2)
                  TextButton.icon(
                    icon: const Icon(Icons.swap_horiz_rounded),
                    label: const Text('Swap sides'),
                    onPressed:
                        () => setState(
                          () => _picked = _picked.reversed.toList(),
                        ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  static const _width = 1100.0;

  List<List<int>> _inRows(int n) {
    final across = ResponsiveService.isMobile(context) ? 2 : n;
    return [
      for (var i = 0; i < n; i += across)
        [for (var j = i; j < i + across && j < n; j++) j],
    ];
  }

  Widget _differences() {
    final theme = Theme.of(context);
    final rows = compareSections(_picked);
    final changed = rows.where((r) => !r.isSame).toList();
    final same = rows.where((r) => r.isSame).toList();
    final names = [
      for (final (i, t) in _picked.indexed)
        _preset ? _nameOf(t) : '${_heads[i]} · ${_nameOf(t)}',
    ];
    final palette = CoursePalette.comparison(context, [
      for (final t in _picked) ...t.selectedSections,
    ]);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _width),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _WeekFacts(
                heads: _heads,
                names: _preset ? null : [for (final t in _picked) _nameOf(t)],
                weeks: _picked,
                palette: palette,
                hasChanges: changed.isNotEmpty,
                onSelect: widget.onSelect,
              ),
              const SizedBox(height: 24),
              Text(
                changed.isEmpty
                    ? '${_picked.length == 2 ? 'Both' : 'All'} have the same sections'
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

  Widget _weeks() {
    final same = {
      for (final r in compareSections(_picked))
        if (r.isSame) '${r.courseCode}-${r.picks.first!.sectionId}',
    };
    final palette = CoursePalette.comparison(context, [
      for (final t in _picked) ...t.selectedSections,
    ]);
    final slots = [
      for (final t in _picked)
        _timetableService.generateTimetableSlots(
          t.selectedSections,
          t.availableCourses,
          campus: t.campus,
        ),
    ];
    Widget week(int i, Timetable t) => Expanded(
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
              timetableSlots: slots[i],
              // The same hours in every week, so they line up.
              roomFor: slots.expand((s) => s).toList(),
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
          'Classes that are the same in ${_picked.length == 2 ? 'both' : 'all'} are faded',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        Expanded(
          child: Row(
            children: [
              for (final (i, t) in _picked.indexed) ...[
                if (i > 0) const VerticalDivider(width: 1),
                week(i, t),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _body() {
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
    // Whole weeks don't fit side by side on a phone.
    if (ResponsiveService.isMobile(context)) return _differences();
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          AppTabBar(
            tabs: [
              const Tab(text: 'What differs'),
              Tab(text: _picked.length == 2 ? 'Both weeks' : 'All weeks'),
            ],
          ),
          Expanded(child: TabBarView(children: [_differences(), _weeks()])),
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
          subtitle: 'See what changes between your plans',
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
                  if (_all.length > 1 && !_preset) _pickers(),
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
    required this.picks,
  });

  final String courseCode;
  final String title;
  final SectionType type;

  /// One per timetable, null where it doesn't have this class.
  final List<SelectedSection?> picks;

  bool get isSame => {for (final p in picks) p?.sectionId}.length == 1;
}

/// Lines up the timetables' sections, in the order the first one lists them.
@visibleForTesting
List<SectionDifference> compareSections(List<Timetable> weeks) {
  final titles = {
    for (final t in weeks.reversed)
      for (final c in t.availableCourses) c.courseCode: c.courseTitle,
  };
  final byClass = [
    for (final t in weeks)
      {for (final s in t.selectedSections) (s.courseCode, s.section.type): s},
  ];
  return [
    for (final key in {for (final week in byClass) ...week.keys})
      SectionDifference(
        courseCode: key.$1,
        title: titles[key.$1] ?? '',
        type: key.$2,
        picks: [for (final week in byClass) week[key]],
      ),
  ];
}

/// The weeks in numbers. Rows that differ are bold; neither is "better".
class _WeekFacts extends StatelessWidget {
  const _WeekFacts({
    required this.heads,
    required this.names,
    required this.weeks,
    required this.palette,
    required this.hasChanges,
    this.onSelect,
  });

  final List<String> heads;

  /// Under each week, where [heads] are only letters.
  final List<String>? names;
  final List<Timetable> weeks;
  final CoursePalette palette;
  final bool hasChanges;
  final ValueChanged<int>? onSelect;

  /// What each of two weeks has over the other. With more, the table says it.
  List<String> _advantages(List<WeekComparison> facts) {
    // An empty week has no gaps or early starts, which is no advantage.
    if (weeks.length != 2 || weeks.any((t) => t.selectedSections.isEmpty)) {
      return const [];
    }
    final out = <String>[];
    for (final i in [0, 1]) {
      final (mine, other) = (facts[i], facts[1 - i]);
      final gaps = other.stats.totalGapHours - mine.stats.totalGapHours;
      final early =
          other.stats.earlyStartDays.length - mine.stats.earlyStartDays.length;
      final (rigid, otherRigid) = (mine.withoutBackup, other.withoutBackup);
      final reasons = [
        if (mine.clashes == 0 && other.clashes > 0) 'no clashes',
        if (gaps > 0) '$gaps fewer gap hour${gaps == 1 ? '' : 's'}',
        if (early > 0) '$early fewer 8 AM start${early == 1 ? '' : 's'}',
        if (rigid != null && otherRigid != null && rigid < otherRigid)
          'fewer sections without a backup',
      ];
      if (reasons.isNotEmpty) {
        out.add('${names?[i] ?? heads[i]} has ${reasons.join(' and ')}.');
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final stats = [for (final t in weeks) WeekComparison(t)];
    final many = weeks.length > 2;
    final advantages = _advantages(stats);
    final shared = {
      for (final r in compareSections(weeks))
        if (r.isSame) r.picks.first!,
    }.toList();

    String number(double v) =>
        v % 1 == 0 ? '${v.toInt()}' : v.toStringAsFixed(1);
    String days(List<DayOfWeek> days) =>
        days.isEmpty
            ? 'None'
            : days.map((d) => DayConstants.shortLabels[d.index]).join(', ');
    String hours(int n) => n == 0 ? 'None' : '$n ${n == 1 ? 'hour' : 'hours'}';
    String count(WeekComparison f, int? n) =>
        n?.toString() ??
        (f.week.selectedSections.isEmpty ? '—' : 'Unknown');

    // Four columns and a label don't fit across a phone, so the label goes
    // above.
    final phone = many && ResponsiveService.isMobile(context);
    // "Option 1" shrinks a little rather than break; a plan's own name can wrap.
    Widget short(Widget child) =>
        phone && heads.every((h) => h.length < 12)
            ? FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: child,
            )
            : child;
    Widget row(String label, List<String> values, {bool head = false}) {
      final above = phone && values.length > 1;
      final differs = values.toSet().length > 1;
      final style = theme.textTheme.bodyMedium?.copyWith(
        fontWeight: head || differs ? FontWeight.w700 : null,
        color: head || differs ? null : quiet,
      );
      final name = Text(
        label,
        style: (above ? theme.textTheme.bodySmall : theme.textTheme.bodyMedium)
            ?.copyWith(color: quiet),
      );
      return DecoratedBox(
        decoration: BoxDecoration(
          border:
              head
                  ? null
                  : Border(
                    top: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              if (above && label.isNotEmpty) name,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  if (!above) Expanded(child: name),
                  for (final value in values)
                    Expanded(
                      child:
                          head
                              ? short(Text(value, style: style))
                              : Text(value, style: style),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final facts = <(String, String Function(WeekComparison))>[
      ('Clashes', (f) => f.clashes == 0 ? 'None' : '${f.clashes}'),
      ('Free days', (f) => days(f.stats.freeDays)),
      ('8 AM starts', (f) => days(f.stats.earlyStartDays)),
      ('Latest finish', (f) => f.latestFinish),
      ('Gaps between classes', (f) => hours(f.stats.totalGapHours)),
      (
        'Longest day',
        (f) =>
            f.stats.busiestDayHours == 0
                ? 'None'
                : '${DayConstants.shortLabels[f.stats.busiestDay.index]}, '
                    '${hours(f.stats.busiestDayHours)}',
      ),
      ('Longest stretch', (f) => hours(f.stats.longestStreakHours)),
      ('In class each week', (f) => hours(f.stats.totalHoursPerWeek)),
      (
        'Course load',
        (f) => '${number(f.stats.totalCredits)} ${f.stats.creditBasis.label}',
      ),
      ('Exams close together', (f) => count(f, f.closeExamPairs)),
      ('Classes with no backup', (f) => count(f, f.withoutBackup)),
    ];
    final values = {
      for (final (label, of) in facts) label: [for (final w in stats) of(w)],
    };
    bool differs(String label) => values[label]!.toSet().length > 1;
    // Two weeks have a sentence above that sums them up, and the changed classes
    // matter more than numbers. With more, the numbers are how to choose.
    final open = [
      for (final label in values.keys)
        if (differs(label) && (many || label == 'Clashes'))
          row(label, values[label]!),
    ];
    final folded = [
      if (!many) row('', heads, head: true),
      for (final wanted in [true, false])
        for (final label in values.keys)
          if (differs(label) == wanted && !(wanted && (many || label == 'Clashes')))
            row(label, many ? [values[label]!.first] : values[label]!),
    ];

    // Beside the rows it explains, wherever those ended up.
    final note = Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Text(
        'Exams are close when they fall on the same day or the next. A backup is another section that fits without moving anything else; seats aren\'t checked.',
        style: theme.textTheme.bodySmall?.copyWith(color: quiet),
      ),
    );
    final noteOpen =
        many &&
        (differs('Exams close together') || differs('Classes with no backup'));

    // The weeks themselves first: the shapes differ before any number does.
    final prints = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, t) in weeks.indexed)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
              child: Column(
                children: [
                  short(
                    Text(
                      heads[i],
                      textAlign: TextAlign.center,
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: WeekPrint(
                      sections: t.selectedSections,
                      comparisonPalette: palette,
                      // Against the other week, or what every week shares.
                      compareWith:
                          many ? shared : weeks[1 - i].selectedSections,
                      tile: const Size(19, 12),
                      dayLetters: true,
                    ),
                  ),
                  if (names case final names?) ...[
                    const SizedBox(height: 6),
                    Text(
                      names[i],
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (onSelect case final select?) ...[
                    const SizedBox(height: 8),
                    FittedBox(fit: BoxFit.scaleDown, child: FilledButton.tonal(
                      style: AppButtonStyles.compact.copyWith(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                      onPressed: () => select(i),
                      child: const Text('Select', softWrap: false),
                    )),
                  ],
                ],
              ),
            ),
          ),
      ],
    );

    return TabulrSurface(
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (advantages.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      advantages.join(' '),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                prints,
                if (hasChanges)
                  Text(
                    many
                        ? 'Colour marks changes. Grey classes are the same in all.'
                        : 'Colour marks changes. Grey classes stay put. Stripes show hours free in only one week.',
                    style: theme.textTheme.bodySmall?.copyWith(color: quiet),
                  ),
                if (open.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  row('', heads, head: true),
                  ...open,
                  if (noteOpen) note,
                ],
              ],
            ),
          ),
          if (folded.isNotEmpty)
            ExpansionTile(
              shape: const Border(),
              tilePadding: const EdgeInsets.symmetric(horizontal: 12),
              childrenPadding: const EdgeInsets.symmetric(horizontal: 8),
              title: Text(
                many ? 'Same in all (${folded.length})' : 'All week stats',
              ),
              children: [...folded, if (!noteOpen) note],
            ),
        ],
      ),
    );
  }
}

class _DifferenceCard extends StatelessWidget {
  const _DifferenceCard(this.row, {required this.names, required this.palette});

  final SectionDifference row;
  final List<String> names;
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
          Text(name, style: quiet, maxLines: 2, overflow: TextOverflow.ellipsis),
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

    // Weeks with the same section share a side, so nothing is listed twice.
    final sides = <String?, (List<String>, SelectedSection?)>{};
    for (final (i, pick) in row.picks.indexed) {
      (sides[pick?.sectionId] ??= ([], pick)).$1.add(names[i]);
    }
    final all = sides.values.toList();
    final across =
        ResponsiveService.isMobile(context) ? 2 : all.length;
    final lines = [
      for (var i = 0; i < all.length; i += across)
        all.sublist(i, min(i + across, all.length)),
    ];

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
              side(names.length == 2 ? 'Both' : 'All', row.picks.first)
            else
              for (final line in lines)
                Padding(
                  padding: EdgeInsets.only(top: line == lines.first ? 0 : 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 16,
                    children: [
                      for (final (who, pick) in line)
                        Expanded(child: side(who.join(', '), pick)),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

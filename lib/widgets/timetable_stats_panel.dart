import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../models/timetable_stats.dart';
import '../services/core/week_options.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import 'common/app_tab_bar.dart';
import 'timetable/course_palette.dart';
import 'common/app_button.dart';
import 'exam_spread.dart';
import 'week_strips.dart';

/// Opens the stats: a sheet on a phone, a dialog elsewhere. [timetable] is read
/// again whenever [revision] fires.
Future<void> showTimetableStats(
  BuildContext context, {
  required Timetable? Function() timetable,
  Listenable? revision,
  bool canSwitch = true,
  void Function(String courseCode, String sectionId)? onSwitch,
  VoidCallback? onUndo,
  VoidCallback? onReplaceCourse,
  VoidCallback? onOpen,
}) {
  Widget body(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: ListenableBuilder(
      listenable: revision ?? const AlwaysStoppedAnimation(0),
      builder: (context, _) {
        final tt = timetable();
        if (tt == null) return const SizedBox.shrink();
        void leaveFor(VoidCallback go) {
          Navigator.pop(context);
          go();
        }

        return TimetableStatsPanel(
          timetable: tt,
          canSwitch: canSwitch,
          onSwitch: onSwitch,
          onUndo: onUndo,
          onReplaceCourse:
              onReplaceCourse == null ? null : () => leaveFor(onReplaceCourse),
          onOpen: onOpen == null ? null : () => leaveFor(onOpen),
        );
      },
    ),
  );

  Widget title(BuildContext context) => Text(
    'Timetable stats',
    style: Theme.of(context).textTheme.titleLarge,
  );

  if (ResponsiveService.isMobile(context)) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder:
          (context) => FractionallySizedBox(
            heightFactor: 0.92,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: title(context),
                ),
                Expanded(child: body(context)),
              ],
            ),
          ),
    );
  }
  return showDialog<void>(
    context: context,
    builder:
        (context) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960, maxHeight: 720),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 8, 8),
                  child: Row(
                    children: [
                      Expanded(child: title(context)),
                      IconButton(
                        icon: const Icon(Icons.close),
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                      ),
                    ],
                  ),
                ),
                Expanded(child: body(context)),
              ],
            ),
          ),
        ),
  );
}

/// The week, the other sections that would fit it, and how far apart the exams
/// are. Never says which week is better: students pick what matters, and that
/// ranks the options.
class TimetableStatsPanel extends StatefulWidget {
  const TimetableStatsPanel({
    super.key,
    required this.timetable,
    this.canSwitch = true,
    this.onSwitch,
    this.onUndo,
    this.onReplaceCourse,
    this.onOpen,
  });

  final Timetable timetable;

  /// False for a past semester, whose sections are no longer on offer.
  final bool canSwitch;

  /// Null where the timetable is only being looked at; [onOpen] then leads to
  /// where it can be changed.
  final void Function(String courseCode, String sectionId)? onSwitch;
  final VoidCallback? onUndo;
  final VoidCallback? onReplaceCourse;
  final VoidCallback? onOpen;

  @override
  State<TimetableStatsPanel> createState() => _TimetableStatsPanelState();
}

class _TimetableStatsPanelState extends State<TimetableStatsPanel> {
  static const _shown = 5;
  static const _wishesKey = 'timetable_stats_wishes';

  final Set<WeekWish> _wishes = {};

  /// Classes whose other sections are unfolded, while nothing is picked.
  final Set<String> _open = {};
  bool _showAll = false;
  bool _exams = false;

  /// The option drawn on the week, as "code section".
  String? _previewed;

  /// Whether it was tapped. A mouse only points, and rows growing under it
  /// would jump about.
  bool _tapped = false;
  String? _done;

  static String _keyOf(WeekOption o) =>
      '${o.course.courseCode} ${o.to.sectionId}';

  /// One column, so the week and the options are never on screen together.
  static bool _narrow(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 720;

  static String _kind(WeekOption o) => switch (o.from.type) {
    SectionType.L => 'lecture',
    SectionType.T => 'tutorial',
    SectionType.P => 'lab',
  };

  @override
  void initState() {
    super.initState();
    _loadWishes();
  }

  Future<void> _loadWishes() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getStringList(_wishesKey) ?? const [];
      if (!mounted || saved.isEmpty || _wishes.isNotEmpty) return;
      setState(
        () => _wishes.addAll(
          WeekWish.values.where((w) => saved.contains(w.name)),
        ),
      );
    } catch (_) {
      // Only a convenience: without storage they pick again.
    }
  }

  Future<void> _wish(WeekWish wish, bool on) async {
    setState(() {
      _previewed = null;
      _showAll = false;
      if (on) {
        _wishes
          ..remove(wish.opposite)
          ..add(wish);
      } else {
        _wishes.remove(wish);
      }
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_wishesKey, [for (final w in _wishes) w.name]);
    } catch (_) {
      // As above.
    }
  }

  void _switch(WeekOption option) {
    widget.onSwitch!(option.course.courseCode, option.to.sectionId);
    // The editor can still refuse it, and says why itself.
    final taken = widget.timetable.selectedSections.any(
      (s) =>
          s.courseCode == option.course.courseCode &&
          s.sectionId == option.to.sectionId,
    );
    setState(() {
      _previewed = null;
      _done =
          taken
              ? '${option.course.courseCode} is now in ${option.to.sectionId}'
              : null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final tt = widget.timetable;
    final stats = TimetableStats.fromTimetable(tt);
    final week = WeekShape.of(tt.selectedSections.map((s) => s.section));
    final options =
        widget.canSwitch
            ? WeekOptions.find(tt.selectedSections, tt.availableCourses)
            : const <WeekOption>[];
    final matching =
        _wishes.isEmpty ? options : WeekOptions.matching(options, _wishes);
    final preview =
        matching.where((o) => _keyOf(o) == _previewed).firstOrNull;
    final shape =
        preview == null
            ? week
            : WeekShape.of([
              for (final s in tt.selectedSections)
                s.courseCode == preview.course.courseCode &&
                        s.sectionId == preview.from.sectionId
                    ? preview.to
                    : s.section,
            ]);

    final weekView = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _load(context, stats, week),
        const SizedBox(height: 20),
        WeekStrips(week: shape, moving: preview?.from, to: preview?.to),
        const SizedBox(height: 20),
        Text(
          _summary(shape),
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
        ),
      ],
    );
    final others =
        widget.canSwitch && week.classHours > 0
            ? _others(context, options, matching, quiet, preview == null ? null : shape)
            : null;

    final open =
        options.isNotEmpty && widget.onSwitch == null && widget.onOpen != null
            ? Padding(
              padding: const EdgeInsets.only(top: 24),
              child: AppButton(
                label: 'Open timetable to make changes',
                onTap: widget.onOpen,
              ),
            )
            : null;

    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 720;
        // The guide shows the panel inside its own scrolling page.
        final scrolls = box.hasBoundedHeight;
        Widget scroll(Widget child) =>
            scrolls
                ? SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: child,
                )
                : child;

        final Widget content;
        if (_exams) {
          content = scroll(_examView(context, stats, quiet, wide));
        } else if (wide && others != null) {
          // The week stays put, so an option far down can still be seen on it.
          content = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                flex: 6,
                child: scroll(
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [weekView, if (open != null) open],
                  ),
                ),
              ),
              const SizedBox(width: 40),
              Expanded(flex: 5, child: scroll(others)),
            ],
          );
        } else {
          content = scroll(
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                weekView,
                if (others != null) ...[const SizedBox(height: 32), others],
                if (open != null) open,
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: scrolls ? MainAxisSize.max : MainAxisSize.min,
          children: [
            DefaultTabController(
              length: 2,
              child: AppTabBar(
                padding: EdgeInsets.zero,
                onTap:
                    (i) => setState(() {
                      _exams = i == 1;
                      _previewed = null;
                    }),
                tabs: [
                  const Tab(text: 'Week'),
                  Tab(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (stats.hasExamClusters) ...[
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 18,
                            color: theme.colorScheme.error,
                            semanticLabel: 'Exams close together',
                          ),
                          const SizedBox(width: 6),
                        ],
                        const Text('Exams'),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (scrolls) Expanded(child: content) else content,
          ],
        );
      },
    );
  }

  Widget _others(
    BuildContext context,
    List<WeekOption> options,
    List<WeekOption> matching,
    TextStyle? quiet,
    WeekShape? previewed,
  ) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Other ways your week could look',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        if (_done case final done?) _doneBar(context, done),
        if (options.isEmpty)
          Text(
            'None of your classes has another section that fits this week.',
            style: quiet,
          )
        else ...[
          Text(
            _narrow(context)
                ? 'Pick what matters to you, then tap an option to see that week'
                : 'Pick what matters to you',
            style: quiet,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8, // rows are already spaced by the chips' tap area
            children: [
              for (final wish in WeekWish.values)
                FilterChip(
                  label: Text(wish.label),
                  selected: _wishes.contains(wish),
                  onSelected: (on) => _wish(wish, on),
                ),
            ],
          ),
          const SizedBox(height: 20),
          if (_wishes.isEmpty)
            ..._byClass(context, options, previewed)
          else if (matching.isEmpty)
            Text(
              'No other section that fits would give you that.',
              style: quiet,
            )
          else ...[
            for (final option in _showAll ? matching : matching.take(_shown))
              _optionRow(context, option, previewed),
            if (!_showAll && matching.length > _shown)
              TextButton(
                onPressed: () => setState(() => _showAll = true),
                child: Text('Show all ${matching.length}'),
              ),
          ],
          const SizedBox(height: 12),
          Text(
            'Tabulr can\'t see how many seats are left, so check before you '
            'register.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  Widget _examView(
    BuildContext context,
    TimetableStats stats,
    TextStyle? quiet,
    bool wide,
  ) => Column(
    children: [
      ExamSpread(
        exams: stats.allExams,
        clusters: stats.examClusters,
        campus: widget.timetable.campus.code,
        sideBySide: wide,
        palette: CoursePalette.forSections(
          context,
          widget.timetable.selectedSections,
        ),
      ),
      if (stats.hasExamClusters && widget.onReplaceCourse != null) ...[
        const SizedBox(height: 24),
        Text(
          'Exam dates are the same for every section, so only a different '
          'course spreads them out.',
          textAlign: TextAlign.center,
          style: quiet,
        ),
        const SizedBox(height: 12),
        AppButton(
          label: 'Replace a course',
          variant: AppButtonVariant.secondary,
          compact: true,
          onTap: widget.onReplaceCourse,
        ),
      ],
    ],
  );

  Widget _load(BuildContext context, TimetableStats stats, WeekShape week) {
    final theme = Theme.of(context);
    String whole(double c) =>
        c == c.roundToDouble() ? '${c.toInt()}' : c.toStringAsFixed(1);
    final load =
        '${whole(stats.totalCredits)} of ${whole(stats.creditCap)} '
        '${stats.creditBasis.label}';
    final n = week.classHours;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: stats.isOverCreditCap ? '$load, over the limit' : load,
            style:
                stats.isOverCreditCap
                    ? TextStyle(color: theme.colorScheme.error)
                    : null,
          ),
          TextSpan(text: '  ·  $n ${n == 1 ? 'hour' : 'hours'} in class'),
        ],
      ),
      style: theme.textTheme.titleSmall,
    );
  }

  static String _summary(WeekShape week) {
    if (week.classHours == 0) return 'No class times on this timetable yet.';
    String count(int n, String one, String many) => '$n ${n == 1 ? one : many}';
    final early = week.earlyDays.length;
    return [
      early == 0
          ? 'No 8 AM classes'
          : '8 AM start on ${count(early, 'day', 'days')}',
      week.gapHours == 0
          ? 'no gaps'
          : '${count(week.gapHours, 'hour', 'hours')} of gaps',
      if (week.longestRun > 1) 'up to ${week.longestRun} hours in a row',
    ].join(', ');
  }

  Widget _doneBar(BuildContext context, String done) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(
          Icons.check_circle_outline,
          size: 18,
          color: AppDesign.success(context),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(done)),
        if (widget.onUndo != null)
          TextButton(
            onPressed: () {
              setState(() => _done = null);
              widget.onUndo!();
            },
            child: const Text('Undo'),
          ),
      ],
    ),
  );

  /// With nothing picked: each class in timetable order, unranked.
  List<Widget> _byClass(
    BuildContext context,
    List<WeekOption> options,
    WeekShape? previewed,
  ) {
    final theme = Theme.of(context);
    final groups = <String, List<WeekOption>>{};
    for (final o in options) {
      groups.putIfAbsent('${o.course.courseCode} ${_kind(o)}', () => []).add(o);
    }
    return [
      for (final MapEntry(key: name, value: others) in groups.entries) ...[
        InkWell(
          borderRadius: AppDesign.innerBorderRadius(context),
          onTap:
              () => setState(() {
                _previewed = null;
                if (!_open.remove(name)) _open.add(name);
              }),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: name, style: theme.textTheme.titleSmall),
                        TextSpan(
                          text:
                              '  ·  ${others.length} other '
                              '${others.length == 1 ? 'section fits' : 'sections fit'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Icon(
                  _open.contains(name)
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
              ],
            ),
          ),
        ),
        if (_open.contains(name))
          for (final option in others)
            _optionRow(context, option, previewed, grouped: true),
      ],
    ];
  }

  /// One "Label: now (was before)" line, with the label in its own column.
  Widget _change(BuildContext context, String change) {
    final theme = Theme.of(context);
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final colon = change.indexOf(': ');
    final value = colon < 0 ? change : change.substring(colon + 2);
    final was = value.lastIndexOf(' (was ');
    final text = Text.rich(
      TextSpan(
        children: [
          TextSpan(text: was < 0 ? value : value.substring(0, was)),
          if (was >= 0) TextSpan(text: value.substring(was), style: quiet),
        ],
      ),
      style: theme.textTheme.bodyMedium,
    );
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child:
          colon < 0
              ? text
              : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 88,
                    child: Text(
                      change.substring(0, colon),
                      style: theme.textTheme.bodyMedium?.merge(quiet),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: text),
                ],
              ),
    );
  }

  /// [grouped] under its class's own heading, which then isn't repeated.
  Widget _optionRow(
    BuildContext context,
    WeekOption option,
    WeekShape? previewed, {
    bool grouped = false,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final key = _keyOf(option);
    final active = _previewed == key;
    final small = theme.textTheme.bodySmall;
    String labels(Iterable<WeekWish> wishes) =>
        wishes.map((w) => w.label).join(', ');
    final towards = labels(option.towards(_wishes));
    final against = labels(option.against(_wishes));

    void preview(bool on) {
      if (on) {
        setState(() => _previewed = key);
      } else if (_previewed == key) {
        setState(() => _previewed = null);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: active ? scheme.primary.withValues(alpha: 0.08) : scheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
          side: BorderSide(
            color: active ? scheme.primary : scheme.outlineVariant,
          ),
        ),
        // Not an InkWell: Switch is the only thing to click, so a mouse gets
        // no hand cursor or ripple here. A finger cannot hover, so it taps.
        child: MouseRegion(
          onEnter: (_) {
            _tapped = false;
            preview(true);
          },
          onExit: (_) => preview(false),
          child: Focus(
            canRequestFocus: false,
            skipTraversal: true,
            onFocusChange: preview,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              supportedDevices: const {
                PointerDeviceKind.touch,
                PointerDeviceKind.stylus,
              },
              onTap: () {
                _tapped = true;
                preview(!active);
              },
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${grouped ? '' : '${option.course.courseCode} ${_kind(option)}: '}'
                                '${option.from.sectionId} to ${option.to.sectionId}',
                                style: theme.textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                TimeSlotInfo.compactSchedule(
                                  option.to.schedule,
                                  longDays: true,
                                ),
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (widget.onSwitch != null) ...[
                          const SizedBox(width: 12),
                          AppButton(
                            label: 'Switch',
                            variant: AppButtonVariant.secondary,
                            compact: true,
                            onTap: () => _switch(option),
                          ),
                        ],
                      ],
                    ),
                    // The week at the top has scrolled away by here on a phone.
                    if (active && _tapped && previewed != null && _narrow(context)) ...[
                      const SizedBox(height: 16),
                      WeekStrips(
                        week: previewed,
                        moving: option.from,
                        to: option.to,
                      ),
                      const SizedBox(height: 8),
                    ],
                    const SizedBox(height: 4),
                    for (final change in option.changes)
                      _change(context, change),
                    if (towards.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(
                          'Matches: $towards',
                          style: small?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    if (against.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Goes against: $against',
                          style: small?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

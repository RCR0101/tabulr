import 'package:flutter/material.dart';
import '../models/timetable.dart' as tt;
import '../models/timetable_constraints.dart';
import '../models/timetable_selection_link.dart';
import '../services/core/timetable_generator_controller.dart';
import '../services/core/timetable_service.dart';
import '../services/core/timetable_trimmer.dart';
import '../services/data/campus_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/carousel_pager.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/generator/constraints_panel.dart';
import '../widgets/generator/ranking_importance_panel.dart';
import '../widgets/sample_timetable_card.dart';
import '../utils/page_info_helper.dart';
import '../models/admin_todo.dart' show countOf;

/// Cuts an overloaded timetable down to ones that work, by running the
/// generator over the student's own selection.
class TrimTimetableScreen extends StatefulWidget {
  const TrimTimetableScreen({super.key, this.link});

  /// The timetable being trimmed, or null when none is open.
  final TimetableSelectionLink? link;

  @override
  State<TrimTimetableScreen> createState() => _TrimTimetableScreenState();
}

class _TrimTimetableScreenState extends State<TrimTimetableScreen> {
  TrimResult? _result;
  bool _running = true;
  String? _error;

  /// Courses the student will not give up. Empty to begin with: the point is
  /// to be shown the options first, and pin only once one of them is wrong.
  final Set<String> _pinned = {};

  /// Null means "as many as fit", which is the honest default — the student
  /// came here because they do not know the number.
  int? _keepAtMost;

  /// Holds the preferences; the generator's own controller, so both screens
  /// behave the same.
  final _prefs = TimetableGeneratorController();

  /// Whether the preferences panel is open.
  bool _tuning = false;

  final _pageController = PageController(viewportFraction: 0.92);
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _prefs.dispose();
    super.dispose();
  }

  /// The link's live selection as a timetable the trimmer can read. Rebuilt per
  /// run rather than held, so a change made behind this screen is picked up.
  tt.Timetable? get _source {
    final link = widget.link;
    if (link == null) return null;
    return tt.Timetable(
      id: 'trim',
      name: link.timetableName,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      campus: CampusService.currentCampus,
      availableCourses: link.availableCourses,
      selectedSections: List.of(link.selectedSections),
      clashWarnings: const [],
      creditBasis: link.creditBasis,
    );
  }

  Future<void> _run() async {
    final source = _source;
    if (source == null) {
      setState(() => _running = false);
      return;
    }
    setState(() {
      _running = true;
      _error = null;
    });
    try {
      final result = await TimetableTrimmer.trim(
        source,
        pinned: _pinned,
        keepAtMost: _keepAtMost,
        preferences: _prefs.buildConstraints(),
        keepSections: _tunedCount == 0,
        importance: _prefs.axisImportance,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _running = false;
        _page = 0;
      });
      if (_pageController.hasClients) _pageController.jumpToPage(0);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  int get _courseCount => _result?.considered.length ?? 0;

  /// How many knobs the student has actually moved, so the header can say
  /// whether these options reflect their preferences or the defaults.
  int get _tunedCount {
    final c = _prefs.buildConstraints();
    final d = TimetableConstraints();
    var n = _prefs.axisImportance.length;
    if (c.minimizeGaps != d.minimizeGaps) n++;
    if (c.avoidBackToBackClasses != d.avoidBackToBackClasses) n++;
    if (c.protectLunchBreak != d.protectLunchBreak) n++;
    if (c.timeOfDayPreference != d.timeOfDayPreference) n++;
    if (c.maxHoursPerDay != d.maxHoursPerDay) n++;
    if (c.earliestStartSlot != null || c.latestEndSlot != null) n++;
    if (c.freeDayPreference.isNotEmpty) n++;
    if (c.avoidTimes.isNotEmpty) n++;
    if (c.avoidLabs.isNotEmpty) n++;
    if (c.preferredMidsemSlot != null) n++;
    if (c.preferredCompreSlot != null) n++;
    return n;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.content_cut,
          title: 'Trim to fit',
          subtitle: 'Which courses to keep',
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.trimTimetable)],
      ),
      body: _tuning ? _tuningPanel() : _choices(),
    );
  }

  Widget _choices() {
    if (_courseCount == 0) return _results();
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < 660 ||
          MediaQuery.textScalerOf(context).scale(14) > 18;
      if (!compact && constraints.maxHeight >= 600) {
        return Column(children: [
          _controls(compact: false),
          Expanded(child: _results()),
        ]);
      }
      // A PageView needs a finite height. On shorter screens scroll the
      // controls away with the options to leave room for the actual week.
      return SingleChildScrollView(
        child: Column(children: [
          _controls(compact: compact),
          SizedBox(
            height: (constraints.maxHeight - 128).clamp(520.0, double.infinity).toDouble(),
            child: _results(),
          ),
        ]),
      );
    });
  }

  /// The generator's preferences, without the instructor ones, which need
  /// mandatory courses.
  Widget _tuningPanel() {
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: ListenableBuilder(
              listenable: Listenable.merge(
                  [_prefs.constraints, _prefs.importance]),
              builder: (context, _) => Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => setState(() => _tuning = false),
                      icon: const Icon(Icons.close),
                      label: const Text('Close'),
                    ),
                  ),
                  ConstraintsPanel(
                    controller: _prefs,
                    availableCourses: widget.link?.availableCourses ?? const [],
                    showInstructors: false,
                    title: 'What matters to you',
                  ),
                  const SizedBox(height: AppDesign.spacingMd),
                  RankingImportancePanel(
                    importance: _prefs.axisImportance,
                    onChanged: _prefs.setAxisImportance,
                    onReset: _prefs.clearAxisImportance,
                  ),
                ],
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  setState(() => _tuning = false);
                  _run();
                },
                icon: const Icon(Icons.check, size: 18),
                label: const Text('Apply and re-rank'),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _choosePins() async {
    final next = {..._pinned};
    final apply = await AppDialog.adaptive<bool>(
      context: context,
      title: 'Pinned courses',
      subtitle: 'Keep these courses in every option',
      content: StatefulBuilder(
        builder: (_, update) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final code in _result!.considered)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(code),
                value: next.contains(code),
                onChanged: (v) => update(() {
                  if (v == true) {
                    next.add(code);
                  } else {
                    next.remove(code);
                  }
                }),
              ),
          ],
        ),
      ),
      actions: [
        AppButton(label: 'Cancel', variant: AppButtonVariant.ghost, onTap: () => Navigator.pop(context)),
        AppButton(label: 'Apply', onTap: () => Navigator.pop(context, true)),
      ],
    );
    if (!mounted || apply != true) return;
    _pinned..clear()..addAll(next);
    await _run();
  }

  Widget _controls({required bool compact}) {
    final keep = [
      for (var n = 2; n <= 6 && n < _courseCount; n++) n,
    ];
    final actions = Wrap(
      spacing: 8,
      children: [
        TextButton.icon(
          onPressed: _running ? null : _choosePins,
          icon: const Icon(Icons.push_pin_outlined, size: 16),
          label: Text('Pinned courses · ${_pinned.length}'),
        ),
        TextButton.icon(
          onPressed: _running ? null : () => setState(() => _tuning = true),
          icon: const Icon(Icons.tune, size: 16),
          label: Text(_tunedCount == 0 ? 'Tune' : 'Tune · $_tunedCount'),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: compact
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppDropdown<int>(
                  value: _keepAtMost ?? 0,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Keep at most'),
                  items: [
                    const DropdownMenuItem(value: 0, child: Text('As many as fit')),
                    for (final n in keep) DropdownMenuItem(value: n, child: Text('$n courses')),
                  ],
                  onChanged: _running ? null : (v) {
                    _keepAtMost = v == 0 ? null : v;
                    _run();
                  },
                ),
                actions,
              ],
            )
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                  const Text('Keep at most'),
                  _keepChip(null, 'As many as fit'),
                  for (final n in keep) _keepChip(n, '$n'),
                ]),
                actions,
              ],
            ),
    );
  }

  Widget _keepChip(int? value, String label) => Padding(
        padding: const EdgeInsets.only(left: 4),
        child: ChoiceChip(
          label: Text(label, style: const TextStyle(fontSize: 11)),
          selected: _keepAtMost == value,
          onSelected: _running
              ? null
              : (_) {
                  setState(() => _keepAtMost = value);
                  _run();
                },
        ),
      );

  Widget _results() {
    if (_running) return const GenericListSkeleton(count: 4);

    final error = _error;
    if (error != null) return _explain(Icons.error_outline, error, isError: true);

    final link = widget.link;
    if (link == null) {
      return _explain(
        Icons.inbox_outlined,
        'Open this from a timetable. Add every course you want first, even ones that clash, then come back to see what fits.',
      );
    }
    if (link.selectedSections.isEmpty) {
      return _explain(
        Icons.inbox_outlined,
        'This timetable is empty. Add every course you want first, even ones that clash, then come back.',
      );
    }

    final result = _result;
    if (result == null) return const SizedBox.shrink();

    if (result.options.isEmpty) {
      // A required preference is the likeliest reason nothing came back, so
      // name it.
      if (result.unmetIntents.isNotEmpty) {
        return _explain(
          Icons.rule,
          'No combination of these courses satisfies every rule you marked as '
          'required:\n\n${result.unmetIntents.join('\n')}\n\n'
          'Relax one in Tune and try again.',
          isError: true,
        );
      }
      final impossible = result.impossible;
      return _explain(
        Icons.warning_amber,
        impossible.isNotEmpty
            ? '${impossible.first} and ${impossible.last} clash in every '
                'combination of their sections, so no timetable can keep both. '
                'Unpin one of them.'
            : _pinned.isEmpty
                ? 'None of these ${result.considered.length} courses could be '
                    'placed at all. They may have no sections in this '
                    'catalogue.'
                : 'The ${_pinned.length} pinned courses cannot sit together. '
                    'Unpin one and try again.',
        isError: true,
      );
    }

    final options = result.options;
    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (i) => setState(() => _page = i),
            itemCount: options.length,
            itemBuilder: (context, i) => _optionCard(options[i], result),
          ),
        ),
        _pager(options.length),
      ],
    );
  }

  Widget _optionCard(TrimOption option, TrimResult result) {
    final sections = TimetableTrimmer.sectionsOf(option);
    return SampleTimetableCard(
      generated: option.timetable,
      slots: TimetableService().generateTimetableSlots(
        sections,
        widget.link?.availableCourses ?? const [],
        campus: CampusService.currentCampus,
      ),
      title: 'Keeps ${option.kept.length} of ${result.considered.length}',
      // Students compare options by what each one drops.
      subtitle: option.dropped.isEmpty
          ? 'Everything fits. Nothing to give up'
          : 'Gives up ${option.dropped.length}',
      chips: option.dropped,
      chipsAreLosses: true,
      useLabel: 'Keep these',
      onUse: () => _confirm(option, sections),
    );
  }

  void _confirm(TrimOption option, List<tt.SelectedSection> sections) {
    final link = widget.link;
    AppDialog.adaptive(
      context: context,
      title: option.dropped.isEmpty ? 'Apply this timetable' : 'Drop these courses?',
      icon: Icons.content_cut,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (label, codes) in [
            ('Dropping', option.dropped),
            ('Keeping', option.kept),
            if (link != null) ('Changing section', _moves(link, sections)),
          ])
            if (codes.isNotEmpty) ...[
              Text(label, style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [for (final c in codes) Chip(label: Text(c))],
              ),
              const SizedBox(height: 16),
            ],
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Apply',
          onTap: () {
            Navigator.pop(context);
            if (link != null) _apply(link, option, sections);
          },
        ),
      ],
    );
  }

  /// Classes that change section, as "CS F211 T3 to T1".
  List<String> _moves(TimetableSelectionLink link, List<tt.SelectedSection> sections) {
    String kind(tt.SelectedSection s) => '${s.courseCode} ${s.section.type.name}';
    final now = {for (final s in link.selectedSections) kind(s): s.sectionId};
    return [
      for (final s in sections)
        if (now[kind(s)] case final from? when from != s.sectionId)
          '${s.courseCode} $from to ${s.sectionId}',
    ];
  }

  void _apply(
    TimetableSelectionLink link,
    TrimOption option,
    List<tt.SelectedSection> sections,
  ) {
    String id(tt.SelectedSection s) => '${s.courseCode}|${s.sectionId}';
    final now = {for (final s in link.selectedSections) id(s): s};
    final decided = {...option.kept, ...option.dropped};
    final week = [
      // Not part of the trim: a course with no class times stays.
      for (final s in link.selectedSections)
        if (!decided.contains(s.courseCode)) s,
      for (final s in sections) now[id(s)] ?? s,
    ];
    if (week.length == now.length && week.every((s) => now.containsKey(id(s)))) {
      ToastService.showInfo('It already fits. Nothing was changed.');
    } else {
      final moved = _moves(link, sections).length;
      final done = [
        if (option.dropped.isNotEmpty) 'Dropped ${option.dropped.join(', ')}',
        if (moved > 0) '${countOf(moved, 'class', 'classes')} moved to another section',
      ].join('. ');
      final said = link.onReplace?.call(
        week,
        done: done.isEmpty ? 'Timetable trimmed' : done,
      );
      if (said != true) return;
    }
    if (mounted) Navigator.pop(context);
  }

  Widget _pager(int count) => CarouselPager(
        page: _page,
        count: count,
        onGoTo: _goTo,
      );

  void _goTo(int page) => _pageController.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );

  Widget _explain(IconData icon, String message, {bool isError = false}) {
    final scheme = Theme.of(context).colorScheme;
    final color = isError
        ? scheme.error
        : scheme.onSurface.withValues(alpha: AppDesign.opacityMedium);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: color, height: 1.4),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/app_theme.dart';
import '../models/cdc_slot.dart';
import '../models/timetable.dart';
import '../services/data/courses_master_service.dart';
import '../services/core/semester_forecast.dart';
import '../services/core/semester_load.dart';
import '../utils/area_accent.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import 'common/app_action_row.dart';
import 'common/app_notice.dart';
import 'common/tabulr_surface.dart';
import 'timetable/course_palette.dart';

/// The plan is owned by the campus screen. Keep course colours across edits
/// while the board is open, including when moving between semesters.
class SemesterPlanBoard extends StatefulWidget {
  const SemesterPlanBoard({
    super.key,
    required this.terms,
    required this.courses,
    required this.offered,
    required this.warnings,
    required this.outstanding,
    required this.syncStatus,
    required this.onAddCourse,
    required this.onOpenCourse,
    required this.onMove,
    required this.onBuild,
    required this.onAddSemester,
    required this.onRemoveSemester,
    this.links,
    this.outlook,
    required this.planName,
    required this.onChoosePlan,
    this.estimates = const {},
    this.label,
    this.onPlanCore,
    this.tools = const [],
    this.notices = const [],
  });

  final PlanLinks? links;
  final Widget? outlook;
  final String planName;
  final VoidCallback onChoosePlan;
  final Map<String, String> estimates;
  final String Function(int)? label;
  final ValueChanged<CdcSlot>? onPlanCore;
  final List<List<String>> terms;
  final Map<String, CourseMasterEntry> courses;
  final Map<String, String> offered;
  final Map<String, List<String>> warnings;
  final List<CdcSlot>? outstanding;
  final Widget syncStatus;
  final List<({String label, IconData icon, VoidCallback run})> tools;
  final List<Widget> notices;
  final ValueChanged<int> onAddCourse, onBuild;
  final ValueChanged<String> onOpenCourse;
  final void Function(int from, String code, int to) onMove;
  final VoidCallback onAddSemester, onRemoveSemester;

  @override
  State<SemesterPlanBoard> createState() => _SemesterPlanBoardState();
}

class _SemesterPlanBoardState extends State<SemesterPlanBoard> {
  String? _hover, _pinned;
  EdgeDraggingAutoScroller? _scroller;

  void _stopDrag() {
    _scroller?.stopAutoScroll();
    _scroller = null;
  }

  @override
  void dispose() {
    _stopDrag();
    super.dispose();
  }

  Map<String, CourseSwatch> _swatches = const {};

  @override
  Widget build(BuildContext context) {
    final terms = widget.terms;
    final assigned = terms.expand((t) => t).map(normalizeCourseCode).toSet();
    if (!assigned.contains(_pinned)) _pinned = null;
    if (!assigned.contains(_hover)) _hover = null;
    final palette = CoursePalette.forCourses(
      context,
      assigned,
      retained: _swatches,
    );
    _swatches = palette.assignments;
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: AppDesign.listBounds,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppDesign.pageGutter,
            16,
            AppDesign.pageGutter,
            32,
          ),
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: widget.onChoosePlan,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    foregroundColor: Theme.of(context).colorScheme.onSurface,
                    textStyle: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  iconAlignment: IconAlignment.end,
                  icon: const Icon(Icons.keyboard_arrow_down_rounded),
                  label: Text(widget.planName, overflow: TextOverflow.ellipsis),
                ),
                widget.syncStatus,
              ],
            ),
            if (widget.tools.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: LayoutBuilder(
                  builder: (context, bounds) {
                    final compact =
                        bounds.maxWidth <
                        MediaQuery.textScalerOf(context).scale(14) * 28;
                    final accent = AreaAccent.of(context);
                    return Wrap(
                      spacing: compact ? 4 : 8,
                      runSpacing: 4,
                      children: [
                        for (final (i, action) in widget.tools.indexed)
                          TextButton.icon(
                            onPressed: action.run,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.symmetric(
                                horizontal: compact ? 8 : 12,
                              ),
                              backgroundColor:
                                  i == 0 ? accent.withValues(alpha: .12) : null,
                              foregroundColor:
                                  i == 0 ? accent : theme.colorScheme.onSurface,
                            ),
                            icon:
                                compact && i != 0
                                    ? null
                                    : Icon(action.icon, size: 18),
                            label: Text(action.label),
                          ),
                      ],
                    );
                  },
                ),
              ),
            if (widget.outlook != null ||
                (widget.outstanding?.isNotEmpty ?? false)) ...[
              const SizedBox(height: 16),
              TabulrSurface(
                child: Column(
                  children: [
                    if (widget.outlook != null) widget.outlook!,
                    if (widget.outstanding case final slots?
                        when slots.isNotEmpty) ...[
                      if (widget.outlook != null) const Divider(height: 1),
                      _CoreChecklist(slots, assigned, widget.onPlanCore),
                    ],
                  ],
                ),
              ),
            ],
            for (final notice in widget.notices) ...[
              const SizedBox(height: 12),
              notice,
            ],
            const SizedBox(height: 20),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Semesters',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (assigned.isNotEmpty)
                      Text(
                        '${assigned.length} ${assigned.length == 1 ? 'course' : 'courses'} planned',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (terms.length > 1 && terms.last.isEmpty)
                      IconButton(
                        tooltip: 'Remove empty semester',
                        onPressed: widget.onRemoveSemester,
                        icon: const Icon(Icons.remove_circle_outline, size: 19),
                      ),
                    if (MediaQuery.sizeOf(context).width < 400 ||
                        MediaQuery.textScalerOf(context).scale(14) > 18)
                      IconButton.filledTonal(
                        tooltip: 'Add semester',
                        icon: const Icon(Icons.add_rounded, size: 20),
                        onPressed: widget.onAddSemester,
                      )
                    else
                      TextButton.icon(
                        onPressed: widget.onAddSemester,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add semester'),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (assigned.isEmpty)
              TabulrSurface(
                child: Column(
                  children: [
                    for (final (i, _) in terms.indexed)
                      _EmptySemester(
                        index: i,
                        last: i == terms.length - 1,
                        label: widget.label?.call(i) ?? 'Semester ${i + 1}',
                        onAdd: () => widget.onAddCourse(i),
                      ),
                  ],
                ),
              )
            else
              LayoutBuilder(
                builder: (context, box) {
                  const gap = 16.0;
                  final width =
                      box.maxWidth >= 720
                          ? (box.maxWidth - gap) / 2
                          : box.maxWidth;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final (i, term) in terms.indexed)
                        SizedBox(
                          width: width,
                          child: DragTarget<({int from, String code})>(
                            onWillAcceptWithDetails: (d) => d.data.from != i,
                            onAcceptWithDetails:
                                (d) =>
                                    widget.onMove(d.data.from, d.data.code, i),
                            builder:
                                (context, incoming, _) => _term(
                                  context,
                                  i,
                                  term,
                                  palette,
                                  incoming.isNotEmpty,
                                ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 12),
            Text(
              'Assumes earlier courses are passed. Offerings and eligibility can change.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _term(
    BuildContext context,
    int i,
    List<String> term,
    CoursePalette palette,
    bool targeted,
  ) {
    final theme = Theme.of(context);
    final accent = AreaAccent.of(context);
    final addLabel = 'Add course to semester ${i + 1}';
    void add() => widget.onAddCourse(i);
    return TabulrSurface(
      borderColor: targeted ? accent : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      widget.label?.call(i) ?? 'Semester ${i + 1}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: addLabel,
                  onPressed: add,
                  icon: const Icon(Icons.add),
                ),
              ],
            ),
          ),
          if (term.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: _Workload([
                for (final code in term)
                  widget.courses[normalizeCourseCode(code)],
              ], accent),
            ),
            for (final code in term)
              _courseRow(context, i, code, palette.colorFor(code)),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: TextButton.icon(
                icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
                label: const Text('Build this semester'),
                onPressed: () => widget.onBuild(i),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _courseRow(BuildContext context, int i, String code, Color color) {
    final key = normalizeCourseCode(code);
    final course = widget.courses[key];
    final theme = Theme.of(context);
    final tint = color.withValues(alpha: .13);
    final quiet = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final focus = _pinned ?? _hover;
    final links = widget.links;
    final before =
        focus != null && links != null && links.before(focus).contains(key);
    final after =
        focus != null && links != null && links.after(focus).contains(key);
    final active = focus == key;
    return MouseRegion(
      onEnter: links == null ? null : (_) => setState(() => _hover = key),
      onExit:
          links == null
              ? null
              : (_) {
                if (mounted && _hover == key) setState(() => _hover = null);
              },
      child: ColoredBox(
        color:
            active || before || after
                ? AreaAccent.of(context).withValues(alpha: active ? .16 : .09)
                : Colors.transparent,
        child: AppActionRow(
          onTap: () => widget.onOpenCourse(code),
          padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: tint,
                            borderRadius: AppDesign.innerBorderRadius(context),
                          ),
                          child: Text(
                            code,
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: readableAccent(
                                color,
                                Color.alphaBlend(
                                  tint,
                                  AppDesign.cardColor(context),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (course != null && course.effectiveCredits > 0)
                          Text(
                            '${_amount(course.effectiveCredits)} ${course.isInCreditHours ? "credit hours" : "units"}',
                            style: quiet,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      course?.title ?? 'Outside the current catalogue',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (_pinned != null && (before || after))
                      Text(
                        before ? 'Prerequisite path' : 'Downstream course',
                        style: theme.textTheme.labelMedium,
                      ),
                    if (widget.estimates[key] case final estimate?)
                      Text(estimate, style: quiet)
                    else if (widget.offered[key] case final last?)
                      Text('Last offered · $last', style: quiet),
                    for (final issue
                        in widget.warnings[code] ?? const <String>[])
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: AppNotice.inline(issue, tone: NoticeTone.error),
                      ),
                  ],
                ),
              ),
              Draggable<({int from, String code})>(
                data: (from: i, code: code),
                maxSimultaneousDrags: 1,
                onDragUpdate: (d) {
                  _scroller ??= EdgeDraggingAutoScroller(
                    Scrollable.of(context),
                    velocityScalar: 12,
                  );
                  _scroller!.startAutoScrollIfNecessary(
                    Rect.fromCenter(
                      center: d.globalPosition,
                      width: 1,
                      height: 100,
                    ),
                  );
                },
                onDragEnd: (_) => _stopDrag(),
                feedback: Material(
                  elevation: 4,
                  borderRadius: AppDesign.innerBorderRadius(context),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(code),
                  ),
                ),
                child: MouseRegion(
                  cursor: SystemMouseCursors.grab,
                  child: Tooltip(
                    message: 'Drag $code to another semester',
                    child: SizedBox(
                      width: 32,
                      height: 48,
                      child: Icon(
                        before
                            ? Icons.arrow_upward_rounded
                            : after
                            ? Icons.arrow_downward_rounded
                            : Icons.drag_indicator,
                        size: 20,
                        semanticLabel:
                            before
                                ? 'Prerequisite path'
                                : after
                                ? 'Downstream course'
                                : null,
                      ),
                    ),
                  ),
                ),
              ),
              PopupMenuButton<int>(
                clipBehavior: Clip.antiAlias,
                tooltip: 'Move or remove $code',
                onSelected: (to) {
                  if (to == -2) {
                    setState(() => _pinned = _pinned == key ? null : key);
                  } else {
                    widget.onMove(i, code, to);
                  }
                },
                itemBuilder:
                    (_) => [
                      if (links != null &&
                          (links.before(key).isNotEmpty ||
                              links.after(key).isNotEmpty))
                        PopupMenuItem(
                          value: -2,
                          child: Text(
                            _pinned == key
                                ? 'Clear dependency highlights'
                                : 'Highlight dependencies',
                          ),
                        ),
                      for (int j = 0; j < widget.terms.length; j++)
                        if (i != j)
                          PopupMenuItem(
                            value: j,
                            child: Text(
                              widget.label == null
                                  ? 'Move to semester ${j + 1}'
                                  : 'Move to ${widget.label!(j)}',
                            ),
                          ),
                      const PopupMenuItem(value: -1, child: Text('Remove')),
                    ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _amount(double n) => n.toStringAsFixed(n == n.round() ? 0 : 1);

/// Each column is a semester. One tile per course, in the order on its card.
class _EmptySemester extends StatelessWidget {
  const _EmptySemester({
    required this.index,
    required this.last,
    required this.label,
    required this.onAdd,
  });
  final int index;
  final bool last;
  final String label;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AreaAccent.of(context);
    final first = index == 0;
    final line = theme.colorScheme.outlineVariant;
    final showLabel =
        MediaQuery.sizeOf(context).width >= 540 &&
        MediaQuery.textScalerOf(context).scale(14) <= 21;
    final ink =
        first
            ? (accent.computeLuminance() > .179 ? Colors.black : Colors.white)
            : theme.colorScheme.onSurface;
    return AppActionRow(
      padding: EdgeInsets.zero,
      onTap: onAdd,
      child: Stack(
        alignment: AlignmentDirectional.centerStart,
        children: [
          PositionedDirectional(
            start: 31,
            top: 0,
            bottom: 0,
            child: Column(
              children: [
                Expanded(
                  child: Container(width: 2, color: first ? null : line),
                ),
                const SizedBox(height: 20),
                Expanded(child: Container(width: 2, color: last ? null : line)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 0),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Center(
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: first ? accent : null,
                        border: Border.all(
                          width: 2,
                          color:
                              first
                                  ? accent
                                  : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 72),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    decoration: BoxDecoration(
                      border:
                          last ? null : Border(bottom: BorderSide(color: line)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'Add course to semester ${index + 1}',
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color:
                                  first
                                      ? accent
                                      : theme
                                          .colorScheme
                                          .surfaceContainerHighest,
                              borderRadius: AppDesign.buttonBorderRadius(
                                context,
                              ),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(9),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.add_rounded, size: 20, color: ink),
                                  if (showLabel) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      'Add course',
                                      style: theme.textTheme.labelLarge
                                          ?.copyWith(color: ink),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CoreChecklist extends StatelessWidget {
  const _CoreChecklist(this.slots, this.assigned, this.onPlanCore);
  final ValueChanged<CdcSlot>? onPlanCore;
  final List<CdcSlot> slots;
  final Set<String> assigned;

  bool _planned(CdcSlot slot) =>
      slot.options.any((code) => assigned.contains(normalizeCourseCode(code)));

  @override
  Widget build(BuildContext context) {
    final count = slots.where(_planned).length;
    final accent = AreaAccent.of(context);
    return ExpansionTile(
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      minTileHeight: 60,
      childrenPadding: const EdgeInsets.symmetric(horizontal: 16),
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      collapsedShape: const Border(),
      shape: const Border(),
      leading: SizedBox.square(
        dimension: 28,
        child: CircularProgressIndicator(
          value: count / slots.length,
          color: accent,
          backgroundColor: accent.withValues(alpha: .16),
          strokeCap: StrokeCap.round,
        ),
      ),
      title: Text(
        '$count of ${slots.length} remaining cores planned',
        style: Theme.of(context).textTheme.titleSmall,
      ),
      children: [
        for (final slot in slots)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text(slot.options.join(' / ')),
            trailing:
                onPlanCore == null || _planned(slot)
                    ? null
                    : IconButton(
                      tooltip: 'Plan ${slot.options.join(" / ")}',
                      icon: const Icon(Icons.add),
                      onPressed: () => onPlanCore!(slot),
                    ),
            leading:
                _planned(slot)
                    ? Icon(
                      Icons.check_circle,
                      color: AppDesign.success(context),
                      semanticLabel: 'Planned',
                    )
                    : const Icon(
                      Icons.radio_button_unchecked,
                      semanticLabel: 'Unplanned',
                    ),
          ),
      ],
    );
  }
}

class _Workload extends StatelessWidget {
  const _Workload(this.entries, this.accent);
  final List<CourseMasterEntry?> entries;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final load = SemesterLoad.of(entries);
    final units = load.units, hours = load.hours;
    final unknown = load.unknown;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (value, cap, label) in [
          if (units > 0) (units, AppLimits.semesterCreditCap, 'units'),
          if (hours > 0)
            (hours, AppLimits.semesterCreditHourCap, 'credit hours'),
        ]) ...[
          Text(
            '${_amount(value)} / ${_amount(cap)} $label${value > cap ? ' · Over cap' : ''}',
            style: theme.textTheme.labelMedium?.copyWith(
              color:
                  value > cap
                      ? theme.colorScheme.error
                      : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: (value / cap).clamp(0, 1),
            semanticsLabel: '$label planned',
            color: value > cap ? theme.colorScheme.error : accent,
            backgroundColor: accent.withValues(alpha: .14),
            minHeight: 6,
            borderRadius: AppDesign.pillBorderRadius,
          ),
          const SizedBox(height: 6),
        ],
        if (units > 0 && hours > 0)
          const AppNotice.inline(
            'Mixed credit systems',
            tone: NoticeTone.warning,
          ),
        if (unknown > 0)
          AppNotice.inline(
            '$unknown without credits',
            tone: NoticeTone.warning,
          ),
      ],
    );
  }
}

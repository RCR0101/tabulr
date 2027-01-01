import 'swap_highlight.dart';
import 'week_tools.dart';
import 'dart:async';
import 'dart:math' show max, min;
import 'dart:ui' show PointMode;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../models/app_theme.dart' show readableAccent;
import '../../models/timetable_display.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import '../common/right_click.dart';
import 'course_palette.dart';
import '../section_preview.dart';
import 'schedule_rows.dart' show sectionLabel;
import 'section_drag.dart';
import 'timetable_blocks.dart';
import 'timetable_ghosts.dart';
import 'week_keys.dart';

part 'grid_geometry.dart';
part 'grid_headings.dart';
part 'grid_block_card.dart';
part 'grid_keys.dart';
part 'grid_today.dart';

/// Which cell fields a block should render. Enumerated rather than
/// stringly-keyed so an unknown field is a compile error, not a silent no-op.
enum TimetableField { courseCode, courseTitle, sectionId, instructor, room }

/// The week grid. Columns divide the available width and only scroll sideways
/// when too narrow to read. Density sets row height alone, and both headers
/// stay pinned.
class TimetableGrid extends StatefulWidget {
  const TimetableGrid({
    super.key,
    required this.slots,
    required this.layout,
    required this.size,
    required this.palette,
    this.showAllHours = false,
    this.isForExport = false,
    this.now = DateTime.now,
    this.visibleFields = const {
      TimetableField.courseCode,
      TimetableField.courseTitle,
      TimetableField.sectionId,
      TimetableField.instructor,
      TimetableField.room,
    },
    this.incompleteSelectionWarnings = const [],
    this.onSlotTap,
    this.onRemoveSection,
    this.alternatives,
    this.onSectionSwap,
    this.fadedSections = const {},
    this.keys,
    this.onBlockMenu,
    this.opensDay = false,
    this.hasClassOn,
    this.openKey,
    this.changed = const {},
    this.formerly,
    this.roomFor = const [],
  });

  /// [CourseBlock.sectionKey] of the class whose details are showing. It stays
  /// highlighted for as long as they do.
  final String? openKey;

  /// [CourseBlock.sectionKey]s with a ring round them: not what the week this is
  /// compared with has.
  final Set<String> changed;

  /// Where that week has them instead, and what it is called. Drawn in hours
  /// with nothing else in them.
  final (String, List<TimetableSlot>)? formerly;

  /// Classes of the other weeks shown in turn with this one. They have room
  /// here too, so nothing jumps from one to the next.
  final List<TimetableSlot> roomFor;

  /// On a phone, widens one day at a time so its classes have room for words.
  final bool opensDay;

  /// Whether classes meet on a date. Lights today's next class; null never does.
  final bool Function(DateTime date)? hasClassOn;

  /// The editor's keys. Null when the week is only being looked at.
  final WeekKeys? keys;

  /// Right-click on a class. [showOthers] shows where its other sections are,
  /// and is null when they can't be shown.
  final void Function(CourseBlock block, Offset at, VoidCallback? showOthers)?
  onBlockMenu;

  /// [CourseBlock.sectionKey]s drawn faintly, so the others stand out.
  final Set<String> fadedSections;

  final List<TimetableSlot> slots;
  final TimetableLayout layout;
  final TimetableSize size;
  final CoursePalette palette;
  final bool showAllHours;
  final bool isForExport;
  final DateTime Function() now;
  final Set<TimetableField> visibleFields;
  final List<String> incompleteSelectionWarnings;
  final void Function(CourseBlock block)? onSlotTap;
  final void Function(String courseCode, String sectionId)? onRemoveSection;

  /// Catalogue courses, so a long-pressed block can show where the course's
  /// other sections of the same kind would sit. Null disables ghost mode.
  final List<Course>? alternatives;

  /// Fired when a ghost section is tapped; the host swaps [fromSectionId] for
  /// [toSectionId] on [courseCode].
  final void Function(
    String courseCode,
    String fromSectionId,
    String toSectionId,
  )? onSectionSwap;

  // Export geometry, shared with [_TimetableGridState._measure].
  static const double _verticalLeadWidth = 62.0;
  static double exportColumnExtent(double rowExtent) =>
      (rowExtent * 2.0).clamp(150.0, 300.0);

  /// Width of the grid in export mode, so the exam table can match it.
  static double exportContentWidth({
    required List<TimetableSlot> slots,
    required TimetableSize size,
  }) {
    final blocks = TimetableBlockMap.fromSlots(slots);
    final days = blocks.visibleDays(showAll: false);
    final rowExtent = (size.fixedRowHeight ?? 84.0).clamp(34.0, 132.0);
    return _verticalLeadWidth +
        exportColumnExtent(rowExtent) * blocks.maxLaneCount * days.length;
  }

  @override
  State<TimetableGrid> createState() => _TimetableGridState();
}

class _TimetableGridState extends State<TimetableGrid>
    with SingleTickerProviderStateMixin {
  final ValueNotifier<_GridFocus> _focus = ValueNotifier(const _GridFocus());

  /// Drives the outline on clashing blocks, only while a clash exists. Not
  /// lazy: first access could be in `dispose()`, where creating a ticker fails.
  late final AnimationController _pulse;
  final ScrollController _bodyHorizontal = ScrollController();
  final ScrollController _headerHorizontal = ScrollController();
  Timer? _dayTicker;

  TimetableBlockMap _blocks = TimetableBlockMap.fromSlots(const []);

  /// Of the classes drawn, by [_GridKeys.idOf].
  final _nodes = <String, FocusNode>{};
  String? _lastFocused;

  /// A click focuses a class too, but needs no ring around it.
  bool _pressed = false;

  /// Course and kind to its section, and where each of its classes was drawn.
  Map<String, (String, List<Offset>)> _places = const {};
  Map<CourseBlock, Offset> _slides = const {};

  /// Where Tab enters the week.
  String? _firstId;
  late DateTime _today;

  @override
  void initState() {
    super.initState();
    _today = widget.now();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _bodyHorizontal.addListener(_syncHeaderScroll);
    _focus.addListener(_syncGhostKey);
    widget.keys?.addListener(_onWeekKey);
    if (!widget.isForExport) {
      // Only refreshes the "today" highlight; the time line has its own ticker.
      _dayTicker = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!mounted) return;
        final now = widget.now();
        if (now.day != _today.day ||
            now.month != _today.month ||
            now.year != _today.year) {
          setState(() => _today = now);
        } else if (_upNextAt(now) != _upNext) {
          setState(() {});
        }
      });
    }
  }

  /// The day opened by hand, and whether it was then closed again.
  DayOfWeek? _opened;
  bool _closed = false;

  /// [_GridKeys.idOf] today's current or next class, drawn solid.
  String? _upNext;
  String? _upNextAt(DateTime now) {
    final today = _todayOfWeek(now);
    if (today == null || !(widget.hasClassOn?.call(now) ?? false)) return null;
    final next = CourseBlock.upNext(_blocks.blocksFor(today), now);
    return next == null ? null : _GridKeys.idOf(next);
  }

  bool get _isPhone =>
      widget.opensDay &&
      _isTouch &&
      widget.layout == TimetableLayout.vertical &&
      widget.size == TimetableSize.fit;

  /// The wide day. None while a course's sections are showing: those can be on
  /// any day.
  DayOfWeek? _openDay(List<DayOfWeek> days) {
    if (!_isPhone || _closed || _ghostKey.value != null || _preview != null) {
      return null;
    }
    final today = _todayOfWeek(_today);
    return [
      _opened,
      today,
      days.where((d) => _blocks.blocksFor(d).isNotEmpty).firstOrNull,
    ].where(days.contains).firstOrNull;
  }

  Duration get _slide => MediaQuery.disableAnimationsOf(context)
      ? Duration.zero
      : AppDesign.motionStandard;

  /// The section pointed at in the course list beside this grid, if any.
  ValueNotifier<SectionPreview?>? _previewScope;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope =
        widget.isForExport ? null : SectionPreviewScope.maybeOf(context);
    if (scope == _previewScope) return;
    _previewScope?.removeListener(_onPreview);
    _previewScope = scope?..addListener(_onPreview);
  }

  void _onPreview() => setState(() {});

  @override
  void didUpdateWidget(TimetableGrid oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Closing them to see its other sections must not put those away.
    if (oldWidget.openKey != widget.openKey && _ghostKey.value == null) {
      _selectSection(widget.openKey);
    }
    if (oldWidget.keys == widget.keys) return;
    oldWidget.keys?.removeListener(_onWeekKey);
    widget.keys?.addListener(_onWeekKey);
  }

  /// Null once the section is on the timetable: its real card says it better.
  SectionPreview? get _preview {
    final preview = _previewScope?.value;
    if (preview == null) return null;
    final placed = widget.slots.any(
      (s) =>
          s.courseCode == preview.course.courseCode &&
          s.sectionId == preview.section.sectionId,
    );
    return placed ? null : preview;
  }

  @override
  void dispose() {
    _previewScope?.removeListener(_onPreview);
    widget.keys?.removeListener(_onWeekKey);
    _dayTicker?.cancel();
    _pulse.dispose();
    _bodyHorizontal.removeListener(_syncHeaderScroll);
    _bodyHorizontal.dispose();
    _headerHorizontal.dispose();
    _focus.dispose();
    _ghostKey.dispose();
    super.dispose();
  }

  /// [_GridFocus.ghostKey] on its own. A day column is laid out again while the
  /// other sections are showing, and must not be for every hover.
  final _ghostKey = ValueNotifier<String?>(null);
  void _syncGhostKey() {
    if (_ghostKey.value == _focus.value.ghostKey) return;
    // The whole grid too: it may need rows and days for them (_measure).
    setState(() => _ghostKey.value = _focus.value.ghostKey);
  }

  /// The header scrolls under `NeverScrollableScrollPhysics`; the body drives it
  /// so the two axes stay locked without a linked-controller package.
  void _syncHeaderScroll() {
    if (!_headerHorizontal.hasClients || !_bodyHorizontal.hasClients) return;
    if (_headerHorizontal.offset != _bodyHorizontal.offset) {
      _headerHorizontal.jumpTo(_bodyHorizontal.offset);
    }
  }

  /// Highlights every block of a section.
  void _selectSection(String? sectionKey) {
    _focus.value = _focus.value.copyWith(
      selectedKey: sectionKey,
      clearSelected: sectionKey == null,
      clearGhost: sectionKey == null,
    );
  }

  bool get _canGhost =>
      !widget.isForExport &&
      widget.alternatives != null &&
      widget.onSectionSwap != null;

  /// Long-pressing a block shows where the course's other sections of the same
  /// kind meet; pressing the same block again puts them away.
  void _toggleGhosts(CourseBlock block) {
    if (!_canGhost) return;
    final key = block.sectionKey;
    final already = _focus.value.ghostKey == key;
    _focus.value = _focus.value.copyWith(
      selectedKey: already ? null : key,
      clearSelected: already,
      ghostKey: already ? null : key,
      clearGhost: already,
    );
  }

  /// Sections of [block]'s course with the same type, other than its own.
  List<Section> _alternativesFor(CourseBlock block) {
    final course = widget.alternatives
        ?.where((c) => c.courseCode == block.slot.courseCode)
        .firstOrNull;
    if (course == null) return const [];
    final own = course.sections
        .where((s) => s.sectionId == block.slot.sectionId)
        .firstOrNull;
    if (own == null) return const [];
    return [
      for (final s in course.sections)
        if (s.type == own.type && s.sectionId != own.sectionId) s,
    ];
  }

  /// Which sections were clashing the last time the pulse ran, so a rebuild
  /// with the same clashes does not restart it.
  String _pulseSignature = '';

  /// Three pulses, then rest, so `pumpAndSettle` can finish.
  void _syncPulse(TimetableBlockMap blocks) {
    final clashing = <String>{
      for (final day in DayOfWeek.values)
        for (final laid in blocks.laidOutFor(day))
          if (laid.laneCount > 1) laid.block.sectionKey,
    };
    final signature = (clashing.toList()..sort()).join(',');
    if (signature == _pulseSignature) return;
    _pulseSignature = signature;
    _pulse.stop();
    if (clashing.isEmpty || widget.isForExport) {
      _pulse.value = 0;
    } else if (MediaQuery.disableAnimationsOf(context)) {
      _pulse.value = 1;
    } else {
      _pulse.value = 0;
      _pulse.repeat(reverse: true, count: 3);
    }
  }

  TextScaler get _textScaler =>
      widget.isForExport ? TextScaler.noScaling : MediaQuery.textScalerOf(context);

  bool get _isTouch =>
      !widget.isForExport && MediaQuery.maybeOf(context) != null &&
      MediaQuery.sizeOf(context).width <= ResponsiveConstants.tabletBreakpoint;

  @override
  Widget build(BuildContext context) {
    final blocks = _blocks = TimetableBlockMap.fromSlots(widget.slots);
    _syncPulse(blocks);
    _upNext = _upNextAt(widget.now());
    final first = _inOrder.firstOrNull;
    _firstId = first == null ? null : _GridKeys.idOf(first);
    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = _measure(constraints, blocks);
        _slides = _slidesFrom(geometry);
        final body = widget.isForExport
            ? _buildBody(context, blocks, geometry)
            : Stack(
                children: [
                  _buildBody(context, blocks, geometry),
                  // Low down, where a drop is least likely to be aimed.
                  Positioned(
                    bottom: 8,
                    left: 0,
                    right: 0,
                    child: _ghostBanner(context, blocks),
                  ),
                ],
              );

        return GestureDetector(
          // Tapping the background clears the highlight. Blocks are descendants,
          // so their own detectors win the gesture arena first.
          behavior: HitTestBehavior.translucent,
          onTap: () => _selectSection(null),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildHeaderRow(context, geometry),
              if (widget.isForExport) body else Expanded(child: body),
            ],
          ),
        );
      },
    );
  }

  // ── Geometry ──────────────────────────────────────────────────────────────

  _GridGeometry _measure(BoxConstraints constraints, TimetableBlockMap blocks) {
    final vertical = widget.layout == TimetableLayout.vertical;
    var hours = blocks.visibleHours(showAll: widget.showAllHours);
    var days = blocks.visibleDays(showAll: widget.showAllHours);
    // Make room for every section that could be drawn, not just the classes
    // already there. All of a previewed course at once, so the week does not
    // resize again on the way down its list.
    final source = _ghostSource(blocks);
    final drawn = [
      for (final s in [...widget.roomFor, ...?widget.formerly?.$2]) ([s.day], s.hours),
      for (final s in [
        ...?_preview?.course.sections,
        if (source != null) ..._alternativesFor(source),
      ])
        for (final e in s.schedule) (e.days, e.hours),
    ];
    if (drawn.isNotEmpty) {
      final lastHour = drawn
          .expand((e) => e.$2)
          .where((h) => h <= TimetableBlockMap.lastHour)
          .fold(hours.last, max);
      final lastDay = drawn
          .expand((e) => e.$1)
          .fold(days.last.index, (last, d) => max(last, d.index));
      hours = [for (var h = hours.first; h <= lastHour; h++) h];
      days = DayOfWeek.values.sublist(0, lastDay + 1);
    }

    // Larger text needs a wider gutter and taller rows.
    final scale = _textScaler.scale(1.0).clamp(1.0, 1.6);

    // An hour with no class on any day is a strip, unless every hour was asked for.
    final busy = {
      ...blocks.occupiedHours,
      for (final (_, hours) in drawn) ...hours,
    };
    final thin = {
      if (!widget.showAllHours && blocks.occupiedHours.isNotEmpty)
        for (final h in hours) if (!busy.contains(h)) h,
    };
    // Wide enough for its name, and for a finger.
    final thinExtent = (vertical ? (_isTouch ? 24.0 : 20.0) : 32.0) * scale;
    final strips = thin.length * thinExtent;
    final fullHours = hours.length - thin.length;

    // A phone shows all six days at once, so its hours take less room too. So
    // does each of four weeks compared on a laptop.
    final phone =
        widget.size == TimetableSize.fit &&
        vertical &&
        (_isTouch || constraints.maxWidth < 72 * 6 + TimetableGrid._verticalLeadWidth);
    final leadWidth =
        (phone ? 42.0 : vertical ? TimetableGrid._verticalLeadWidth : 92.0) * scale;
    final headerHeight = (vertical ? 46.0 : 42.0) * scale;

    final maxRow = vertical ? 132.0 : 168.0;
    double row;
    if (widget.size == TimetableSize.fit &&
        !widget.isForExport &&
        constraints.maxHeight.isFinite) {
      final room = constraints.maxHeight - headerHeight;
      row = vertical ? (room - strips) / fullHours : room / days.length;
    } else {
      row = (widget.size.fixedRowHeight ?? 84.0) * scale;
      if (!vertical) row *= 1.2; // A day row holds a whole day's worth of blocks.
    }
    // A phone scrolls a long day rather than lose the rooms.
    row = row.clamp(_isPhone ? 42.0 * scale : 34.0, maxRow);

    // Sized for the widest clash, so split cards stay readable. Only the cross
    // axis is split: the day column when vertical, the day row when horizontal.
    final lanes = blocks.maxLaneCount;
    if (!vertical) row = (row * lanes).clamp(34.0, maxRow * lanes);

    // Export sizes to its content, so a three-day week doesn't get three huge
    // columns.
    if (widget.isForExport) {
      return _GridGeometry(
        vertical: vertical,
        hours: hours,
        days: days,
        leadWidth: leadWidth,
        headerHeight: headerHeight,
        thin: thin,
        thinExtent: thinExtent,
        fullHour: vertical ? row : TimetableGrid.exportColumnExtent(row),
        dayExtents: [
          for (final _ in days)
            vertical ? TimetableGrid.exportColumnExtent(row) * lanes : row,
        ],
        needsHorizontalScroll: false,
      );
    }

    final available = (constraints.maxWidth.isFinite ? constraints.maxWidth : 1200.0) - leadWidth;
    // Comparing or fitting shows the whole week, however narrow. Otherwise one
    // clash must not push Friday off a laptop's screen.
    final whole = widget.size == TimetableSize.fit || widget.fadedSections.isNotEmpty;
    final minDay = whole
        ? max(72.0, 44.0 * lanes)
        : _isTouch ? 84.0 * lanes : max(96.0, 56.0 * lanes);
    final minColumn = phone ? 0.0 : vertical ? minDay : 62.0 * scale;

    var column = vertical ? available / days.length : (available - strips) / fullHours;
    var needsHorizontalScroll = false;
    if (column < minColumn) {
      column = minColumn;
      needsHorizontalScroll = true;
    }

    List<double>? dayWidths;
    if (_isPhone) {
      final open = _openDay(days);
      final rest = days.length - 1;
      // Three times the others, as long as those can still hold "MATH".
      final wide = open == null || rest == 0
          ? column
          : max(column, min(available * 3 / (rest + 3), available - rest * (available < 300 ? 36 : 40)));
      dayWidths = [
        for (final day in days)
          open == null || rest == 0
              ? column
              : day == open ? wide : (available - wide) / rest,
      ];
    }

    return _GridGeometry(
      vertical: vertical,
      hours: hours,
      days: days,
      leadWidth: leadWidth,
      headerHeight: headerHeight,
      thin: thin,
      thinExtent: thinExtent,
      fullHour: vertical ? row : column,
      dayExtents: dayWidths ?? [for (final _ in days) vertical ? column : row],
      needsHorizontalScroll: needsHorizontalScroll,
      opensDays: dayWidths != null,
    );
  }

  // ── Chrome ────────────────────────────────────────────────────────────────

  Widget _buildHeaderRow(BuildContext context, _GridGeometry geo) {
    final cells = !geo.opensDays
        ? Row(
            children: [
              if (geo.vertical)
                for (final (i, day) in geo.days.indexed)
                  SizedBox(
                    width: geo.dayExtent(i),
                    height: geo.headerHeight,
                    child: _dayHeading(day, geo.dayExtent(i)),
                  )
              else
                for (final (i, hour) in geo.hours.indexed)
                  SizedBox(
                    width: geo.hourExtent(i),
                    child: _hourName(hour, geo, showsNumber: true),
                  ),
            ],
          )
        : SizedBox(
            width: geo.bodyWidth,
            height: geo.headerHeight,
            child: Stack(
              children: [
                for (final (i, day) in geo.days.indexed)
                  _inColumn(geo, i, height: geo.headerHeight, child: _dayButton(context, day, geo)),
              ],
            ),
          );

    return SizedBox(
      height: geo.headerHeight,
      child: Row(
        mainAxisSize: widget.isForExport ? MainAxisSize.min : MainAxisSize.max,
        children: [
          SizedBox(width: geo.leadWidth),
          if (widget.isForExport)
            cells
          else
            // Always here, like the body's.
            Expanded(
              child: SingleChildScrollView(
                controller: _headerHorizontal,
                scrollDirection: Axis.horizontal,
                physics: const NeverScrollableScrollPhysics(),
                child: cells,
              ),
            ),
        ],
      ),
    );
  }

  /// [child] across day [i], moving as days open and close.
  Widget _inColumn(_GridGeometry geo, int i, {required double height, required Widget child}) =>
      Positioned(
        key: ValueKey(geo.days[i]),
        left: geo.dayAt(i),
        width: geo.dayExtent(i),
        top: 0,
        height: height,
        // Laid out once, then slid. Resizing every card in every frame was far
        // too slow on a cheap phone.
        child: TweenAnimationBuilder<Offset>(
          tween: Tween(end: Offset(geo.dayAt(i), geo.dayExtent(i))),
          duration: _slide,
          curve: AppDesign.curveStandard,
          builder: (_, at, child) => Transform.translate(
            offset: Offset(at.dx - geo.dayAt(i), 0),
            child: ClipRect(
              clipper: _Unrolled(at.dy < geo.dayExtent(i) - .5 ? at.dy : null),
              child: child,
            ),
          ),
          child: RepaintBoundary(child: child),
        ),
      );

  /// A phone's day name, which opens that day, or closes it again.
  Widget _dayButton(BuildContext context, DayOfWeek day, _GridGeometry geo) {
    final scheme = Theme.of(context).colorScheme;
    final open = day == _openDay(geo.days);
    final isToday = day == _todayOfWeek(_today);
    final ink = isToday
        ? scheme.onPrimary
        : open ? scheme.onPrimaryContainer : scheme.onSurface;
    final summary = _daySummary(day);
    final quiet = _summaryStyle(ink.withValues(alpha: .8));
    void press() => setState(() {
      _opened = day;
      _closed = open;
    });
    return Semantics(
      button: true,
      expanded: open,
      label: '${getDayName(day)}${isToday ? ' (today)' : ''} · ${summary.first}',
      excludeSemantics: true,
      onTap: press,
      child: AppTappable(
        onTap: press,
        behavior: HitTestBehavior.opaque,
        borderRadius: AppDesign.chipBorderRadius(context),
        child: Container(
          margin: const EdgeInsets.fromLTRB(1.5, 2, 1.5, 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: isToday
                ? scheme.primary
                : scheme.primaryContainer.withValues(alpha: open ? 1 : 0),
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _line(
                open && isToday
                    ? 'Today, ${getDayName(day, abbreviated: true)}'
                    : getDayName(day, abbreviated: !open),
                _headingStyle(ink, isToday: open || isToday, small: true),
              ),
              _line(open ? _fitting(summary, quiet, geo.dayExtent(geo.days.indexOf(day)) - 8) : summary.last, quiet),
            ],
          ),
        ),
      ),
    );
  }

  // ── Body ──────────────────────────────────────────────────────────────────

  Widget _buildBody(
    BuildContext context,
    TimetableBlockMap blocks,
    _GridGeometry geo,
  ) {
    final grid = _buildGridSurface(context, blocks, geo);

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: widget.isForExport ? MainAxisSize.min : MainAxisSize.max,
      children: [
        _buildLeadColumn(geo),
        if (widget.isForExport)
          grid
        else
          // Always here: opening the details can make a week scroll, and a
          // class would lose the keyboard if it were put somewhere new.
          Expanded(
            child: SingleChildScrollView(
              controller: _bodyHorizontal,
              scrollDirection: Axis.horizontal,
              physics: geo.needsHorizontalScroll
                  ? null
                  : const NeverScrollableScrollPhysics(),
              child: grid,
            ),
          ),
      ],
    );

    // Export renders into an unbounded-height overlay, so it must size to
    // content and must not contain a scroll view.
    if (widget.isForExport) return row;

    return SingleChildScrollView(child: row);
  }

  Widget _buildGridSurface(
    BuildContext context,
    TimetableBlockMap blocks,
    _GridGeometry geo,
  ) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: geo.bodyWidth,
      height: geo.bodyHeight,
      child: Stack(
        children: [
          if (!widget.isForExport && WeekTools.of(context) != null && _ghostKey.value == null)
            ...emptyCells(context, geo.days, geo.hours, geo.cell),
          // Under the classes, or it strikes through their names.
          if (!widget.isForExport)
            _NowIndicator(
              now: widget.now,
              geo: geo,
              color: scheme.error.withValues(alpha: 0.7),
            ),
          if (geo.opensDays)
            for (final (i, day) in geo.days.indexed)
              _inColumn(
                geo,
                i,
                height: geo.bodyHeight,
                child: _dayBlocks(context, blocks, geo, day),
              )
          else if (geo.vertical)
            Row(
              children: [
                for (final (i, day) in geo.days.indexed)
                  SizedBox(
                    width: geo.dayExtent(i),
                    child: _dayBlocks(context, blocks, geo, day),
                  ),
              ],
            )
          else
            Column(
              children: [
                for (final (i, day) in geo.days.indexed)
                  SizedBox(
                    height: geo.dayExtent(i),
                    child: _dayBlocks(context, blocks, geo, day),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  /// One day's cards, placed along the hour axis and across their
  /// [TimetableBlockMap.layOut] lanes. The horizontal layout swaps the two.
  Widget _dayBlocks(
    BuildContext context,
    TimetableBlockMap blocks,
    _GridGeometry geo,
    DayOfWeek day,
  ) {
    if (_preview case final preview?) {
      return _layWithPreview(context, blocks, geo, day, preview);
    }
    if (!_canGhost) return _layBlocks(context, day, blocks.laidOutFor(day), geo);
    return ValueListenableBuilder<String?>(
      valueListenable: _ghostKey,
      builder: (context, key, _) => key == null
          ? _layBlocks(context, day, blocks.laidOutFor(day), geo)
          : _layWithGhosts(context, blocks, geo, day),
    );
  }

  Widget _layBlocks(
    BuildContext context,
    DayOfWeek day,
    List<LaidOutBlock> laidOut,
    _GridGeometry geo, {
    Map<CourseBlock, Widget> instead = const {},
  }) {
    final firstHour = geo.hours.first;
    final lastHour = geo.hours.last;
    final children = <Widget>[_tiles(context, day, laidOut, geo)];
    if (widget.formerly case (final week, final slots)?) {
      for (final slot in slots) {
        if (slot.day != day || slot.hours.isEmpty) continue;
        for (final (start, end) in _runs(slot.hours)) {
          if (start < firstHour || laidOut.any((l) => l.block.startHour <= end && l.block.endHour >= start)) continue;
          final block = CourseBlock(day: day, startHour: start, endHour: end, slot: slot);
          children.add(Positioned.fromRect(
            key: ValueKey('was-${block.sectionKey}-$start'),
            rect: _rectOf(LaidOutBlock(block: block, lane: 0, laneCount: 1), geo),
            child: FormerTile(slot: slot, week: week, accent: widget.palette.colorFor(slot.courseCode)),
          ));
        }
      }
    }

    for (final laid in laidOut) {
      final block = laid.block;
      if (block.startHour < firstHour || block.startHour > lastHour) continue;
      final rect = _rectOf(laid, geo);
      // A class being dragged keeps its place when other sections appear.
      final key = ValueKey(
        '${instead.containsKey(block) ? 'instead' : 'at'}-${block.sectionKey}-${block.startHour}-${block.endHour}',
      );
      final child = instead[block] ??
          _slideIn(block, _buildBlock(context, block, rect.width, rect.height, laid.laneCount,
              isOpen: !geo.opensDays ? null : block.day == _openDay(geo.days)));
      children.add(Positioned.fromRect(key: key, rect: rect, child: child));
    }
    // A class arriving from another day crosses this one's edge.
    return Stack(clipBehavior: Clip.none, children: children);
  }

  /// A tile for every hour of [day] with nothing in it. Today's are tinted.
  Widget _tiles(
    BuildContext context,
    DayOfWeek day,
    List<LaidOutBlock> laidOut,
    _GridGeometry geo,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = !widget.isForExport && day == _todayOfWeek(_today);
    final at = geo.days.indexOf(day);
    final origin = geo.cell(at, 0).topLeft;
    final tiles = <RRect>[];
    for (final (i, hour) in geo.hours.indexed) {
      final here = laidOut.where((l) => l.block.startHour <= hour && l.block.endHour >= hour);
      // Beside a class with a clash in its other hour, there is still room.
      if (here.isNotEmpty && here.length >= here.first.laneCount) continue;
      final cell = geo.cell(at, i).shift(-origin);
      tiles.add(AppDesign.blockBorderRadius(context, height: cell.height, width: cell.width)
          // As far from its neighbours as a class is.
          .toRRect(cell.deflate(geo.opensDays || cell.height < 44 ? 1.5 : 2.5)));
    }
    return Positioned.fill(
      key: const ValueKey('tiles'),
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _TilesPainter(
            tiles: tiles,
            color: isToday
                ? scheme.primary.withValues(alpha: .1)
                : scheme.onSurface.withValues(alpha: .05),
          ),
        ),
      ),
    );
  }

  /// Only a class that has just appeared starts anywhere but its own place.
  Widget _slideIn(CourseBlock block, Widget child) {
    if (!_canGhost) return child;
    return TweenAnimationBuilder<Offset>(
      tween: Tween(begin: _slides[block] ?? Offset.zero, end: Offset.zero),
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : AppDesign.motionEmphasized,
      curve: AppDesign.curveStandard,
      builder: (_, offset, child) => Transform.translate(offset: offset, child: child),
      child: child,
    );
  }

  // ── Ghost sections ────────────────────────────────────────────────────────

  /// The block whose alternatives are showing, if any.
  CourseBlock? _ghostSource(TimetableBlockMap blocks) {
    final key = _focus.value.ghostKey;
    if (key == null) return null;
    for (final day in DayOfWeek.values) {
      for (final laid in blocks.laidOutFor(day)) {
        if (laid.block.sectionKey == key) return laid.block;
      }
    }
    return null;
  }

  Widget _ghostBanner(BuildContext context, TimetableBlockMap blocks) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ValueListenableBuilder<_GridFocus>(
      valueListenable: _focus,
      builder: (context, focus, _) {
        final source = _ghostSource(blocks);
        final Widget banner;
        if (source == null) {
          banner = const SizedBox.shrink(key: ValueKey('ghost-banner-empty'));
        } else {
          final scheme = Theme.of(context).colorScheme;
          final count = _alternativesFor(source).length;
          final label = count == 0
              ? 'No other ${source.slot.sectionId[0]} sections for ${source.slot.courseCode}'
              : 'Other sections of ${source.slot.courseCode} · tap one, or drop on it';
          banner = Center(
            key: ValueKey('ghost-banner-${source.sectionKey}'),
            child: Material(
              color: scheme.inverseSurface,
              borderRadius: AppDesign.chipBorderRadius(context),
              elevation: 3,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.swap_horiz_rounded,
                      size: 16,
                      color: scheme.onInverseSurface,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onInverseSurface,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      iconSize: 16,
                      tooltip: 'Hide other sections',
                      color: scheme.onInverseSurface,
                      onPressed: () => _selectSection(null),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
            ),
          );
        }
        return AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
          switchInCurve: AppDesign.curveStandard,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            if (reduceMotion) return child;
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.15),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: banner,
        );
      },
    );
  }

  /// The day with the alternative sections drawn beside its classes, never over
  /// them. Red when one would clash.
  Widget _layWithGhosts(
    BuildContext context,
    TimetableBlockMap blocks,
    _GridGeometry geo,
    DayOfWeek day,
  ) {
    final placed = blocks.blocksFor(day);
    final source = _ghostSource(blocks);
    if (source == null) {
      return _layBlocks(context, day, blocks.laidOutFor(day), geo);
    }
    final byTime = <(int, int), List<Section>>{};
    for (final section in _alternativesFor(source)) {
      for (final entry in section.schedule) {
        if (!entry.days.contains(day) || entry.hours.isEmpty) continue;
        for (final run in _runs(entry.hours)) {
          if (run.$1 < geo.hours.first || run.$1 > geo.hours.last) continue;
          (byTime[run] ??= []).add(section);
        }
      }
    }
    if (byTime.isEmpty) return _layBlocks(context, day, blocks.laidOutFor(day), geo);

    final accent = widget.palette.colorFor(source.slot.courseCode);
    final tiles = <CourseBlock, Widget>{};
    for (final MapEntry(key: (start, end), value: sections) in byTime.entries) {
      final clashes = placed.any((b) =>
          b.sectionKey != source.sectionKey &&
          b.startHour <= end &&
          b.endHour >= start);
      tiles[CourseBlock(
        day: day,
        startHour: start,
        endHour: end,
        slot: source.slot,
      )] = GhostTiles(
        onMore: () => _press(source),
        children: [
          for (final section in sections)
            GhostCard(
              key: ValueKey('ghost-${section.sectionId}-$day-$start'),
              section: section,
              accent: accent,
              clashes: clashes,
              from: source.sectionKey,
              assess: () => WeekTools.of(context)?.assess(
                  source.slot.courseCode, source.slot.sectionId, section.sectionId),
              onTap: () {
                widget.onSectionSwap!(
                  source.slot.courseCode,
                  source.slot.sectionId,
                  section.sectionId,
                );
                _selectSection(null);
              },
            ),
        ],
      );
    }
    return _layBlocks(
      context,
      day,
      TimetableBlockMap.layOut([...placed, ...tiles.keys]),
      geo,
      instead: tiles,
    );
  }

  /// The day with [preview] drawn where it would meet, red where it would
  /// collide. The section it would replace does not count as a collision.
  Widget _layWithPreview(
    BuildContext context,
    TimetableBlockMap blocks,
    _GridGeometry geo,
    DayOfWeek day,
    SectionPreview preview,
  ) {
    final SectionPreview(:course, :section) = preview;
    final placed = blocks.blocksFor(day);
    final replaced = {
      for (final s in course.sections)
        if (s.type == section.type) '${course.courseCode}-${s.sectionId}',
    };
    final firstDay =
        (section.schedule.expand((e) => e.days).toList()
              ..sort((a, b) => a.index.compareTo(b.index)))
            .firstOrNull;
    final tiles = <CourseBlock, Widget>{};
    for (final entry in section.schedule) {
      if (!entry.days.contains(day) || entry.hours.isEmpty) continue;
      for (final (start, end) in _runs(entry.hours)) {
        final card = GhostCard(
          key: ValueKey('preview-${section.sectionId}-$day-$start'),
          section: section,
          courseCode: course.courseCode,
          accent: widget.palette.previewColorFor(course.courseCode),
          clashes: placed.any(
            (b) =>
                !replaced.contains(b.sectionKey) &&
                b.startHour <= end &&
                b.endHour >= start,
          ),
        );
        tiles[CourseBlock(
          day: day,
          startHour: start,
          endHour: end,
          slot: TimetableSlot(
            day: day,
            hours: entry.hours,
            courseCode: course.courseCode,
            courseTitle: course.courseTitle,
            sectionId: section.sectionId,
            instructor: section.instructor,
            room: section.room,
          ),
        )] =
            day == firstDay && tiles.isEmpty
                ? ScrollIntoView(key: ValueKey(preview), child: card)
                : card;
      }
    }
    return _layBlocks(
      context,
      day,
      tiles.isEmpty
          ? blocks.laidOutFor(day)
          : TimetableBlockMap.layOut([...placed, ...tiles.keys]),
      geo,
      instead: tiles,
    );
  }

  /// Contiguous runs of a sorted hour list: `[2, 3, 5]` → `(2,3), (5,5)`.
  static List<(int, int)> _runs(List<int> hours) {
    final sorted = [...hours]..sort();
    final runs = <(int, int)>[];
    int start = sorted.first, prev = sorted.first;
    for (final h in sorted.skip(1)) {
      if (h == prev + 1) {
        prev = h;
        continue;
      }
      runs.add((start, prev));
      start = prev = h;
    }
    runs.add((start, prev));
    return runs;
  }

  // ── Block card ────────────────────────────────────────────────────────────

  Widget _buildBlock(
    BuildContext context,
    CourseBlock block,
    double width,
    double height,
    int laneCount, {
    bool? isOpen,
  }) {
    final accent = widget.palette.colorFor(block.slot.courseCode);
    final warning = _incompleteWarningFor(block.slot);
    final clashPulse = laneCount > 1 && !widget.isForExport ? _pulse : null;

    final faded = widget.fadedSections.contains(block.sectionKey);
    final id = _GridKeys.idOf(block);

    return RepaintBoundary(
      child: Opacity(
      opacity: faded ? 0.35 : 1,
      child: ValueListenableBuilder<_GridFocus>(
      valueListenable: _focus,
      builder: (context, focus, _) {
        final isHovered = focus.hoveredKey == block.sectionKey;
        final isSelected = focus.selectedKey == block.sectionKey || widget.changed.contains(block.sectionKey) || SwapHighlight.tagOf(context, block) != null;
        return SwapHighlight.anchor(context, block, _BlockCard(
          key: ValueKey('block-${block.sectionKey}-${block.startHour}'),
          block: block,
          accent: accent,
          width: width,
          height: height,
          isHovered: isHovered,
          isSelected: isSelected,
          isTouch: _isTouch,
          isForExport: widget.isForExport,
          textScaler: _textScaler,
          visibleFields: widget.visibleFields,
          incompleteWarning: warning,
          clashPulse: clashPulse,
          sharesCell: laneCount > 1,
          isOpen: isOpen,
          isUpNext: id == _upNext,
          isGhostSource: focus.ghostKey == block.sectionKey,
          isQuiet:
              focus.ghostKey != null && focus.ghostKey != block.sectionKey,
          onAlternatives: _canGhost ? () => _toggleGhosts(block) : null,
          onEnter: () => _focus.value = _focus.value.copyWith(hoveredKey: block.sectionKey),
          onExit: () {
            if (_focus.value.hoveredKey == block.sectionKey) {
              _focus.value = _focus.value.copyWith(clearHovered: true);
            }
          },
          showsFocus: focus.focusedId == id,
          focus: (child) => _BlockFocus(
            id: id,
            nodes: _nodes,
            skip: id != (_nodes.containsKey(_lastFocused) ? _lastFocused : _firstId),
            onKey: (event) => _onBlockKey(block, event),
            onFocus: (on) {
              // The one losing it is told after the one gaining it.
              if (!on && _focus.value.focusedId != id) return;
              // Chrome drops the keyboard when the screen reader's elements
              // move, as they do when the details open. Take it back.
              final manager = FocusManager.instance;
              if (!on && manager.primaryFocus == manager.rootScope) {
                _nodes[id]?.requestFocus();
              }
              if (on) _lastFocused = id;
              final ring = on && !_pressed;
              _focus.value = _focus.value.copyWith(
                focusedId: ring ? id : null,
                clearFocused: !ring,
              );
              _pressed = false;
            },
            child: child,
          ),
          onMenu: widget.onBlockMenu == null
              ? null
              : (at) => widget.onBlockMenu!(
                    block, at, _canGhost ? () => _toggleGhosts(block) : null),
          onTap: () {
            if (!_isTouch && _nodes[id]?.hasFocus == false) {
              _pressed = true;
              _nodes[id]!.requestFocus();
            }
            _press(block);
          },
          onDragCancel: () => _selectSection(null),
          onRemove: widget.onRemoveSection == null
              ? null
              : () => widget.onRemoveSection!(block.slot.courseCode, block.slot.sectionId),
        ));
      },
      ),
      ),
    );
  }

  String? _incompleteWarningFor(TimetableSlot slot) {
    final matches = widget.incompleteSelectionWarnings
        .where(
          (warning) =>
              warning.startsWith('${slot.courseCode} has') ||
              warning.startsWith('${slot.courseCode} ${slot.sectionId} '),
        )
        .toList();
    return matches.isEmpty ? null : matches.join('\n');
  }
}

DayOfWeek? _todayOfWeek(DateTime now) => switch (now.weekday) {
  DateTime.monday => DayOfWeek.M,
  DateTime.tuesday => DayOfWeek.T,
  DateTime.wednesday => DayOfWeek.W,
  DateTime.thursday => DayOfWeek.Th,
  DateTime.friday => DayOfWeek.F,
  DateTime.saturday => DayOfWeek.S,
  _ => null,
};

// ── Supporting types ────────────────────────────────────────────────────────

class _GridFocus {
  const _GridFocus({this.hoveredKey, this.selectedKey, this.ghostKey, this.focusedId});

  final String? hoveredKey;
  final String? selectedKey;

  /// Section whose alternative sections are drawn as ghosts.
  final String? ghostKey;

  /// The one class the keyboard is on, by [_GridKeys.idOf].
  final String? focusedId;

  _GridFocus copyWith({
    String? hoveredKey,
    String? selectedKey,
    String? ghostKey,
    String? focusedId,
    bool clearFocused = false,
    bool clearHovered = false,
    bool clearSelected = false,
    bool clearGhost = false,
  }) {
    return _GridFocus(
      hoveredKey: clearHovered ? null : (hoveredKey ?? this.hoveredKey),
      selectedKey: clearSelected ? null : (selectedKey ?? this.selectedKey),
      ghostKey: clearGhost ? null : (ghostKey ?? this.ghostKey),
      focusedId: clearFocused ? null : (focusedId ?? this.focusedId),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is _GridFocus &&
      other.hoveredKey == hoveredKey &&
      other.selectedKey == selectedKey &&
      other.ghostKey == ghostKey &&
      other.focusedId == focusedId;

  @override
  int get hashCode => Object.hash(hoveredKey, selectedKey, ghostKey, focusedId);
}

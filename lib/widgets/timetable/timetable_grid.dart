import 'swap_highlight.dart';
import 'week_tools.dart';
import 'dart:async';
import 'dart:math' show max, min;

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
import 'section_drag.dart';
import 'timetable_blocks.dart';
import 'timetable_ghosts.dart';
import 'week_keys.dart';

part 'grid_geometry.dart';
part 'grid_block_card.dart';
part 'grid_keys.dart';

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
  });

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
        }
      });
    }
  }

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

  /// Highlights every block of a section, and stays after the dialog closes.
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
      ...?_preview?.course.sections,
      if (source != null) ..._alternativesFor(source),
    ];
    if (drawn.isNotEmpty) {
      final entries = drawn.expand((s) => s.schedule);
      final lastHour = entries
          .expand((e) => e.hours)
          .where((h) => h <= TimetableBlockMap.lastHour)
          .fold(hours.last, max);
      final lastDay = entries
          .expand((e) => e.days)
          .fold(days.last.index, (last, d) => max(last, d.index));
      hours = [for (var h = hours.first; h <= lastHour; h++) h];
      days = DayOfWeek.values.sublist(0, lastDay + 1);
    }

    // Larger text needs a wider gutter and taller rows.
    final scale = _textScaler.scale(1.0).clamp(1.0, 1.6);

    final columnCount = vertical ? days.length : hours.length;
    final rowCount = vertical ? hours.length : days.length;

    // A phone shows all six days at once, so its hours take less room too. So
    // does each of four weeks compared on a laptop.
    final phone =
        widget.size == TimetableSize.fit &&
        vertical &&
        (_isTouch || constraints.maxWidth < 72 * 6 + TimetableGrid._verticalLeadWidth);
    final leadWidth =
        (phone ? 42.0 : vertical ? TimetableGrid._verticalLeadWidth : 78.0) * scale;
    final headerHeight = (vertical ? 42.0 : 50.0) * scale;

    final maxRow = vertical ? 132.0 : 168.0;
    double row;
    if (widget.size == TimetableSize.fit &&
        !widget.isForExport &&
        constraints.maxHeight.isFinite &&
        rowCount > 0) {
      row = (constraints.maxHeight - headerHeight) / rowCount;
    } else {
      row = (widget.size.fixedRowHeight ?? 84.0) * scale;
      if (!vertical) row *= 1.2; // A day row holds a whole day's worth of blocks.
    }
    row = row.clamp(34.0, maxRow);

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
        columnExtent:
            TimetableGrid.exportColumnExtent(row) * (vertical ? lanes : 1),
        rowExtent: row,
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

    var column = columnCount == 0 ? minColumn : available / columnCount;
    var needsHorizontalScroll = false;
    if (column < minColumn) {
      column = minColumn;
      needsHorizontalScroll = true;
    }

    return _GridGeometry(
      vertical: vertical,
      hours: hours,
      days: days,
      leadWidth: leadWidth,
      headerHeight: headerHeight,
      columnExtent: column,
      rowExtent: row,
      needsHorizontalScroll: needsHorizontalScroll,
    );
  }

  // ── Chrome ────────────────────────────────────────────────────────────────

  Widget _buildHeaderRow(BuildContext context, _GridGeometry geo) {
    final scheme = Theme.of(context).colorScheme;
    final labels = geo.vertical
        ? [for (final day in geo.days) _dayHeader(context, day, geo)]
        : [for (final hour in geo.hours) _hourHeader(context, hour, geo)];

    final cells = Row(
      children: [
        for (final label in labels) SizedBox(width: geo.columnExtent, child: label),
      ],
    );

    return Container(
      height: geo.headerHeight,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: scheme.outline.withValues(alpha: 0.25)),
        ),
      ),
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

  Widget _dayHeader(BuildContext context, DayOfWeek day, _GridGeometry geo) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = !widget.isForExport && day == _todayOfWeek(_today);
    // Full day names need roughly 80 px; below that they truncate to noise.
    final abbreviated = geo.columnExtent < 104;
    return Center(
      child: Text(
        getDayName(day, abbreviated: abbreviated),
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: _textScaler.scale(geo.columnExtent < 92 ? 12.0 : 13.5),
          fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
          color: isToday ? scheme.primary : scheme.onSurface.withValues(alpha: 0.75),
          letterSpacing: 0.2,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  Widget _hourHeader(BuildContext context, int hour, _GridGeometry geo) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            ScheduleConstants.hourLabels[hour] ?? '',
            textScaler: TextScaler.noScaling,
            style: AppDesign.tabular(TextStyle(
              fontSize: _textScaler.scale(12.0),
              fontWeight: FontWeight.w600,
              color: scheme.onSurface.withValues(alpha: 0.75),
            )),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            'H$hour',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: _textScaler.scale(9.5),
              color: scheme.onSurfaceVariant,
            ),
            maxLines: 1,
          ),
        ],
      ),
    );
  }

  Widget _buildLeadColumn(BuildContext context, _GridGeometry geo) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: geo.leadWidth,
      child: Column(
        children: [
          for (final index in List.generate(geo.rowCount, (i) => i))
            SizedBox(
              height: geo.rowExtent,
              child: Center(
                child: geo.vertical
                    ? _hourLabel(context, geo.hours[index], geo, scheme)
                    : Text(
                        getDayName(geo.days[index], abbreviated: true),
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: _textScaler.scale(12.5),
                          fontWeight: FontWeight.w600,
                          color: geo.days[index] == _todayOfWeek(_today) && !widget.isForExport
                              ? scheme.primary
                              : scheme.onSurface.withValues(alpha: 0.7),
                        ),
                      ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _hourLabel(
    BuildContext context,
    int hour,
    _GridGeometry geo,
    ColorScheme scheme,
  ) {
    final showHourNumber = geo.rowExtent >= 52;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          ScheduleConstants.hourLabels[hour] ?? '',
          textScaler: TextScaler.noScaling,
          style: AppDesign.tabular(TextStyle(
            fontSize: _textScaler.scale(11.5),
            fontWeight: FontWeight.w600,
            color: scheme.onSurface.withValues(alpha: 0.7),
          )),
          maxLines: 1,
        ),
        if (showHourNumber)
          Text(
            'H$hour',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontSize: _textScaler.scale(9.5),
              color: scheme.onSurfaceVariant,
            ),
            maxLines: 1,
          ),
      ],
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
        _buildLeadColumn(context, geo),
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
    final todayIndex = _todayColumnIndex(geo);

    return SizedBox(
      width: geo.bodyWidth,
      height: geo.bodyHeight,
      child: Stack(
        children: [
          if (todayIndex != null)
            Positioned(
              left: geo.vertical ? todayIndex * geo.columnExtent : 0,
              top: geo.vertical ? 0 : todayIndex * geo.rowExtent,
              width: geo.vertical ? geo.columnExtent : geo.bodyWidth,
              height: geo.vertical ? geo.bodyHeight : geo.rowExtent,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.045),
                ),
              ),
            ),
          Positioned.fill(child: RepaintBoundary(child:CustomPaint(
            painter:_GridLinesPainter(columnExtent:geo.columnExtent,rowExtent:geo.rowExtent,
              columnCount:geo.columnCount,rowCount:geo.rowCount,color:scheme.outline.withValues(alpha:.14))))),
          if (!widget.isForExport && WeekTools.of(context)!=null && _ghostKey.value==null)
            ...emptyCells(context,geo.days,geo.hours,geo.vertical,geo.columnExtent,geo.rowExtent),
          // Under the classes, or it strikes through their names.
          if (!widget.isForExport)
            _NowIndicator(
              now: widget.now,
              geo: geo,
              color: scheme.error.withValues(alpha: 0.7),
            ),
          if (geo.vertical)
            Row(
              children: [
                for (final day in geo.days)
                  SizedBox(
                    width: geo.columnExtent,
                    child: _dayBlocks(context, blocks, geo, day),
                  ),
              ],
            )
          else
            Column(
              children: [
                for (final day in geo.days)
                  SizedBox(
                    height: geo.rowExtent,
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
    if (!_canGhost) return _layBlocks(context, blocks.laidOutFor(day), geo);
    return ValueListenableBuilder<String?>(
      valueListenable: _ghostKey,
      builder: (context, key, _) => key == null
          ? _layBlocks(context, blocks.laidOutFor(day), geo)
          : _layWithGhosts(context, blocks, geo, day),
    );
  }

  Widget _layBlocks(
    BuildContext context,
    List<LaidOutBlock> laidOut,
    _GridGeometry geo, {
    Map<CourseBlock, Widget> instead = const {},
  }) {
    final firstHour = geo.hours.first;
    final lastHour = geo.hours.last;
    final children = <Widget>[];

    for (final laid in laidOut) {
      final block = laid.block;
      if (block.startHour < firstHour || block.startHour > lastHour) continue;
      final rect = _rectOf(laid, geo);
      children.add(Positioned.fromRect(
        // A class being dragged keeps its place when other sections appear.
        key: ValueKey(
          '${instead.containsKey(block) ? 'instead' : 'at'}-${block.sectionKey}-${block.startHour}-${block.endHour}',
        ),
        rect: rect,
        child: instead[block] ??
            _slideIn(block, _buildBlock(context, block, rect.width, rect.height, laid.laneCount)),
      ));
    }
    // A class arriving from another day crosses this one's edge.
    return Stack(clipBehavior: Clip.none, children: children);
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
      return _layBlocks(context, blocks.laidOutFor(day), geo);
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
    if (byTime.isEmpty) return _layBlocks(context, blocks.laidOutFor(day), geo);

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
    int laneCount,
  ) {
    final accent = widget.palette.colorFor(block.slot.courseCode);
    final warning = _incompleteWarningFor(block.slot.courseCode);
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
        final isSelected = focus.selectedKey == block.sectionKey || SwapHighlight.tagOf(context, block) != null;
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

  String? _incompleteWarningFor(String courseCode) {
    final matches = widget.incompleteSelectionWarnings
        .where((warning) => warning.startsWith(courseCode))
        .toList();
    return matches.isEmpty ? null : matches.join('\n');
  }

  // ── Today / now ───────────────────────────────────────────────────────────

  int? _todayColumnIndex(_GridGeometry geo) {
    if (widget.isForExport) return null;
    final today = _todayOfWeek(_today);
    if (today == null) return null;
    final index = geo.days.indexOf(today);
    return index < 0 ? null : index;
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

/// The current-time rule. Owns its own ticker so advancing it repaints only
/// this line, not the grid of course blocks behind it.
class _NowIndicator extends StatefulWidget {
  const _NowIndicator({required this.geo, required this.color, required this.now});

  final DateTime Function() now;

  final _GridGeometry geo;
  final Color color;

  @override
  State<_NowIndicator> createState() => _NowIndicatorState();
}

class _NowIndicatorState extends State<_NowIndicator> {
  late Timer _ticker;
  late DateTime _now;

  @override
  void initState() {
    super.initState();
    _now = widget.now();
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() => _now = widget.now());
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  /// Distance along the hour axis for the current time, or null when outside
  /// teaching hours. Hour 1 starts at 08:00.
  double? _offset() {
    final geo = widget.geo;
    final today = _todayOfWeek(_now);
    if (today == null || !geo.days.contains(today)) return null;

    final minutesSinceFirstHour = (_now.hour * 60 + _now.minute) - 8 * 60;
    if (minutesSinceFirstHour < 0) return null;

    final hoursElapsed = minutesSinceFirstHour / 60.0;
    if (hoursElapsed > geo.hours.length) return null;

    return hoursElapsed * (geo.vertical ? geo.rowExtent : geo.columnExtent);
  }

  @override
  Widget build(BuildContext context) {
    final offset = _offset();
    if (offset == null) return const SizedBox.shrink();
    final geo = widget.geo;
    final today = _todayOfWeek(_now);
    final todayIdx = today == null ? -1 : geo.days.indexOf(today);
    const dotSize = 7.0;
    return Positioned(
      top: geo.vertical ? offset - dotSize / 2 : 0,
      left: geo.vertical ? 0 : offset - dotSize / 2,
      width: geo.vertical ? geo.bodyWidth : dotSize,
      height: geo.vertical ? dotSize : geo.bodyHeight,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: geo.vertical ? (dotSize - 1.5) / 2 : 0,
                left: geo.vertical ? 0 : (dotSize - 1.5) / 2,
                width: geo.vertical ? geo.bodyWidth : 1.5,
                height: geo.vertical ? 1.5 : geo.bodyHeight,
                child: DecoratedBox(
                  decoration: BoxDecoration(color: widget.color),
                ),
              ),
              if (todayIdx >= 0)
                Positioned(
                  left: geo.vertical
                      ? todayIdx * geo.columnExtent - dotSize / 2 + 1
                      : 0,
                  top: geo.vertical
                      ? 0
                      : todayIdx * geo.rowExtent - dotSize / 2 + 1,
                  width: dotSize,
                  height: dotSize,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: widget.color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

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

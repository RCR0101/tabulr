import 'common/app_dialog.dart';
import 'timetable/swap_highlight.dart';
import 'common/section_actions.dart';
import 'app_destinations.dart';
import 'exam_dates_widget.dart' show shortExamTime;
import '../services/data/student_features.dart';
import '../services/ui/toast_service.dart';
import '../screens/person_screen.dart';
import '../services/core/timetable_editor_controller.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/credit_mix.dart';
import '../services/core/clash_detector.dart';
import '../services/data/academic_calendar_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../models/timetable.dart';
import '../models/academic_calendar_event.dart';
import '../models/export_options.dart';
import '../models/timetable_display.dart';
import '../services/ui/responsive_service.dart';
import '../utils/calendar_period.dart';
import '../utils/datetime_utils.dart';
import 'timetable/course_palette.dart';
import 'common/tabulr_mark.dart';
import 'common/app_menu_choice.dart';
import 'common/app_notice.dart';
import 'week_print.dart';
import 'course_exam_actions.dart';
import 'common/tabulr_surface.dart';
import 'timetable/schedule_rows.dart' show sectionLabel;
import 'timetable/timetable_agenda.dart';
import 'timetable/timetable_day_view.dart';
import 'timetable/timetable_blocks.dart';
import 'timetable/timetable_grid.dart';
import 'timetable/block_menu.dart';
import 'timetable/week_keys.dart';
import 'timetable/week_tools.dart';

export '../models/timetable_display.dart';

import '../utils/design_constants.dart';
import '../models/app_theme.dart';

part 'timetable_export.dart';
part 'class_details.dart';
part 'timetable_toolbar.dart';

class TimetableWidget extends StatefulWidget {
  final List<TimetableSlot> timetableSlots;
  final List<String> incompleteSelectionWarnings;
  final Function(String courseCode, String sectionId)? onRemoveSection;

  /// Takes off the lecture, lab and tutorial together.
  final void Function(String courseCode)? onRemoveCourse;
  final TimetableSize size;
  final Function(TimetableSize)? onSizeChanged;

  /// What the timetable counts in, and the callback for switching it. Null in
  /// read-only and export renders, where the control is hidden.
  final CreditBasis? creditBasis;
  final Function(CreditBasis)? onCreditBasisChanged;
  final TimetableLayout layout;
  final Function(TimetableLayout)? onLayoutChanged;
  final bool isForExport;

  /// Shows the grid without the editing toolbar. Unlike [isForExport], it stays
  /// responsive.
  final bool readOnly;
  final GlobalKey? tableKey;
  final VoidCallback? onAutoLoadCDCs;

  /// Takes every course off the week.
  final VoidCallback? onClear;
  final ExportOptions? exportOptions;
  final List<Course>? availableCourses;
  final String? campusCode;
  final List<SelectedSection>? selectedSections;

  /// Switch a course to another section of the same kind, from the grid's
  /// long-press "other sections" ghosts. Null hides the affordance.
  final Function(String courseCode, String sectionId)? onSwitchSection;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onShowStats;

  /// The editor's bypass state, shown in the toolbar's settings menu.
  final bool allowExamClash;
  final bool allowSectionClash;
  final bool allowCreditBypass;

  /// Current credit load, for the credit row's "over limit" status line.
  final double? currentCredits;

  /// Called when a bypass switch flips; false when the editor refuses because
  /// the clash is still on the grid.
  final bool Function(TimetableBypass bypass, bool allowed)? onBypassChanged;

  const TimetableWidget({
    super.key,
    required this.timetableSlots,
    this.incompleteSelectionWarnings = const [],
    this.onRemoveSection,
    this.onRemoveCourse,
    this.size = TimetableSize.medium,
    this.onSizeChanged,
    this.creditBasis,
    this.onCreditBasisChanged,
    this.layout = TimetableLayout.vertical,
    this.onLayoutChanged,
    this.isForExport = false,
    this.readOnly = false,
    this.tableKey,
    this.onAutoLoadCDCs,
    this.onClear,
    this.exportOptions,
    this.availableCourses,
    this.campusCode,
    this.selectedSections,
    this.onSwitchSection,
    this.onUndo,
    this.onRedo,
    this.canUndo = false,
    this.canRedo = false,
    this.onShowStats,
    this.allowExamClash = false,
    this.allowSectionClash = false,
    this.allowCreditBypass = false,
    this.currentCredits,
    this.onBypassChanged,
    this.fadedSections = const {},
    this.changed = const {},
    this.formerly,
    this.roomFor = const [],
    this.comparisonPalette,
    this.followsToday = false,
    this.clashSpot,
    this.keys,
  });

  /// The editor's keys, for the week and its details panel.
  final WeekKeys? keys;

  /// The clash to show; each new value scrolls to it.
  final ValueListenable<ClashSpot?>? clashSpot;

  /// Shows today's current and next class. Only for a timetable of this
  /// semester, being used.
  final bool followsToday;

  /// "code-section" keys drawn faintly on the grid.
  final Set<String> fadedSections;

  /// See [TimetableGrid.changed], [TimetableGrid.formerly] and
  /// [TimetableGrid.roomFor].
  final Set<String> changed;
  final (String, List<TimetableSlot>)? formerly;
  final List<TimetableSlot> roomFor;
  final CoursePalette? comparisonPalette;

  /// In the order they are listed. Days as rows need twelve columns, which no
  /// phone has room for.
  static List<TimetableLayout> layoutsFor(BuildContext context) =>
      !ResponsiveService.isDesktop(context)
          ? [
            if (ResponsiveService.isMobile(context)) TimetableLayout.day,
            TimetableLayout.vertical,
            TimetableLayout.agenda,
          ]
          : const [
            TimetableLayout.horizontal,
            TimetableLayout.vertical,
            TimetableLayout.agenda,
          ];

  @override
  State<TimetableWidget> createState() => _TimetableWidgetState();
}

class _TimetableWidgetState extends State<TimetableWidget> {
  /// The grid crops to the hours and days that actually hold classes; this
  /// restores the full Monday–Saturday, 8 AM–7:50 PM week.
  bool _showAllHours = false;

  /// Remembered so the Fit button can toggle back to whatever density the user
  /// had chosen rather than to a hardcoded default.
  TimetableSize _lastFixedSize = TimetableSize.medium;
  CourseBlock? _inspectedBlock;

  /// Kept until the side panel has closed, so it doesn't empty first.
  CourseBlock? _lastInspected;

  @override
  void initState() {
    super.initState();
    if (widget.size != TimetableSize.fit) _lastFixedSize = widget.size;
    widget.keys?.addListener(_onKey);
    _loadCalendar();
  }

  /// Null until read: until then, nothing is said to be on now.
  List<AcademicCalendarEvent>? _calendar;
  bool _askedCalendar = false;

  Future<void> _loadCalendar() async {
    if (!widget.followsToday || _askedCalendar) return;
    _askedCalendar = true;
    final events = await AcademicCalendarService().load();
    if (mounted) setState(() => _calendar = events);
  }

  /// By the same rule as the calendar page.
  bool _hasClassOn(DateTime day) {
    final events = _calendar;
    final config = ConfigService();
    if (!widget.followsToday || events == null || !config.hasSavedDates) return false;
    final date = DateUtils.dateOnly(day);
    return calendarPeriodForDate(
              date,
              midsemStart: config.midsemStart,
              midsemEnd: config.midsemEnd,
              endsemStart: config.endsemStart,
              endsemEnd: config.endsemEnd,
            ) ==
            CalendarPeriod.classes &&
        hasClassOn(
          events,
          date,
          semesterStart: config.semesterStart,
          semesterEnd: config.semesterEnd,
        );
  }

  @override
  void dispose() {
    widget.keys?.removeListener(_onKey);
    super.dispose();
  }

  void _onKey() {
    if (widget.keys?.last == WeekKey.dismiss && _inspectedBlock != null) {
      setState(() => _inspectedBlock = null);
    }
  }

  /// The details follow a class to its new section, and close when it goes.
  void _followInspected() {
    final open = _inspectedBlock;
    if (open == null || open.slot.sectionId.isEmpty) return;
    final blocks = TimetableBlockMap.fromSlots(widget.timetableSlots);
    final sameKind = [
      for (final day in DayOfWeek.values)
        for (final b in blocks.blocksFor(day))
          if (b.slot.courseCode == open.slot.courseCode &&
              b.slot.sectionId.startsWith(open.slot.sectionId[0]))
            b,
    ];
    if (sameKind.any((b) => b.sectionKey == open.sectionKey)) return;
    _inspectedBlock = sameKind.firstOrNull;
    // Null for a sheet, which has its own copy.
    if (_inspectedBlock != null && _lastInspected != null) _lastInspected = _inspectedBlock;
  }

  @override
  void didUpdateWidget(TimetableWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.keys != widget.keys) {
      oldWidget.keys?.removeListener(_onKey);
      widget.keys?.addListener(_onKey);
    }
    _followInspected();
    _loadCalendar();
    if (widget.size != TimetableSize.fit) _lastFixedSize = widget.size;
  }

  bool get _isMobile {
    if (widget.isForExport) return false;
    return ResponsiveService.isMobile(context) ||
        ResponsiveService.isTablet(context);
  }

  /// Agenda has no rows or columns to size, so the density and hour controls
  /// are hidden rather than left inert.
  bool get _isAgenda =>
      (widget.layout == TimetableLayout.agenda ||
          widget.layout == TimetableLayout.day) &&
      !widget.isForExport;

  /// Export renders every field unless the export dialog says otherwise.
  Set<TimetableField> get _visibleFields {
    final options = widget.exportOptions;
    if (options == null) return TimetableField.values.toSet();
    return {
      if (options.showCourseCode) TimetableField.courseCode,
      if (options.showCourseTitle) TimetableField.courseTitle,
      if (options.showSectionId) TimetableField.sectionId,
      if (options.showInstructor) TimetableField.instructor,
      if (options.showRoom) TimetableField.room,
    };
  }

  void _toggleFit() {
    final onSizeChanged = widget.onSizeChanged;
    if (onSizeChanged == null) return;
    ResponsiveService.triggerSelectionFeedback(context);
    onSizeChanged(
      widget.size == TimetableSize.fit ? _lastFixedSize : TimetableSize.fit,
    );
  }

  /// Units or contact hours, for the whole timetable.
  Widget _buildBasisToggle(BuildContext context, {bool compact = false}) {
    final scheme = Theme.of(context).colorScheme;
    final current = widget.creditBasis ?? CreditBasis.units;

    // One tooltip per segment, so each explains itself and not the current
    // choice.
    return SegmentedButton<CreditBasis>(
      // Compact shows only the icons, so the tooltips carry the meaning.
      segments: [
        ButtonSegment(
          value: CreditBasis.units,
          label: compact ? null : const Text('Units'),
          icon: const Icon(Icons.workspace_premium_outlined, size: 15),
          tooltip: 'Units: 2025 batch and earlier',
        ),
        ButtonSegment(
          value: CreditBasis.hours,
          label: compact ? null : const Text('Credit hours'),
          icon: const Icon(Icons.schedule_outlined, size: 15),
          tooltip: 'Credit hours: 2026 batch onwards',
        ),
      ],
      selected: {current},
      showSelectedIcon: false,
      onSelectionChanged: (s) {
        ResponsiveService.triggerSelectionFeedback(context);
        widget.onCreditBasisChanged?.call(s.first);
      },
      style: ButtonStyle(
        // As tall as the controls beside it.
        minimumSize: WidgetStatePropertyAll(
          Size(0, ResponsiveService.getTouchTargetSize(context)),
        ),
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: WidgetStateProperty.all(
          EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
        ),
        textStyle: WidgetStatePropertyAll(Theme.of(context).textTheme.labelLarge),
        side: WidgetStateProperty.all(
          BorderSide(color: scheme.outline.withValues(alpha: 0.5)),
        ),
      ),
    );
  }

  // ── Toolbar ───────────────────────────────────────────────────────────────

  /// Density, plus the "show all hours" escape hatch. Fit is listed first
  /// because seeing the whole week at once is the common request.
  Widget _buildDensityMenu(BuildContext context, {required bool compact}) {
    const sizes = [
      TimetableSize.fit,
      TimetableSize.compact,
      TimetableSize.medium,
      TimetableSize.large,
      TimetableSize.extraLarge,
    ];

    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.buttonBorderRadius(context),
      enabled: widget.onSizeChanged != null,
      tooltip: 'Row height',
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      onSelected: (value) {
        if (value == '_all_hours') {
          setState(() => _showAllHours = !_showAllHours);
          return;
        }
        final size = TimetableSize.values.firstWhere((s) => s.name == value);
        ResponsiveService.triggerSelectionFeedback(context);
        widget.onSizeChanged?.call(size);
      },
      itemBuilder:
          (context) => [
            for (final size in sizes)
              AppMenuChoice(
                value: size.name,
                label: size.label,
                icon: _sizeIcon(size),
                height: ResponsiveService.getTouchTargetSize(context),
                selected: size == widget.size,
              ),
            const PopupMenuDivider(),
            PopupMenuItem(
              value: '_all_hours',
              height: ResponsiveService.getTouchTargetSize(context),
              child: Row(
                children: [
                  Icon(
                    _showAllHours
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 16,
                  ),
                  const SizedBox(width: 10),
                  const Text('Every day and hour, full size'),
                ],
              ),
            ),
          ],
      child: _toolbarChip(
        context,
        compact: compact,
        icon: _sizeIcon(widget.size),
        label: compact ? null : widget.size.label,
        trailing: Icons.arrow_drop_down,
      ),
    );
  }

  // ── Bypass menu ───────────────────────────────────────────────────────────

  /// Clashes among the current selection. Empty when the caller gave no data to
  /// compute them.
  List<ClashWarning> get _currentWarnings {
    final sections = widget.selectedSections;
    final courses = widget.availableCourses;
    if (sections == null || courses == null || sections.length < 2) {
      return const [];
    }
    return ClashDetector.detectClashes(sections, courses);
  }

  /// "N courses clashing" for the menu's status line, or null when clean.
  String? _clashStatus(bool Function(ClashWarning) matches) {
    final count =
        _currentWarnings
            .where(matches)
            .expand((w) => w.conflictingCourses)
            .toSet()
            .length;
    return count == 0 ? null : '$count course${count != 1 ? 's' : ''} clashing';
  }

  String? get _examClashStatus => _clashStatus(
    (w) => w.type == ClashType.midSemExam || w.type == ClashType.endSemExam,
  );
  String? get _sectionClashStatus =>
      _clashStatus((w) => w.type == ClashType.regularClass);

  /// The credit row's status line, shown only while over this basis's cap.
  String? get _creditStatus {
    final credits = widget.currentCredits;
    final basis = widget.creditBasis ?? CreditBasis.units;
    final cap = capFor(basis);
    if (credits == null || credits <= cap) return null;
    final fmt =
        credits == credits.roundToDouble()
            ? credits.toInt()
            : credits.toStringAsFixed(1);
    return '$fmt/${cap.toInt()} ${basis.label}, over limit';
  }

  /// The bypass switches, in a popup. A dot on the icon shows when any is on.
  Widget _buildBypassMenu(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final anyActive =
        widget.allowExamClash ||
        widget.allowSectionClash ||
        widget.allowCreditBypass;

    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      tooltip: 'Allow clashes or extra units',
      itemBuilder:
          (context) => [
            _bypassItem(
              context,
              TimetableBypass.examClash,
              'Allow exam clashes',
            ),
            _bypassItem(
              context,
              TimetableBypass.sectionClash,
              'Allow section clashes',
            ),
            _bypassItem(
              context,
              TimetableBypass.creditLimit,
              'Allow going over the unit limit',
            ),
          ],
      icon: Badge(
        isLabelVisible: anyActive,
        smallSize: 8,
        backgroundColor: scheme.error,
        child: Icon(
          Icons.tune,
          size: ResponsiveService.getAdaptiveIconSize(context, 20),
        ),
      ),
    );
  }

  PopupMenuItem<String> _bypassItem(
    BuildContext context,
    TimetableBypass bypass,
    String title,
  ) {
    final scheme = Theme.of(context).colorScheme;
    // The switch's position while the menu is open; the prop doesn't update
    // until it is reopened.
    bool? optimistic;
    return PopupMenuItem<String>(
      // Disabled so tapping the row doesn't close the menu.
      enabled: false,
      child: StatefulBuilder(
        builder: (context, setMenuState) {
          final propValue = switch (bypass) {
            TimetableBypass.examClash => widget.allowExamClash,
            TimetableBypass.sectionClash => widget.allowSectionClash,
            TimetableBypass.creditLimit => widget.allowCreditBypass,
          };
          final value = optimistic ?? propValue;
          final status = switch (bypass) {
            TimetableBypass.examClash => _examClashStatus,
            TimetableBypass.sectionClash => _sectionClashStatus,
            TimetableBypass.creditLimit => _creditStatus,
          };
          return Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (status != null)
                      Text(
                        status,
                        style: TextStyle(fontSize: 11, color: scheme.error),
                      ),
                  ],
                ),
              ),
              Switch(
                value: value,
                onChanged: (v) {
                  final accepted =
                      widget.onBypassChanged?.call(bypass, v) ?? false;
                  if (accepted) setMenuState(() => optimistic = v);
                  // Refused: the switch stays put and the editor's toast says
                  // why.
                },
              ),
            ],
          );
        },
      ),
    );
  }

  List<TimetableLayout> get _layouts => TimetableWidget.layoutsFor(context);

  Widget _buildLayoutMenu(BuildContext context, {required bool compact}) {
    final layouts = _layouts;
    return PopupMenuButton<TimetableLayout>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.buttonBorderRadius(context),
      enabled: widget.onLayoutChanged != null,
      tooltip: 'Layout',
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      onSelected: (layout) {
        ResponsiveService.triggerSelectionFeedback(context);
        widget.onLayoutChanged?.call(layout);
      },
      itemBuilder:
          (context) => [
            for (final layout in layouts)
              AppMenuChoice(
                value: layout,
                label: layout.label,
                icon: _layoutIcon(layout),
                height: ResponsiveService.getTouchTargetSize(context),
                selected: layout == widget.layout,
              ),
          ],
      child: _toolbarChip(
        context,
        compact: compact,
        icon: _layoutIcon(widget.layout),
        label: compact ? null : widget.layout.label,
        trailing: Icons.arrow_drop_down,
      ),
    );
  }

  Widget _toolbarChip(
    BuildContext context, {
    required bool compact,
    required IconData icon,
    String? label,
    IconData? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: BoxConstraints(
        minHeight: ResponsiveService.getTouchTargetSize(context),
        minWidth: ResponsiveService.getTouchTargetSize(context),
      ),
      padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: AppDesign.buttonBorderRadius(context),
        border: Border.all(color: scheme.outline.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: ResponsiveService.getAdaptiveIconSize(context, 16)),
          if (label != null) ...[
            const SizedBox(width: 7),
            Text(
              label,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
          if (trailing != null) ...[
            const SizedBox(width: 2),
            Icon(
              trailing,
              size: ResponsiveService.getAdaptiveIconSize(context, 16),
            ),
          ],
        ],
      ),
    );
  }

  /// The whole week on screen, which is how it opens, or taller rows. In words
  /// where they fit.
  Widget _buildFitButton(BuildContext context, {required bool worded}) {
    final scheme = Theme.of(context).colorScheme;
    final isFit = widget.size == TimetableSize.fit;
    if (worded) {
      return Tooltip(
        message:
            isFit
                ? 'Back to ${_lastFixedSize.label}'
                : 'Fit whole week on screen',
        child: TextButton.icon(
          onPressed: widget.onSizeChanged == null ? null : _toggleFit,
          icon: Icon(isFit ? Icons.expand : Icons.fit_screen, size: 17),
          label: Text(isFit ? 'Taller rows' : 'Fit whole week'),
        ),
      );
    }
    return IconButton(
      onPressed: widget.onSizeChanged == null ? null : _toggleFit,
      icon: Icon(
        isFit ? Icons.close_fullscreen : Icons.fit_screen,
        size: ResponsiveService.getAdaptiveIconSize(context, 18),
      ),
      tooltip:
          isFit
              ? 'Back to ${_lastFixedSize.label}'
              : 'Fit whole week on screen',
      style: IconButton.styleFrom(
        backgroundColor: isFit ? scheme.primary.withValues(alpha: 0.12) : null,
        foregroundColor: isFit ? scheme.primary : null,
        side: BorderSide(
          color:
              isFit
                  ? scheme.primary.withValues(alpha: 0.4)
                  : scheme.outline.withValues(alpha: 0.3),
        ),
        minimumSize: Size(
          ResponsiveService.getTouchTargetSize(context),
          ResponsiveService.getTouchTargetSize(context),
        ),
      ),
    );
  }

  static IconData _sizeIcon(TimetableSize size) => switch (size) {
    TimetableSize.compact => Icons.view_compact,
    TimetableSize.medium => Icons.view_module,
    TimetableSize.large => Icons.view_comfortable,
    TimetableSize.extraLarge => Icons.view_agenda,
    TimetableSize.fit => Icons.fit_screen,
  };

  static IconData _layoutIcon(TimetableLayout layout) => switch (layout) {
    TimetableLayout.vertical => Icons.calendar_view_week,
    TimetableLayout.horizontal => Icons.view_stream,
    TimetableLayout.agenda => Icons.view_list,
    TimetableLayout.day => Icons.today_outlined,
  };

  List<Widget> _buildPrimaryControls({
    required bool compact,
    bool worded = true,
  }) => [
    if (widget.onUndo != null) ...[
      IconButton(
        onPressed: widget.canUndo ? widget.onUndo : null,
        icon: const Icon(Icons.undo_rounded, size: 19),
        tooltip: 'Undo',
        visualDensity: VisualDensity.compact,
      ),
      IconButton(
        onPressed: widget.canRedo ? widget.onRedo : null,
        icon: const Icon(Icons.redo_rounded, size: 19),
        tooltip: 'Redo',
        visualDensity: VisualDensity.compact,
      ),
      if (!_isMobile) SizedBox(
        height: 26,
        child: VerticalDivider(
          width: 14,
          color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.18),
        ),
      ),
    ],
    if (!_isAgenda) _buildFitButton(context, worded: worded),
    _buildLayoutMenu(context, compact: compact),
    if (!_isAgenda) _buildDensityMenu(context, compact: compact),
    if (widget.onCreditBasisChanged != null)
      _buildBasisToggle(context, compact: compact),
    if (widget.onBypassChanged != null) _buildBypassMenu(context),
  ];

  /// Undo, redo and the view, in words. Everything else is in the editor menu.
  Widget _buildPhoneBar(BuildContext context) => Row(
    children: [
      if (widget.onUndo != null) ...[
        IconButton(
          onPressed: widget.canUndo ? widget.onUndo : null,
          icon: const Icon(Icons.undo_rounded, size: 20),
          tooltip: 'Undo',
        ),
        IconButton(
          onPressed: widget.canRedo ? widget.onRedo : null,
          icon: const Icon(Icons.redo_rounded, size: 20),
          tooltip: 'Redo',
        ),
      ],
      const SizedBox(width: 4),
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          reverse: true,
          child: SegmentedButton<TimetableLayout>(
            showSelectedIcon: false,
            segments: [
              for (final layout in _layouts)
                ButtonSegment(value: layout, label: Text(layout.label)),
            ],
            selected: {
              _layouts.contains(widget.layout)
                  ? widget.layout
                  : TimetableLayout.vertical,
            },
            onSelectionChanged:
                widget.onLayoutChanged == null
                    ? null
                    : (picked) {
                      ResponsiveService.triggerSelectionFeedback(context);
                      widget.onLayoutChanged!(picked.first);
                    },
            style: ButtonStyle(
              visualDensity: VisualDensity.compact,
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 14),
              ),
              textStyle: WidgetStatePropertyAll(
                Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  Widget _buildAppBar() {
    if (widget.isForExport ||
        widget.readOnly ||
        // Only being looked at, so there is nothing to put in it.
        (_isMobile && widget.onLayoutChanged == null && widget.onUndo == null)) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;

    return Container(
      height: ResponsiveService.isShort(context) ? 44 : 54,
      padding: EdgeInsets.symmetric(horizontal: _isMobile ? 4 : 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          bottom: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: _isMobile ? _buildPhoneBar(context) : LayoutBuilder(
          builder: (context, constraints) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final fullBreakpoint =
                widget.onCreditBasisChanged == null ? 1160.0 : 1520.0;
            // Measured: the actions in words fit from here, and the fit button's
            // words too from a little wider. A 13-inch laptop has both.
            final mediumBreakpoint =
                widget.onCreditBasisChanged == null ? 670.0 : 790.0;
            final worded = constraints.maxWidth >=
                (mediumBreakpoint + 135) * scale.clamp(1, 1.25);
            final full =
                !_isMobile &&
                constraints.maxWidth >= fullBreakpoint * scale.clamp(1, 1.5);
            final medium =
                !_isMobile &&
                constraints.maxWidth >= mediumBreakpoint * scale.clamp(1, 1.25);
  
            if (full || medium) {
              // Scrolls only where large text leaves it no room.
              return Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 8,
                    children: [
                      ..._buildPrimaryControls(compact: !full, worded: full || worded),
                      ..._buildDirectActions(),
                    ],
                  ),
                ),
              );
            }

            return Row(
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      spacing: 8,
                      children: _buildPrimaryControls(
                        compact: true,
                        worded: false,
                      ),
                    ),
                  ),
                ),
                _buildOverflowMenu(),
              ],
            );
          },
        ),
      ),
    );
  }

  // Live previews can supply just slots, without the editor's saved swatches.
  Map<String, CourseSwatch> _previousSwatches = const {};

  CoursePalette _palette(BuildContext context) {
    final comparison = widget.comparisonPalette;
    if (comparison != null) return comparison;
    final sections = widget.selectedSections;
    final palette = CoursePalette.forSections(
      context,
      sections ?? const [],
      extraCodes: widget.timetableSlots.map((slot) => slot.courseCode),
      previous: sections == null ? _previousSwatches : const {},
      distinct: sections == null,
    );
    if (sections == null) _previousSwatches = palette.assignments;
    return palette;
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final palette = _palette(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildAppBar(),
        // On screen the grid fills the panel; for export it must size to its own
        // content so a long exam schedule is not clipped by the capture box.
        if (widget.isForExport)
          _buildExportSurface(context, palette)
        else
          Expanded(child: _buildScreenSurface(context, palette)),
      ],
    );
  }

  Widget _buildScreenSurface(BuildContext context, CoursePalette palette) {
    final showInspector =
        !widget.readOnly &&
        ResponsiveService.isDesktop(context) &&
        _inspectedBlock != null;
    final duration =
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 220);

    return ColoredBox(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration:
                    MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : AppDesign.motionFast,
                switchInCurve: AppDesign.curveStandard,
                switchOutCurve: Curves.easeInCubic,
                child: KeyedSubtree(
                  key: ValueKey('$_isAgenda-${widget.layout.name}'),
                  child: _buildCanvas(palette),
                ),
              ),
            ),
            AnimatedContainer(
              duration: duration,
              curve: Curves.easeOutCubic,
              width: showInspector ? 296 : 0,
              onEnd: () {
                if (_inspectedBlock == null) setState(() => _lastInspected = null);
              },
              clipBehavior: Clip.hardEdge,
              decoration: const BoxDecoration(),
              child: OverflowBox(
                // Beside the first hours, in line with the week.
                alignment: Alignment.topLeft,
                minWidth: 296,
                maxWidth: 296,
                // Nor by keyboard: its buttons go in the middle of a frame, and
                // focus looking for a place then finds one already gone.
                child: ExcludeFocus(
                  excluding: !showInspector,
                  child: IgnorePointer(
                  ignoring: !showInspector,
                  child: AnimatedOpacity(
                    opacity: showInspector ? 1 : 0,
                    duration: duration,
                    child:
                        _lastInspected == null
                            ? const SizedBox.shrink()
                            : Padding(
                              padding: const EdgeInsets.only(left: 12),
                              child: _buildBlockDetails(
                                _lastInspected!,
                                onClose:
                                    () => setState(() => _inspectedBlock = null),
                              ),
                            ),
                  ),
                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCanvas(CoursePalette palette) {
    final child = _layoutCanvas(palette);
    return widget.isForExport || widget.readOnly ? child :
        SwapHighlight(
          slots: widget.timetableSlots,
          spot: widget.clashSpot,
          child: child,
        );
  }

  Widget _layoutCanvas(CoursePalette palette) {
    if (widget.layout == TimetableLayout.day) {
      return TimetableDayView(
        slots: widget.timetableSlots,
        palette: palette,
        hasClassOn: _hasClassOn,
        incompleteSelectionWarnings: widget.incompleteSelectionWarnings,
        onSlotTap: _showBlockDetail,
        onRemoveSection: widget.onRemoveSection,
        // An empty timetable has its own card over this, with where to start.
        onFreeHour: widget.readOnly || (widget.selectedSections?.isEmpty ?? false)
            ? null
            : WeekTools.of(context)?.slot,
      );
    }
    if (_isAgenda) {
      return TimetableAgenda(
        slots: widget.timetableSlots,
        palette: palette,
        incompleteSelectionWarnings: widget.incompleteSelectionWarnings,
        onSlotTap: _showBlockDetail,
        onRemoveSection: widget.onRemoveSection,
        onBlockMenu: widget.readOnly
            ? null
            : (block, at) => _showBlockMenu(block, at, null),
      );
    }
    return RepaintBoundary(
      key: widget.tableKey,
      child: TimetableGrid(
        slots: widget.timetableSlots,
        layout: widget.layout,
        // A phone's week is the whole week; Day has the details.
        size:
            _isMobile
                ? TimetableSize.fit
                : widget.size,
        palette: palette,
        hasClassOn: _hasClassOn,
        // Side by side, two weeks need their days in the same places.
        opensDay:
            ResponsiveService.isMobile(context) && widget.comparisonPalette == null,
        showAllHours: _showAllHours,
        openKey: _inspectedBlock?.sectionKey,
        changed: widget.changed,
        formerly: widget.formerly,
        roomFor: widget.roomFor,
        visibleFields: _visibleFields,
        incompleteSelectionWarnings: widget.incompleteSelectionWarnings,
        onSlotTap: _showBlockDetail,
        onRemoveSection: widget.onRemoveSection,
        keys: widget.keys,
        onBlockMenu: widget.readOnly ? null : _showBlockMenu,
        fadedSections: widget.fadedSections,
        alternatives: widget.readOnly ? null : widget.availableCourses,
        onSectionSwap: widget.onSwitchSection == null || widget.readOnly
            ? null
            : (courseCode, _, toSectionId) =>
                widget.onSwitchSection!(courseCode, toSectionId),
      ),
    );
  }

  void _showBlockMenu(CourseBlock block, Offset at, VoidCallback? showOthers) {
    final onRemove = widget.onRemoveSection;
    showBlockMenu(
      context,
      at,
      block: block,
      course: widget.availableCourses
          ?.where((c) => c.courseCode == block.slot.courseCode)
          .firstOrNull,
      campus: widget.campusCode,
      onDetails: () => _showBlockDetail(block),
      onOthers: showOthers,
      onRemove: onRemove == null
          ? null
          : () => onRemove(block.slot.courseCode, block.slot.sectionId),
    );
  }

  // ── Detail sheet ──────────────────────────────────────────────────────────

  /// Asked again for the class they are showing, the details close.
  Future<void> _showBlockDetail(CourseBlock block) async {
    final open = _inspectedBlock;
    if (open != null &&
        open.sectionKey == block.sectionKey &&
        open.day == block.day &&
        open.startHour == block.startHour) {
      setState(() => _inspectedBlock = null);
      return;
    }
    // Beside the week only where that leaves the classes wide enough to read.
    if (!widget.readOnly &&
        ResponsiveService.isDesktop(context) &&
        (context.size?.width ?? 0) >= 296 + 430) {
      setState(() => _inspectedBlock = _lastInspected = block);
      return;
    }

    setState(() => _inspectedBlock = block);
    await AppDialog.sheet<void>(
      context: context,
      // As tall as it needs, for a course with many sections.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .85,
      ),
      builder:
          (sheetContext) => _buildBlockDetails(
            block,
            onClose: () => Navigator.pop(sheetContext),
            sheet: true,
          ),
    );
    if (mounted) setState(() => _inspectedBlock = null);
  }
}

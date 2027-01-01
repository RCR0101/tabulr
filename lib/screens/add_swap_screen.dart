import '../services/core/registration.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/credit_mix.dart';
import '../models/elective_pool.dart';
import '../models/timetable.dart';
import '../services/core/clash_detector.dart';
import '../services/core/timetable_service.dart';
import '../services/core/undo_redo_service.dart';
import '../utils/course_filters.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../utils/missing_course.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/course_list_widget.dart';
import '../widgets/quick_replace_view.dart';
import '../widgets/section_preview.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/common/tabulr_mark.dart';
import '../utils/course_search.dart';
import '../utils/debouncer.dart';

/// Every way to change which courses are on a timetable: add from the catalogue
/// beside the week it has to fit into, or replace one that no longer works.
class AddSwapScreen extends StatefulWidget {
  final Registration? registration;
  final ({String code, String id})? initialRepair;

  const AddSwapScreen({
    super.key,
    this.initialRepair,
    this.registration,
    required this.timetable,
    this.onCount,
    required this.onSectionToggle,
    required this.undoRedo,
    required this.onUndo,
    required this.revision,
    required this.allowSectionClash,
    this.avoid = const {},
    required this.onReplace,
    this.replacing = false,
    this.shortlist = const {},
    this.backups = const {},
    this.onBackupsChanged,
    this.record = AcademicRecord.empty,
  });

  /// The editor's own timetable, changed in place by [onSectionToggle].
  final Timetable timetable;

  /// Counts an empty timetable the other way, in units or credit hours.
  final void Function(CreditBasis basis)? onCount;
  final void Function(String courseCode, String sectionId, bool isSelected)
  onSectionToggle;
  final UndoRedoService undoRedo;
  final VoidCallback onUndo;

  /// Fires whenever the selection changes, including from a toast's Override
  /// long after the tap.
  final Listenable revision;
  final bool Function() allowSectionClash;

  /// Hours the student wants free; see [CourseListWidget.avoid].
  final Set<String> avoid;

  /// Puts a whole new week on the timetable. False when the editor refused it.
  final bool Function(List<SelectedSection> newSections) onReplace;

  /// See [QuickReplaceView].
  final Set<String> shortlist;
  final Map<String, List<String>> backups;
  final void Function(String courseCode, List<String> backups)?
  onBackupsChanged;

  /// Opens on Replace.
  final bool replacing;
  final AcademicRecord record;

  @override
  State<AddSwapScreen> createState() => _AddSwapScreenState();
}

class _AddSwapScreenState extends State<AddSwapScreen> {
  final _search = TextEditingController();
  bool _onlyFitting = false;
  bool _preview = false;
  final _typed = Debouncer(duration: const Duration(milliseconds: 150));
  late bool _replacing = widget.replacing;

  /// Codes that fit the week as it stands, or null while they are worked out.
  Set<String>? _fitting;
  int _fitSeq = 0;
  int _edit = 0;

  Timetable get _tt => widget.timetable;

  /// What it can hold: the courses offered on its units or credit hours.
  List<Course> get _courses => [
    for (final c in _tt.availableCourses)
      if (c.offersBasis(_tt.creditBasis)) c,
  ];

  @override
  void initState() {
    super.initState();
    widget.revision.addListener(_onSelectionChanged);
    _findFitting();
  }

  @override
  void dispose() {
    widget.revision.removeListener(_onSelectionChanged);
    _typed.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onSelectionChanged() {
    if (!mounted) return;
    setState(() => _edit++);
    _findFitting();
  }

  Future<void> _findFitting() async {
    final seq = ++_fitSeq;
    final sections = List<SelectedSection>.of(_tt.selectedSections);
    final onGrid = {for (final s in sections) s.courseCode};
    final found = await ClashDetector.coursesThatFit(
      [
        for (final c in _courses)
          if (!onGrid.contains(c.courseCode)) c,
      ],
      sections,
      _tt.availableCourses,
      cancelled: () => !mounted || seq != _fitSeq,
    );
    if (found != null) setState(() => _fitting = found);
  }

  List<Course> get _visible {
    final q = _search.text.trim().toLowerCase();
    return CourseUtils.filterOutSectionless(_courses).where((c) {
      if (_onlyFitting && !(_fitting?.contains(c.courseCode) ?? false)) {
        return false;
      }
      return q.isEmpty ||
          courseMatches(c.courseCode, c.courseTitle, q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Add or replace',
        actions: [
          if (!_replacing && MediaQuery.sizeOf(context).width < 900)
            TextButton.icon(
              onPressed: () {
                FocusScope.of(context).unfocus();
                setState(() => _preview = !_preview);
              },
              icon: Icon(_preview ? Icons.list_rounded : Icons.calendar_view_week_rounded, size: 18),
              label: Text(_preview ? 'Courses' : 'Week · $_courseCount'),
            ),
          PageInfoHelper.infoButton(
            context,
            _replacing ? PageInfoHelper.quickReplace : PageInfoHelper.addSwap,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.add_rounded, size: 18),
                  label: Text('Add courses'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.swap_horiz_rounded, size: 18),
                  label: Text('Replace one'),
                ),
              ],
              selected: {_replacing},
              onSelectionChanged:
                  (s) => setState(() { _replacing = s.first; _preview = false; }),
            ),
          ),
          Expanded(
            child:
                _replacing
                    ? QuickReplaceView(
                      key: ValueKey(_edit),
                      initialRepair: widget.initialRepair,
                      registration: widget.registration,
                      availableCourses: _tt.availableCourses,
                      selectedSections: _tt.selectedSections,
                      onApply: widget.onReplace,
                      shortlist: widget.shortlist,
                      backups: widget.backups,
                      onBackupsChanged: widget.onBackupsChanged,
                      creditBasis: _tt.creditBasis,
                    )
                    : _buildAdd(),
          ),
        ],
      ),
    );
    if (widget.initialRepair == null) return page;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.pop(context, true),
      },
      child: Focus(autofocus: true, child: page),
    );
  }

  Widget _buildAdd() => LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 900) {
            return SectionPreviewScope(
              child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: (box.maxWidth * 0.36).clamp(380.0, 520.0),
                  child: _buildCourses(),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: _buildWeek()),
              ],
            ));
          }
          return PopScope(
            canPop: !_preview,
            onPopInvokedWithResult: (left, _) {
              if (!left) setState(() => _preview = false);
            },
            child: IndexedStack(
              index: _preview ? 1 : 0,
              sizing: StackFit.expand,
              children: [_buildCourses(), if (_preview) _buildWeek()],
            ),
          );
        },
      );

  int get _courseCount =>
      {for (final s in _tt.selectedSections) s.courseCode}.length;

  Widget _buildCourses() {
    final visible = _visible;
    final fits = _fitting?.length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: LayoutBuilder(builder: (context, box) {
            final search = AppSearchField(
              controller: _search,
              hint: 'Course code or name',
              onChanged: (_) => _typed.run(() {
                if (mounted) setState(() {});
              }),
            );
            final filter = FilterChip(
              label: Text(fits == null ? 'Fits my week…' : 'Fits my week · $fits'),
              tooltip: 'No class or exam clashes with your timetable',
              selected: _onlyFitting,
              onSelected: (value) => setState(() => _onlyFitting = value),
            );
            if (box.maxWidth >= MediaQuery.textScalerOf(context).scale(415)) {
              return Row(children: [Expanded(child: search), const SizedBox(width: 8), filter]);
            }
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              search, const SizedBox(height: 4), filter,
            ]);
          }),
        ),
        Expanded(
          child:
              _onlyFitting && fits == null
                  ? const Center(child: TileLoader())
                  : visible.isEmpty
                  ? _noCourses()
                  : CourseListWidget(
                    courses: visible,
                    query: _search.text,
                    compactRail: true,
                    catalog: _tt.availableCourses,
                    selectedSections: _tt.selectedSections,
                    onSectionToggle: widget.onSectionToggle,
                    record: widget.record,
                    allowSectionClash: widget.allowSectionClash(),
                    avoid: widget.avoid,
                    creditBasis: _tt.creditBasis,
                  ),
        ),
      ],
    );
  }

  Widget _noCourses() {
    if (_onlyFitting) {
      return const EmptyStateWidget(
        icon: Icons.search_off,
        title: 'No courses found',
        subtitle: 'Nothing matching fits around your current week.',
      );
    }
    final why = whenNoCourses(
      query: _search.text,
      filters: const CourseFilters(),
      running: _tt.availableCourses,
      basis: _tt.creditBasis,
      pools: ElectivePools.empty,
      count: _tt.selectedSections.isEmpty ? widget.onCount : null,
    );
    return EmptyStateWidget(
      icon: Icons.search_off,
      title: why.title,
      subtitle: why.detail,
      actionLabel: why.action,
      onAction: why.onAction,
    );
  }

  Widget _buildWeek() {
    final theme = Theme.of(context);
    final load = CreditMix.of(
      _tt.selectedSections,
      _tt.availableCourses,
    ).amountFor(_tt.creditBasis);
    final amount = wholeOrDecimal(load);
    final n = _courseCount;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '$n ${n == 1 ? 'course' : 'courses'} · $amount ${_tt.creditBasis.label}',
                  style: theme.textTheme.titleSmall,
                ),
              ),
              ListenableBuilder(
                listenable: widget.undoRedo,
                builder:
                    (context, _) => TextButton.icon(
                      onPressed:
                          widget.undoRedo.canUndo ? widget.onUndo : null,
                      icon: const Icon(Icons.undo_rounded, size: 18),
                      label: const Text('Undo'),
                    ),
              ),
            ],
          ),
        ),
        Expanded(
          child:
              _tt.selectedSections.isEmpty
                  ? const EmptyStateWidget(
                    icon: Icons.calendar_view_week_rounded,
                    title: 'Your week is empty',
                    subtitle: 'Add a section and it appears here.',
                  )
                  : TimetableWidget(
                    timetableSlots: TimetableService().generateTimetableSlots(
                      _tt.selectedSections,
                      _tt.availableCourses,
                    ),
                    selectedSections: _tt.selectedSections,
                    availableCourses: _tt.availableCourses,
                    readOnly: true,
                  ),
        ),
      ],
    );
  }
}

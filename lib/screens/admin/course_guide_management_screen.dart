import '../../widgets/common/app_button_styles.dart';
import 'dart:async';
import '../../services/ui/secure_logger.dart';
import 'package:flutter/material.dart';
import '../../constants/app_constants.dart';
import '../../models/cdc_slot.dart';
import '../../services/data/campus_service.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/branch_structure_service.dart';
import '../../services/data/courses_master_service.dart';
import '../../services/ui/toast_service.dart';
import '../../widgets/admin/admin_edits.dart';
import '../../utils/branch_constants.dart' as constants;
import '../../utils/design_constants.dart';
import '../../utils/page_transitions.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/course_picker_sheet.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../services/data/student_batch.dart';
import '../../widgets/common/tabulr_surface.dart';
import 'branch_group_management_screen.dart';
import '../../widgets/common/app_dropdown.dart';

class CourseGuideManagementScreen extends StatefulWidget {
  const CourseGuideManagementScreen({super.key});

  /// Tests stand in for being admin.
  @visibleForTesting
  static bool adminForTest = false;

  @override
  State<CourseGuideManagementScreen> createState() =>
      _CourseGuideManagementScreenState();
}

class _CourseGuideManagementScreenState
    extends State<CourseGuideManagementScreen> {
  late final _edits = AdminEdits(
    'courseGuide', message: "This branch has changes you haven't saved.", write: _save,
  );

  final _branches = BranchStructureService();
  final _masterService = CoursesMasterService();

  String? _selectedBranch;

  /// The chart every batch takes unless it has its own semester below.
  Map<String, List<String>> _shared = {};

  /// `by_batch`: semesters that replace the shared ones for one batch.
  Map<String, Map<String, List<String>>> _byBatch = {};

  /// `by_campus`: the same for one campus.
  Map<String, Map<String, List<String>>> _byCampus = {};

  /// Every chart there is to edit: the shared one (null), a batch's, a campus's.
  static final Map<String?, String> _charts = {
    null: 'Shared chart',
    for (final e in curriculumBatchLabels.entries) '${e.key}': 'Joined ${e.value}',
    for (final c in Campus.values) c.code: '${c.displayName} only',
  };

  /// Which of [_charts] is being edited.
  String? _chart;

  String get _editScope => '$_selectedBranch · ${_charts[_chart]}';

  bool get _forBatch => int.tryParse(_chart ?? '') != null;

  Map<String, List<String>> get _cdcs =>
      _chart == null ? _shared : (_forBatch ? _byBatch : _byCampus)[_chart!] ??= {};

  List<String> _dels = [];
  List<String> _huels = [];
  bool _loading = false;
  bool _initLoading = true;

  // Bumped to rebuild the branch dropdown, which otherwise keeps a cancelled
  // pick.
  int _branchPickerEpoch = 0;

  List<String> _dualDegreeOverrides = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _edits.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    await Future.wait([_loadMasterCourses(), _loadDualDegreeOverrides()]);
    if (mounted) setState(() => _initLoading = false);
  }

  /// Warms the catalogue so the rows below can resolve titles, and so the
  /// shared picker opens without a spinner.
  Future<void> _loadMasterCourses() async {
    if (!_masterService.isLoaded) {
      await _masterService.loadForCampus();
    }
  }

  Future<void> _loadDualDegreeOverrides() async {
    try {
      _dualDegreeOverrides = await _branches.dualDegreeOverrides();
    } catch (e) {
      SecureLogger.warning(
        'COURSE_GUIDE_ADMIN',
        'Failed to load dual-degree overrides',
        {'error': e.toString()},
      );
    }
  }

  Future<void> _loadBranch(String branchCode) async {
    final seq = _edits.beginLoad();
    setState(() => _loading = true);
    try {
      final branch = await _branches.readForEditing(branchCode);
      if (!_edits.current(seq)) return;
      _shared = branch.cdcs;
      _byBatch = branch.byBatch;
      _byCampus = branch.byCampus;
      _dels = branch.dels;
      _huels = branch.huels;
    } catch (e) {
      if (!_edits.current(seq)) return;
      // Deselect rather than show blank maps: editing those and saving would
      // wipe the branch's CDCs, DELs and HUELs.
      _selectedBranch = null;
      _shared = {};
      _byBatch = {};
      _byCampus = {};
      _dels = [];
      _huels = [];
      ToastService.showError('Failed to load branch data');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<String> _save() async {
    final code = _selectedBranch!;
    await _branches.save(BranchStructure(
      branchCode: code, cdcs: _shared, dels: _dels, huels: _huels,
      byBatch: _byBatch, byCampus: _byCampus,
    ));
    return 'Saved ${constants.branchCodeToName[code] ?? code}';
  }

  /// Course codes already spoken for at [semester], alternatives included, so
  /// the picker doesn't offer a course that is already required there.
  Set<String> _codesAt(String semester) =>
      CdcSlot.expandAll(_cdcs[semester] ?? const []).toSet();

  Future<void> _addCourse(String semester) async {
    final picked = await showCoursePicker(
      context,
      alreadyChosen: _codesAt(semester),
      title: 'Add courses to $semester · $_editScope',
    );
    if (picked == null || picked.isEmpty) return;
    var changed = false;
    setState(() {
      final list = _cdcs.putIfAbsent(semester, () => []);
      final existing = _codesAt(semester);
      for (final course in picked) {
        if (existing.add(course.courseCode)) {
          list.add(course.courseCode);
          changed = true;
        }
      }
    });
    if (changed) _edits.changed();
  }

  /// Adds the picked courses as a single optional CDC: the student takes
  /// exactly one of them. Stored as one `A|B` entry — see [CdcSlot].
  Future<void> _addChoice(String semester) async {
    final picked = await showCoursePicker(
      context,
      alreadyChosen: _codesAt(semester),
      title: 'Optional CDC alternatives for $semester · $_editScope',
    );
    if (picked == null) return;
    if (picked.length < 2) {
      ToastService.showInfo(
        'Pick at least two courses — an optional CDC is a choice between them',
      );
      return;
    }
    setState(() {
      _cdcs
          .putIfAbsent(semester, () => [])
          .add(CdcSlot([for (final c in picked) c.courseCode]).encode());
    });
    _edits.changed();
  }

  void _removeCourse(String semester, int index) {
    setState(() => _cdcs[semester]!.removeAt(index));
    _edits.changed();
  }

  Future<void> _addElective(List<String> list, String label) async {
    final picked = await showCoursePicker(
      context,
      alreadyChosen: list.toSet(),
      title: 'Add $label',
    );
    if (picked == null || picked.isEmpty) return;
    var changed = false;
    setState(() {
      for (final course in picked) {
        if (!list.contains(course.courseCode)) {
          list.add(course.courseCode);
          changed = true;
        }
      }
    });
    if (changed) _edits.changed();
  }

  void _removeElective(List<String> list, int index) {
    setState(() => list.removeAt(index));
    _edits.changed();
  }

  Future<void> _showCreateDualDegreeDialog() async {
    // Creating an override switches to it, discarding unsaved edits on the
    // current branch — confirm before opening the dialog.
    if (_edits.dirty) {
      final ok = await _edits.confirm(context, verb: 'continue');
      if (!mounted || !ok) return;
    }
    String? msc;
    String? be;
    final mscBranches =
        constants.branchCodeToName.entries
            .where((e) => constants.isMscBranch(e.key))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    final beBranches =
        constants.branchCodeToName.entries
            .where((e) => constants.isBeBranch(e.key))
            .toList()
          ..sort((a, b) => a.key.compareTo(b.key));

    final result = await AppDialog.open<String>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => AppDialogFrame(
                  title: 'New dual degree',
                  subtitle: 'Its own list of compulsory courses',
                  icon: Icons.call_split_rounded,
                  content: Column(
                    children: [
                        AppDropdown<String>(
value: msc,
                          isExpanded: true,
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            label: 'MSc Branch (Primary)',
                          ),
                          items:
                              mscBranches
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(
                                        '${e.key} - ${e.value}',
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => setDialogState(() => msc = v),
                        ),
                        const SizedBox(height: 12),
                        AppDropdown<String>(
value: be,
                          isExpanded: true,
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            label: 'BE Branch (Secondary)',
                          ),
                          items:
                              beBranches
                                  .map(
                                    (e) => DropdownMenuItem(
                                      value: e.key,
                                      child: Text(
                                        '${e.key} - ${e.value}',
                                        style: const TextStyle(fontSize: 14),
                                      ),
                                    ),
                                  )
                                  .toList(),
                          onChanged: (v) => setDialogState(() => be = v),
                        ),
                    ],
                  ),
                  actions: [
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      onTap: () => Navigator.pop(ctx),
                    ),
                    AppButton(
                      label: 'Create',
                      onTap:
                          msc != null && be != null
                              ? () => Navigator.pop(ctx, '${msc}_$be')
                              : null,
                    ),
                  ],
                ),
          ),
    );

    if (result != null && !_dualDegreeOverrides.contains(result)) {
      await _branches.createOverride(result);
      setState(() {
        _dualDegreeOverrides.add(result);
        _dualDegreeOverrides.sort();
        _selectedBranch = result;
      });
      _loadBranch(result);
      ToastService.showSuccess('Created override $result');
    }
  }

  static final _semesters = SemesterConstants.yearsOneToFour;

  @override
  Widget build(BuildContext context) {
    if (!CourseGuideManagementScreen.adminForTest &&
        !AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Curriculum'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    final scheme = Theme.of(context).colorScheme;

    final dropdownItems = <DropdownMenuItem<String>>[];
    final singleBranches =
        constants.branchCodeToName.entries.toList()
          ..sort((a, b) => a.key.compareTo(b.key));
    for (final e in singleBranches) {
      dropdownItems.add(
        DropdownMenuItem(
          value: e.key,
          child: Text(
            '${e.key} - ${e.value}',
            style: const TextStyle(fontSize: 14),
          ),
        ),
      );
    }
    if (_dualDegreeOverrides.isNotEmpty) {
      for (final key in _dualDegreeOverrides) {
        final parts = key.split('_');
        final msc = constants.branchCodeToName[parts[0]] ?? parts[0];
        final be =
            constants.branchCodeToName[parts.length > 1 ? parts[1] : ''] ??
            (parts.length > 1 ? parts[1] : '');
        dropdownItems.add(
          DropdownMenuItem(
            value: key,
            child: Text(
              '$key - $msc + $be',
              style: TextStyle(fontSize: 14, color: scheme.tertiary),
            ),
          ),
        );
      }
    }

    return AdminEditGuard(
      edits: _edits,
      child: Scaffold(
        appBar: AppDesign.appBar(
          context,
          title: 'Curriculum',
          actions: [
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Create dual-degree override',
              onPressed: _showCreateDualDegreeDialog,
            ),
            AdminSaveAction(_edits),
          ],
        ),
        body:
            _initLoading
                ? const GenericListSkeleton()
                : AdminWorkspace(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(AppDesign.spacingMd),
                        child: AppDropdown<String>(
                          isExpanded: true,
                          key: ValueKey(
                            'branch-$_selectedBranch-$_branchPickerEpoch',
                          ),
                          value: _selectedBranch,
                          decoration: AppDesign.inputDecoration(
                            context,
                            label: 'Branch',
                            hint: 'Select a branch',
                            prefixIcon: const Icon(
                              Icons.school_rounded,
                              size: 20,
                            ),
                          ),
                          items: dropdownItems,
                          onChanged: (v) async {
                            if (v == null || v == _selectedBranch) return;
                            // Switching discards unsaved edits, so confirm
                            // first.
                            if (_edits.dirty) {
                              final ok = await _edits.confirm(context,
                                verb: 'switch',
                              );
                              if (!mounted) return;
                              if (!ok) {
                                setState(() => _branchPickerEpoch++);
                                return;
                              }
                            }
                            setState(() => _selectedBranch = v);
                            _loadBranch(v);
                          },
                        ),
                      ),
                      if (_selectedBranch != null)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            AppDesign.spacingMd,
                            0,
                            AppDesign.spacingMd,
                            AppDesign.spacingMd,
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final MapEntry(:key, value: label)
                                    in _charts.entries)
                                  ChoiceChip(
                                    label: Text(label),
                                    selected: _chart == key,
                                    onSelected:
                                        (_) => setState(() => _chart = key),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      if (_loading)
                        const Expanded(child: GenericListSkeleton())
                      else if (_selectedBranch == null)
                        Expanded(
                          child: Center(
                            child: Text(
                              'Select a branch to edit its course structure',
                              style: TextStyle(color: AppDesign.muted(context)),
                            ),
                          ),
                        )
                      else
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDesign.spacingMd,
                            ),
                            children: [
                              for (final sem in _semesters) ...[
                                _semesterSection(sem, scheme),
                              ],
                              _electiveSection(
                                'Discipline Electives (DELs)',
                                _dels,
                                'DEL',
                                scheme,
                              ),
                              _electiveSection(
                                'Humanities Electives (HUELs)',
                                _huels,
                                'HUEL',
                                scheme,
                              ),
                              const SizedBox(height: 80),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
      ),
    );
  }

  /// First-year CDCs (1-1, 1-2) are owned by the Branch Groups tool, not
  /// edited per-branch here.
  static bool _isFirstYear(String semester) =>
      semester == '1-1' || semester == '1-2';

  Widget _semesterSection(String semester, ColorScheme scheme) {
    // A batch or campus follows the shared chart until it is given its own
    // semester.
    final inherited = _chart != null && !_cdcs.containsKey(semester);
    final courses = (inherited ? _shared : _cdcs)[semester] ?? [];
    final groupOwned = _chart == null && _isFirstYear(semester);
    final locked = groupOwned || inherited;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      child: TabulrSurface(
        level: TabulrSurfaceLevel.panel,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CourseGroupHeader(
              title: 'Year ${semester.split('-')[0]} / Sem ${semester.split('-')[1]}',
              count: courses.length,
              color: scheme.primary,
              actions: [
                if (inherited)
                  TextButton(
                    onPressed: () {
                      setState(() => _cdcs[semester] = [...courses]);
                      _edits.changed();
                    },
                    child: Text(_forBatch ? 'Change for this batch' : 'Change for this campus'),
                  )
                else if (groupOwned)
                  AppInlineAction(
                    label: 'Branch Groups',
                    icon: Icons.lock_outline_rounded,
                    onPressed: _openBranchGroups,
                  )
                else ...[
                  if (_chart != null)
                    TextButton(
                      onPressed: () {
                        setState(() => _cdcs.remove(semester));
                        _edits.changed();
                      },
                      child: const Text('Use shared'),
                    ),
                  AppInlineAction(
                    label: 'Add',
                    onPressed: () => _addCourse(semester),
                  ),
                  AppInlineAction(
                    label: 'Optional',
                    icon: Icons.alt_route_rounded,
                    color: scheme.tertiary,
                    onPressed: () => _addChoice(semester),
                  ),
                ],
              ],
            ),
            if (inherited)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                child: Text(
                  'Same as the shared chart.',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppDesign.muted(context),
                  ),
                ),
              ),
            if (groupOwned)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                child: Text(
                  'First-year CDCs are managed by group in Branch Groups.',
                  style: TextStyle(
                    fontSize: 11,
                    fontStyle: FontStyle.italic,
                    color: AppDesign.muted(context),
                  ),
                ),
              ),
            if (courses.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No courses',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppDesign.muted(context),
                  ),
                ),
              )
            else
              for (var i = 0; i < courses.length; i++)
                _courseRow(semester, i, courses[i], scheme, locked: locked),
          ],
        ),
      ),
    );
  }

  void _openBranchGroups() {
    Navigator.push(
      context,
      FadeSlidePageRoute(page: const BranchGroupManagementScreen()),
    );
  }

  /// A flat (not per-semester) list of elective courses — DELs or HUELs.
  Widget _electiveSection(
    String title,
    List<String> list,
    String shortLabel,
    ColorScheme scheme,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      child: TabulrSurface(
        level: TabulrSurfaceLevel.panel,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _CourseGroupHeader(
              title: title,
              count: list.length,
              color: scheme.tertiary,
              actions: [
                AppInlineAction(
                  label: 'Add',
                  onPressed: () => _addElective(list, shortLabel),
                ),
              ],
            ),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No courses',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppDesign.muted(context),
                  ),
                ),
              )
            else
              for (var i = 0; i < list.length; i++)
                _electiveRow(list, i, list[i], scheme),
          ],
        ),
      ),
    );
  }

  Widget _electiveRow(
    List<String> list,
    int index,
    String code,
    ColorScheme scheme,
  ) {
    final title = _masterService.get(code)?.title ?? '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: scheme.outline.withValues(alpha: AppDesign.opacityDivider),
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              code,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(
                  alpha: AppDesign.opacityMedium,
                ),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          AppRemoveButton(
            tooltip: 'Remove $code',
            onPressed: () => _removeElective(list, index),
          ),
        ],
      ),
    );
  }

  /// One stored entry: a required course, or a choice listing its alternatives.
  /// Removing it takes the whole entry.
  Widget _courseRow(
    String semester,
    int index,
    String entry,
    ColorScheme scheme, {
    bool locked = false,
  }) {
    final slot = CdcSlot.tryParse(entry);
    if (slot == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: slot.isChoice ? scheme.tertiary.withValues(alpha: 0.06) : null,
        border: Border(
          bottom: BorderSide(
            color: scheme.outline.withValues(alpha: AppDesign.opacityDivider),
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (slot.isChoice)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'Optional — student takes one',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: scheme.tertiary,
                      ),
                    ),
                  ),
                for (final code in slot.options) _optionLine(code, scheme),
              ],
            ),
          ),
          if (!locked)
            AppRemoveButton(
              tooltip: 'Remove $entry',
              onPressed: () => _removeCourse(semester, index),
            ),
        ],
      ),
    );
  }

  Widget _optionLine(String code, ColorScheme scheme) {
    final master = _masterService.get(code);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              code,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              master?.title ?? '',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(
                  alpha: AppDesign.opacityMedium,
                ),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (master != null)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(
                '${master.effectiveCredits.toInt()}${master.isInCreditHours ? 'CH' : 'U'}',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityLow,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Keep actions together when a batch has extra controls or labels grow.
class _CourseGroupHeader extends StatelessWidget {
  const _CourseGroupHeader({
    required this.title,
    required this.count,
    required this.color,
    required this.actions,
  });

  final String title;
  final int count;
  final Color color;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: AppDesign.dividerColor(context))),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 4,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: AppDesign.chipBorderRadius(context),
              ),
              child: Text(
                title,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
              ),
            ),
            Text(
              '$count ${count == 1 ? 'course' : 'courses'}',
              style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
            ),
          ],
        ),
        Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: actions),
      ],
    ),
  );
}

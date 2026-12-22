import 'dart:async';
import '../../services/ui/secure_logger.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../constants/app_constants.dart';
import '../../models/cdc_slot.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/branch_structure_service.dart';
import '../../services/data/courses_master_service.dart';
import '../../services/ui/toast_service.dart';
import '../../services/ui/page_leave_warning_service.dart';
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

class CourseGuideManagementScreen extends StatefulWidget {
  const CourseGuideManagementScreen({super.key});

  /// Test seam: an in-memory Firestore, which also stands in for being admin.
  @visibleForTesting
  static FirebaseFirestore? firestoreForTest;

  @override
  State<CourseGuideManagementScreen> createState() =>
      _CourseGuideManagementScreenState();
}

class _CourseGuideManagementScreenState
    extends State<CourseGuideManagementScreen> {
  static const _leaveSource = 'courseGuide';

  final _db =
      CourseGuideManagementScreen.firestoreForTest ?? FirebaseFirestore.instance;
  final _masterService = CoursesMasterService();

  String? _selectedBranch;

  /// The chart every batch takes unless it has its own semester below.
  Map<String, List<String>> _shared = {};

  /// `by_batch`: semesters that replace the shared ones for one batch.
  Map<String, Map<String, List<String>>> _byBatch = {};

  /// Which chart is being edited; null is the shared one.
  String? _batch;

  Map<String, List<String>> get _cdcs =>
      _batch == null ? _shared : _byBatch[_batch!] ??= {};

  List<String> _dels = [];
  List<String> _huels = [];
  bool _loading = false;
  bool _saving = false;
  bool _dirty = false;
  bool _initLoading = true;

  // Bumped to force the branch dropdown to rebuild from _selectedBranch — used
  // to snap it back when a switch is cancelled over unsaved edits (a
  // DropdownButtonFormField otherwise keeps the new pick in its FormField state).
  int _branchPickerEpoch = 0;

  List<String> _dualDegreeOverrides = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    // Never leave a stale unload prompt armed on the screens that come after.
    PageLeaveWarningService().clear(_leaveSource);
    super.dispose();
  }

  /// Single choke point for dirty state: keeps the Save button and the web
  /// refresh/close prompt in lockstep so neither can be armed without the other.
  void _setDirty(bool value) {
    if (value) _edits++;
    if (_dirty != value) setState(() => _dirty = value);
    PageLeaveWarningService().setUnsaved(_leaveSource, value);
  }

  /// Counts edits. Editing stays open while a save is in flight, and an edit
  /// made then isn't in what was written, so the save only clears the dirty
  /// flag when this hasn't moved.
  int _edits = 0;

  Future<bool> _confirmDiscard({String confirmLabel = 'Leave'}) =>
      AppDialog.confirm(
        context: context,
        title: 'Unsaved Changes',
        message: 'You have unsaved course changes that will be lost. Continue?',
        confirmLabel: confirmLabel,
        cancelLabel: 'Stay',
        isDangerous: true,
      );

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
      final snap = await _branchesRef.get();
      _dualDegreeOverrides =
          snap.docs
              .map((d) => d.id)
              .where((id) => id.contains('_') && !id.startsWith('_'))
              .toList()
            ..sort();
    } catch (e) {
      SecureLogger.warning(
        'COURSE_GUIDE_ADMIN',
        'Failed to load dual-degree overrides',
        {'error': e.toString()},
      );
    }
  }

  CollectionReference<Map<String, dynamic>> get _branchesRef => _db
      .collection(FirestoreCollections.reference)
      .doc(FirestoreCollections.branches)
      .collection(FirestoreCollections.data);

  /// Only the newest load may land. A slower load for the branch just left
  /// would put its courses under the new branch, and after A → B → A the
  /// first A load landing let the admin edit before the second overwrote it.
  int _loadSeq = 0;

  Future<void> _loadBranch(String branchCode) async {
    final seq = ++_loadSeq;
    setState(() => _loading = true);
    _setDirty(false);
    try {
      final doc = await _branchesRef.doc(branchCode).get();
      if (seq != _loadSeq) return;
      final data = doc.data() ?? {};
      Map<String, List<String>> semesters(dynamic raw) => {
        for (final e in (raw as Map? ?? const {}).entries)
          e.key as String: List<String>.from(e.value as List? ?? []),
      };
      _shared = semesters(data['cdcs']);
      _byBatch = {
        for (final e in (data['by_batch'] as Map? ?? const {}).entries)
          e.key as String: semesters(e.value),
      };
      _dels = List<String>.from(data['dels'] as List? ?? []);
      _huels = List<String>.from(data['huels'] as List? ?? []);
    } catch (e) {
      if (seq != _loadSeq) return;
      // Deselect rather than show blank maps: editing those and saving would
      // wipe the branch's CDCs, DELs and HUELs.
      _selectedBranch = null;
      _shared = {};
      _byBatch = {};
      _dels = [];
      _huels = [];
      ToastService.showError('Failed to load branch data');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (_selectedBranch == null) return;
    final edits = _edits;
    setState(() => _saving = true);
    try {
      final batch = _db.batch();
      batch.set(_branchesRef.doc(_selectedBranch!), {
        'branch_code': _selectedBranch,
        'cdcs': _shared,
        'dels': _dels,
        'huels': _huels,
        'by_batch': {
          for (final e in _byBatch.entries)
            if (e.value.isNotEmpty) e.key: e.value,
        },
        // Whole fields, not a deep merge: a semester handed back to the shared
        // chart has to leave by_batch.
      }, SetOptions(mergeFields: ['branch_code', 'cdcs', 'dels', 'huels', 'by_batch']));
      // Bump the freshness marker, or every client — including this one — keeps
      // serving branch data from its local cache for up to 72 hours and the
      // edit simply does not appear (LocalCacheService.readIfFresh). Branch
      // Groups has always done this on save; this screen never did, so any
      // course added here was invisible until the cache aged out.
      batch.set(_branchesRef.doc('_metadata'), {
        'lastUpdated': DateTime.now().toIso8601String(),
      }, SetOptions(merge: true));
      await batch.commit();
      BranchStructureService().clearCache();
      if (!mounted) return;
      if (edits == _edits) _setDirty(false);
      ToastService.showSuccess(
        'Saved ${constants.branchCodeToName[_selectedBranch] ?? _selectedBranch}',
      );
    } catch (e) {
      ToastService.showError('Save failed');
    }
    if (mounted) setState(() => _saving = false);
  }

  /// Course codes already spoken for at [semester], alternatives included, so
  /// the picker doesn't offer a course that is already required there.
  Set<String> _codesAt(String semester) =>
      CdcSlot.expandAll(_cdcs[semester] ?? const []).toSet();

  Future<void> _addCourse(String semester) async {
    final picked = await showCoursePicker(
      context,
      alreadyChosen: _codesAt(semester),
      title: 'Add courses to $semester',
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
    if (changed) _setDirty(true);
  }

  /// Adds the picked courses as a single optional CDC: the student takes
  /// exactly one of them. Stored as one `A|B` entry — see [CdcSlot].
  Future<void> _addChoice(String semester) async {
    final picked = await showCoursePicker(
      context,
      alreadyChosen: _codesAt(semester),
      title: 'Optional CDC for $semester — pick the alternatives',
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
    _setDirty(true);
  }

  void _removeCourse(String semester, int index) {
    setState(() => _cdcs[semester]!.removeAt(index));
    _setDirty(true);
  }

  /// Add courses to a flat elective list (DELs or HUELs).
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
    if (changed) _setDirty(true);
  }

  void _removeElective(List<String> list, int index) {
    setState(() => list.removeAt(index));
    _setDirty(true);
  }

  Future<void> _showCreateDualDegreeDialog() async {
    // Creating an override switches to it, discarding unsaved edits on the
    // current branch — confirm before opening the dialog.
    if (_dirty) {
      final ok = await _confirmDiscard(confirmLabel: 'Continue');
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

    final result = await showDialog<String>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, setDialogState) => Dialog(
                  insetPadding: const EdgeInsets.all(16),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Create Dual-Degree Override',
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          borderRadius: AppDesign.cardBorderRadius(context),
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
                        DropdownButtonFormField<String>(
                          borderRadius: AppDesign.cardBorderRadius(context),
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
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            AppButton(
                              label: 'Cancel',
                              variant: AppButtonVariant.ghost,
                              onTap: () => Navigator.pop(ctx),
                            ),
                            const SizedBox(width: 8),
                            AppButton(
                              label: 'Create',
                              icon: Icons.add_rounded,
                              onTap:
                                  msc != null && be != null
                                      ? () => Navigator.pop(ctx, '${msc}_$be')
                                      : null,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
          ),
    );

    if (result != null && !_dualDegreeOverrides.contains(result)) {
      await _branchesRef.doc(result).set({'branch_code': result, 'cdcs': {}});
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
    if (CourseGuideManagementScreen.firestoreForTest == null &&
        !AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Course Guide'),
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

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard() && navigator.canPop()) navigator.pop();
      },
      child: Scaffold(
        appBar: AppDesign.appBar(
          context,
          title: 'Course Guide',
          actions: [
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Create dual-degree override',
              onPressed: _showCreateDualDegreeDialog,
            ),
            if (_dirty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: AppButton(
                  label: 'Save',
                  icon: Icons.check_rounded,
                  isLoading: _saving,
                  onTap: _saving ? null : _save,
                ),
              ),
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
                        child: DropdownButtonFormField<String>(
                          borderRadius: AppDesign.cardBorderRadius(context),
                          isExpanded: true,
                          key: ValueKey(
                            'branch-$_selectedBranch-$_branchPickerEpoch',
                          ),
                          initialValue: _selectedBranch,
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
                            // Switching reloads the branch, discarding any unsaved edits on
                            // the current one — confirm first, and snap the dropdown back if
                            // the switch is declined.
                            if (_dirty) {
                              final ok = await _confirmDiscard(
                                confirmLabel: 'Switch',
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
                                for (final (key, label) in [
                                  (null, 'Shared chart'),
                                  for (final e in curriculumBatchLabels.entries)
                                    ('${e.key}', 'Joined ${e.value}'),
                                ])
                                  ChoiceChip(
                                    label: Text(label),
                                    selected: _batch == key,
                                    onSelected:
                                        (_) => setState(() => _batch = key),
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
    // A batch follows the shared chart until it is given its own semester.
    final inherited = _batch != null && !_cdcs.containsKey(semester);
    final courses = (inherited ? _shared : _cdcs)[semester] ?? [];
    final groupOwned = _batch == null && _isFirstYear(semester);
    final locked = groupOwned || inherited;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      child: TabulrSurface(
        level: TabulrSurfaceLevel.panel,
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.outline.withValues(
                      alpha: AppDesign.opacityDivider,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.primary.withValues(alpha: 0.1),
                      borderRadius: AppDesign.chipBorderRadius(context),
                    ),
                    child: Text(
                      'Year ${semester.split('-')[0]} / Sem ${semester.split('-')[1]}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${courses.length} courses',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppDesign.muted(context),
                    ),
                  ),
                  const Spacer(),
                  if (inherited)
                    TextButton(
                      onPressed: () {
                        setState(() => _cdcs[semester] = [...courses]);
                        _setDirty(true);
                      },
                      child: const Text('Change for this batch'),
                    )
                  else if (groupOwned)
                    InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap: _openBranchGroups,
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 14,
                              color: AppDesign.muted(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Branch Groups',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.primary,
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 16,
                              color: scheme.primary,
                            ),
                          ],
                        ),
                      ),
                    )
                  else ...[
                    if (_batch != null)
                      TextButton(
                        onPressed: () {
                          setState(() => _cdcs.remove(semester));
                          _setDirty(true);
                        },
                        child: const Text('Use shared'),
                      ),
                    InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap: () => _addCourse(semester),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: scheme.primary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'Add',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap: () => _addChoice(semester),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.alt_route_rounded,
                              size: 16,
                              color: scheme.tertiary,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              'Optional',
                              style: TextStyle(
                                fontSize: 12,
                                color: scheme.tertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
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
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: scheme.outline.withValues(
                      alpha: AppDesign.opacityDivider,
                    ),
                  ),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.tertiary.withValues(alpha: 0.12),
                      borderRadius: AppDesign.chipBorderRadius(context),
                    ),
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.tertiary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${list.length} courses',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppDesign.muted(context),
                    ),
                  ),
                  const Spacer(),
                  InkWell(
                    borderRadius: AppDesign.buttonBorderRadius(context),
                    onTap: () => _addElective(list, shortLabel),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              fontSize: 12,
                              color: scheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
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
          InkWell(
            borderRadius: AppDesign.buttonBorderRadius(context),
            onTap: () => _removeElective(list, index),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close_rounded,
                size: 16,
                color: scheme.error.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// One stored entry: a required course, or an optional CDC listing the
  /// alternatives the student picks one of. Removal takes the whole entry —
  /// editing an alternative means deleting it and adding it back, which is
  /// rare enough not to earn its own affordance.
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
            InkWell(
              borderRadius: AppDesign.buttonBorderRadius(context),
              onTap: () => _removeCourse(semester, index),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: scheme.error.withValues(alpha: 0.7),
                ),
              ),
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

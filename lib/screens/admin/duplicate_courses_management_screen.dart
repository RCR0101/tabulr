import '../../widgets/admin/admin_add_chip.dart';
import '../../widgets/admin/admin_edits.dart';
import '../../widgets/common/app_button_styles.dart';
import 'package:flutter/material.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/courses_master_service.dart';
import '../../services/data/duplicate_courses_service.dart';
import '../../services/ui/toast_service.dart';
import '../../services/ui/page_leave_warning_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/course_picker.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_search_field.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/tabulr_surface.dart';

/// Admin editor for groups of course codes treated as the same course, stored
/// in `reference/duplicate_courses`.
class DuplicateCoursesManagementScreen extends StatefulWidget {
  const DuplicateCoursesManagementScreen({super.key});

  @override
  State<DuplicateCoursesManagementScreen> createState() =>
      _DuplicateCoursesManagementScreenState();
}

class _DuplicateCoursesManagementScreenState
    extends State<DuplicateCoursesManagementScreen> {
  static const _leaveSource = 'duplicateCourses';

  final _service = DuplicateCoursesService();
  final _masterService = CoursesMasterService();

  final _searchCtrl = TextEditingController();
  String _search = '';

  List<List<String>> _groups = [];
  bool _loading = true;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    // Never leave a stale unload prompt armed on the screens that come after.
    PageLeaveWarningService().clear(_leaveSource);
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Single choke point for dirty state: keeps the Save button and the web
  /// refresh/close prompt in lockstep so neither can be armed without the other.
  void _setDirty(bool value) {
    if (value) _edits++;
    if (_dirty != value) setState(() => _dirty = value);
    PageLeaveWarningService().setUnsaved(_leaveSource, value);
  }

  /// Counts edits, so a save only clears the dirty flag when nothing changed
  /// while it ran.
  int _edits = 0;

  Future<bool> _confirmDiscard() =>
      AppDialog.confirmLeave(
        context: context,
        message: 'These mappings have changes you haven\'t saved.',
        save: () async {
          await _save();
          return !_dirty;
        },
      );

  bool _matches(List<String> group) {
    if (_search.isEmpty) return true;
    final q = _search.toUpperCase();
    return group.any(
      (c) =>
          c.toUpperCase().contains(q) ||
          _masterService.getTitle(c).toUpperCase().contains(q),
    );
  }

  /// Save replaces every mapping, so it stays off until they have been read.
  bool _loaded = false;

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      if (!_masterService.isLoaded) await _masterService.loadForCampus();
      _groups = await _service.loadGroups();
      _loaded = true;
    } catch (e) {
      ToastService.showError('Failed to load mappings');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _save() async {
    if (!_loaded) {
      ToastService.showError('The mappings never loaded. Reload the page first.');
      return;
    }
    // Drop any group that ended up with < 2 codes.
    final cleaned = _groups.where((g) => g.toSet().length >= 2).toList();
    final edits = _edits;
    setState(() => _saving = true);
    try {
      await _service.saveGroups(cleaned);
      if (!mounted) return;
      // Swapping in the cleaned list would also wipe edits made mid-save.
      if (edits == _edits) {
        setState(() => _groups = cleaned);
        _setDirty(false);
      }
      ToastService.showSuccess('Mappings saved');
    } catch (e) {
      ToastService.showError('Save failed');
    }
    if (mounted) setState(() => _saving = false);
  }

  void _newGroup() {
    setState(() => _groups.insert(0, []));
    _setDirty(true);
  }

  void _deleteGroup(int i) {
    setState(() => _groups.removeAt(i));
    _setDirty(true);
  }

  void _removeCode(int groupIndex, String code) {
    setState(() => _groups[groupIndex].remove(code));
    _setDirty(true);
  }

  Future<void> _addCode(int groupIndex) async {
    final code = await _pickCourse();
    if (code == null || code.isEmpty) return;
    if (_groups[groupIndex].contains(code)) return;
    setState(() {
      _groups[groupIndex].add(code);
      _groups[groupIndex].sort();
    });
    _setDirty(true);
  }

  Future<String?> _pickCourse() => pickCourse(
    context,
    title: 'Add a course',
    subtitle: 'Another code for the same course',
    allowUnlisted: true,
    search: (q) => searchCatalog(_masterService.allCourses, q),
  );

  @override
  Widget build(BuildContext context) {
    if (!AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Duplicate Courses'),
        body: const Center(child: Text('Admin access required')),
      );
    }
    final scheme = Theme.of(context).colorScheme;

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
          title: 'Duplicate Courses',
          actions: [
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'New group',
              onPressed: _loading ? null : _newGroup,
            ),
            if (_dirty)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: UnsavedIndicator(
                  child: AppButton(
                    label: 'Save',
                    icon: Icons.check_rounded,
                    isLoading: _saving,
                    onTap: _saving ? null : _save,
                  ),
                ),
              ),
          ],
        ),
        body: _loading
            ? const GenericListSkeleton()
            : AdminWorkspace(
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDesign.spacingMd,
                        AppDesign.spacingMd,
                        AppDesign.spacingMd,
                        AppDesign.spacingSm,
                      ),
                      child: AppSearchField(
                        controller: _searchCtrl,
                        hint: 'Search a course in the mappings',
                        onChanged: (v) => setState(() => _search = v.trim()),
                        onClear: () {
                          _searchCtrl.clear();
                          setState(() => _search = '');
                        },
                      ),
                    ),
                    Expanded(child: _groupList(scheme)),
                  ],
                ),
              ),
      ),
    );
  }

  Widget _groupList(ColorScheme scheme) {
    final visible = <int>[
      for (var i = 0; i < _groups.length; i++)
        if (_matches(_groups[i])) i,
    ];

    if (_groups.isEmpty) {
      return Center(
        child: Text(
          'No equivalence groups',
          style: TextStyle(color: AppDesign.muted(context)),
        ),
      );
    }
    if (visible.isEmpty) {
      return Center(
        child: Text(
          'No group contains "$_search"',
          style: TextStyle(color: AppDesign.muted(context)),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        0,
        AppDesign.spacingMd,
        60,
      ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: Text(
            _search.isEmpty
                ? '${_groups.length} groups'
                : '${visible.length} of ${_groups.length} groups',
            style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
          ),
        ),
        for (final i in visible) _groupCard(i, scheme),
      ],
    );
  }

  Widget _groupCard(int index, ColorScheme scheme) {
    final group = _groups[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingXs + 2),
      child: TabulrSurface(
        level: TabulrSurfaceLevel.panel,
        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final code in group) _codeChip(index, code, scheme),
                  AdminAddChip(
                    label: 'Add course to group ${index + 1}',
                    compact: true,
                    onTap: () => _addCode(index),
                  ),
                ],
              ),
            ),
            AppRemoveButton(
              tooltip: 'Delete group ${index + 1}',
              onPressed: () => _deleteGroup(index),
              icon: Icons.delete_outline_rounded,
            ),
          ],
        ),
      ),
    );
  }

  Widget _codeChip(int groupIndex, String code, ColorScheme scheme) {
    final title = _masterService.getTitle(code);
    final highlighted =
        _search.isNotEmpty &&
        (code.toUpperCase().contains(_search.toUpperCase()) ||
            title.toUpperCase().contains(_search.toUpperCase()));
    return Tooltip(
      message: title.isEmpty ? code : '$code — $title',
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 4, 4, 4),
        decoration: BoxDecoration(
          color:
              highlighted
                  ? scheme.primary.withValues(alpha: 0.14)
                  : scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: AppDesign.chipBorderRadius(context),
          border: Border.all(
            color:
                highlighted
                    ? scheme.primary.withValues(alpha: 0.5)
                    : scheme.outline.withValues(alpha: 0.18),
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                code,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                ),
              ),
              AppRemoveButton(
                tooltip: 'Remove $code',
                onPressed: () => _removeCode(groupIndex, code),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

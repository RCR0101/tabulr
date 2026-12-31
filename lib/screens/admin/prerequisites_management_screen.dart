import 'package:flutter/material.dart';
import '../../models/admin_todo.dart' show countOf;
import '../../models/prerequisite.dart';
import '../../repositories/prerequisites_repository.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/courses_master_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../utils/page_transitions.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../widgets/common/app_search_field.dart';
import '../../widgets/common/course_picker.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/app_dropdown.dart';

/// Admin CRUD for course prerequisites (`reference/prerequisites/courses`).
class PrerequisitesManagementScreen extends StatefulWidget {
  const PrerequisitesManagementScreen({super.key});

  @override
  State<PrerequisitesManagementScreen> createState() =>
      _PrerequisitesManagementScreenState();
}

class _PrerequisitesManagementScreenState
    extends State<PrerequisitesManagementScreen> {
  final _repo = PrerequisitesRepository();
  final _masterService = CoursesMasterService();
  final _searchCtrl = TextEditingController();

  /// Courses that actually have prerequisites — the managed entries shown by
  /// default. Searching instead queries the full course master.
  List<CoursePrerequisites> _withPrereqs = [];
  Map<String, CoursePrerequisites> _prereqByCode = {};
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      if (!_masterService.isLoaded) await _masterService.loadForCampus();
      _withPrereqs = await _repo.getCoursesWithPrerequisites();
      _withPrereqs.sort((a, b) => a.courseCode.compareTo(b.courseCode));
      _prereqByCode = {for (final c in _withPrereqs) c.courseCode: c};
    } catch (e) {
      ToastService.showError('Failed to load prerequisites');
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Course-master entries matching the current query (full catalog, not just
  /// timetable courses).
  List<CourseMasterEntry> _masterMatches() {
    final q = _query.toUpperCase();
    final list =
        _masterService.allCourses
            .where(
              (c) =>
                  c.courseCode.toUpperCase().contains(q) ||
                  c.title.toUpperCase().contains(q),
            )
            .toList()
          ..sort((a, b) => a.courseCode.compareTo(b.courseCode));
    return list.take(60).toList();
  }

  Future<void> _openEditor(CoursePrerequisites? existing) async {
    final saved = await Navigator.push<bool>(
      context,
      FadeSlidePageRoute(
        page: _PrereqEditorScreen(existing: existing),
      ),
    );
    if (saved == true) _load();
  }

  /// Open the editor for any master course — loads its existing prereqs if it
  /// has a stored entry, otherwise seeds an empty (locked-code) entry.
  Future<void> _openEditorForCode(String code) async {
    try {
      // Below, "couldn't read" and "has none" look the same, and saving the
      // second over the first would lose what is stored.
      await _repo.getAllCourses(limit: 1);
    } catch (_) {
      ToastService.showError("Couldn't load the prerequisites. Try again.");
      return;
    }
    if (!mounted) return;
    final existing =
        _prereqByCode[code] ??
        await _repo.getCoursePrerequisites(code) ??
        CoursePrerequisites(
          courseCode: code,
          groups: const [],
          hasPrerequisites: false,
        );
    await _openEditor(existing);
  }

  Future<void> _delete(CoursePrerequisites course) async {
    final ok = await AppDialog.confirm(
      context: context,
      title: 'Delete prerequisites?',
      message: 'Remove prerequisites for ${course.courseCode}?',
      confirmLabel: 'Delete',
      isDangerous: true,
    );
    if (ok) {
      try {
        await _repo.deleteCoursePrerequisites(course.courseCode);
        ToastService.showSuccess('Deleted ${course.courseCode}');
        _load();
      } catch (e) {
        ToastService.showError('Delete failed');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Prerequisites'),
        body: const Center(child: Text('Admin access required')),
      );
    }
    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Prerequisites'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditor(null),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add course'),
      ),
      body: AdminWorkspace(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDesign.spacingMd,
                AppDesign.spacingSm + 4,
                AppDesign.spacingMd,
                AppDesign.spacingSm,
              ),
              child: AppSearchField(
                controller: _searchCtrl,
                hint: 'Search any course by code or title',
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
            ),
            if (_query.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingMd),
                child: Text(
                  'Only courses with prerequisites are listed. Search to see any course in the catalogue.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            Expanded(child: _loading ? const GenericListSkeleton() : _list()),
          ],
        ),
      ),
    );
  }

  /// Courses that have prerequisites; a search looks through the whole
  /// catalogue instead.
  Widget _list() {
    final codes = [
      for (final c in _query.isEmpty ? _withPrereqs : const <CoursePrerequisites>[]) c.courseCode,
      for (final c in _query.isEmpty ? const <CourseMasterEntry>[] : _masterMatches()) c.courseCode,
    ];
    if (codes.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.account_tree_rounded,
        title: _query.isEmpty ? 'No prerequisites yet' : 'No course matches',
        subtitle: _query.isEmpty
            ? 'Search for a course to add some.'
            : 'Nothing in the catalogue matches "$_query".',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      itemCount: codes.length,
      itemBuilder: (_, i) {
        final code = codes[i];
        final entry = _prereqByCode[code];
        final title = _masterService.getTitle(code);
        return AdminListRow(
          title: title.isEmpty ? code : '$code · $title',
          subtitle: entry == null || entry.groups.isEmpty
              ? 'No prerequisites'
              : countOf(entry.groups.length, 'requirement'),
          trailing: entry == null
              ? null
              : IconButton(
                  tooltip: 'Delete',
                  icon: Icon(Icons.delete_outline_rounded, size: 20, color: Theme.of(context).colorScheme.error),
                  onPressed: () => _delete(entry),
                ),
          onTap: () => _openEditorForCode(code),
        );
      },
    );
  }
}

/// Editor for a single course's prerequisites.
class _PrereqEditorScreen extends StatefulWidget {
  final CoursePrerequisites? existing;
  const _PrereqEditorScreen({this.existing});

  @override
  State<_PrereqEditorScreen> createState() => _PrereqEditorScreenState();
}

class _PrereqEditorScreenState extends State<_PrereqEditorScreen> {
  final _repo = PrerequisitesRepository();
  final _masterService = CoursesMasterService();

  static const _types = ['pre', 'co/pre', 'nan'];
  static const _typeLabels = {
    'pre': 'Prerequisite',
    'co/pre': 'Co-requisite',
    'nan': 'Unclear',
  };

  late final TextEditingController _codeCtrl;
  late bool _hasPrereqs;
  late List<_GroupDraft> _groups;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _codeCtrl = TextEditingController(text: e?.courseCode ?? '');
    _hasPrereqs = e?.hasPrerequisites ?? false;
    _groups =
        e?.groups
            .map(
              (g) => _GroupDraft(
                g.options.map((o) => o.courseCode).toList(),
                g.type,
              ),
            )
            .toList() ??
        [];
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    super.dispose();
  }

  /// Adds a new requirement (a group starting with one option).
  Future<void> _addGroup() async {
    final code = await _pickCourse('Add requirement');
    if (code == null || code.isEmpty) return;
    setState(() => _groups.add(_GroupDraft([code.toUpperCase()], 'pre')));
  }

  /// Adds another acceptable course to an existing requirement (an OR option).
  Future<void> _addOption(int groupIndex) async {
    final code = await _pickCourse('Add alternative course');
    if (code == null || code.isEmpty) return;
    final c = code.toUpperCase();
    setState(() {
      if (!_groups[groupIndex].codes.contains(c)) {
        _groups[groupIndex].codes.add(c);
      }
    });
  }

  Future<String?> _pickCourse(String title) => pickCourse(
    context,
    title: title,
    allowUnlisted: true,
    search: (q) => searchCatalog(_masterService.allCourses, q),
  );

  Future<void> _save() async {
    final code = _codeCtrl.text.trim().toUpperCase();
    if (code.isEmpty) {
      ToastService.showError('Enter a course code');
      return;
    }
    setState(() => _saving = true);
    try {
      final groups =
          _hasPrereqs
              ? _groups
                  .where((g) => g.codes.isNotEmpty)
                  .map(
                    (g) => PrerequisiteGroup(
                      g.codes
                          .map((c) => Prerequisite(courseCode: c, type: g.type))
                          .toList(),
                    ),
                  )
                  .toList()
              : <PrerequisiteGroup>[];
      await _repo.saveCoursePrerequisites(
        CoursePrerequisites(
          courseCode: code,
          groups: groups,
          hasPrerequisites: _hasPrereqs && groups.isNotEmpty,
          // Not editable here, but the save replaces the whole document.
          erpGroups: widget.existing?.erpGroups ?? const [],
        ),
      );
      ToastService.showSuccess('Saved $code');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      ToastService.showError('Save failed');
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isNew = widget.existing == null;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: isNew ? 'Add Prerequisites' : 'Edit Prerequisites',
      ),
      body: ListView(
        padding: const EdgeInsets.all(AppDesign.spacingMd),
        children: [
          TextField(
            controller: _codeCtrl,
            enabled: isNew,
            textCapitalization: TextCapitalization.characters,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Course Code',
              hint: 'e.g. CS F211',
            ),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Has prerequisites'),
            value: _hasPrereqs,
            onChanged: (v) => setState(() => _hasPrereqs = v),
          ),
          if (_hasPrereqs) ...[
            const SizedBox(height: AppDesign.spacingSm),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Requirements (each must be met)',
                  style: _labelStyle(scheme),
                ),
                AppButton(
                  label: 'Add requirement',
                  icon: Icons.add_rounded,
                  variant: AppButtonVariant.ghost,
                  onTap: _addGroup,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'A requirement with more than one course is satisfied by any one '
              'of them (cross-listed equivalents or alternatives).',
              style: TextStyle(fontSize: 11, color: AppDesign.muted(context)),
            ),
            const SizedBox(height: 8),
            if (_groups.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No requirements added',
                  style: TextStyle(
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                    color: AppDesign.muted(context),
                  ),
                ),
              )
            else
              for (var i = 0; i < _groups.length; i++)
                _groupCard(i, scheme, context),
          ],
          const SizedBox(height: AppDesign.spacingLg),
          AppButton(
            label: 'Save',
            icon: Icons.check_rounded,
            isLoading: _saving,
            onTap: _saving ? null : _save,
            expand: true,
          ),
        ],
      ),
    );
  }

  Widget _groupCard(int index, ColorScheme scheme, BuildContext context) {
    final g = _groups[index];
    final isChoice = g.codes.length > 1;
    return Container(
      margin: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Requirement ${index + 1}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              IconButton(
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 18,
                  color: scheme.error.withValues(alpha: 0.8),
                ),
                tooltip: 'Remove requirement',
                onPressed: () => setState(() => _groups.removeAt(index)),
              ),
            ],
          ),
          // Type applies to the whole requirement.
          AppDropdown<String>(
            isExpanded: true,
            value: _types.contains(g.type) ? g.type : 'pre',
            textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
            items:
                _types
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(_typeLabels[t] ?? t),
                      ),
                    )
                    .toList(),
            onChanged: (v) => setState(() => g.type = v ?? 'pre'),
          ),
          if (isChoice) ...[
            const SizedBox(height: 2),
            Text(
              'Any one of:',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppDesign.muted(context),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final code in g.codes)
                Chip(
                  label: Text(code, style: const TextStyle(fontSize: 12)),
                  deleteIcon: const Icon(Icons.close, size: 15),
                  onDeleted:
                      () => setState(() {
                        g.codes.remove(code);
                        if (g.codes.isEmpty) _groups.removeAt(index);
                      }),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 15),
                label: const Text(
                  'Alternative',
                  style: TextStyle(fontSize: 12),
                ),
                onPressed: () => _addOption(index),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }

  TextStyle _labelStyle(ColorScheme scheme) => TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: scheme.onSurface.withValues(alpha: AppDesign.opacityMedium),
  );
}

/// Mutable working copy of one requirement group while editing.
class _GroupDraft {
  final List<String> codes;
  String type;
  _GroupDraft(this.codes, this.type);
}

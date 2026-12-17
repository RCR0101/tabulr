import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../utils/debouncer.dart';
import '../../services/data/admin_data_service.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/auth_service.dart';
import '../../services/data/campus_service.dart';
import '../../services/ui/toast_service.dart';
import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_search_field.dart';
import '../../widgets/common/shimmer_loading.dart';

class ProfessorManagementScreen extends StatefulWidget {
  const ProfessorManagementScreen({super.key});

  @override
  State<ProfessorManagementScreen> createState() =>
      _ProfessorManagementScreenState();
}

Widget _profBadge(BuildContext context, String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: AppDesign.chipBorderRadius(context),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

class _ProfessorManagementScreenState extends State<ProfessorManagementScreen> {
  static const _campusIds = CampusConstants.ids;
  static const _campusLabels = CampusConstants.labels;

  final _crud = AdminDataService();
  // Kept across rebuilds: a fresh stream per build would resubscribe to
  // Firestore on every search keystroke.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? _reports;
  String? _reportsCampus;
  final _searchController = TextEditingController();
  final _debounce = Debouncer(duration: const Duration(milliseconds: 400));
  List<Map<String, dynamic>> _profs = [];
  bool _loading = true;
  String _campusId = CampusService.campusId;

  @override
  void initState() {
    super.initState();
    // Force one fresh read per screen visit; the debounced search
    // keystrokes afterwards are served from the cached rows.
    _load(force: true);
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce.dispose();
    super.dispose();
  }

  void _switchCampus() {
    final idx = (_campusIds.indexOf(_campusId) + 1) % _campusIds.length;
    setState(() => _campusId = _campusIds[idx]);
    _load();
  }

  /// Campus switches and searches overlap; a slower earlier load landing
  /// last would list one campus's rows under another, and editing one would
  /// then write it into the wrong campus.
  int _loadSeq = 0;

  Future<void> _load({bool force = false}) async {
    final seq = ++_loadSeq;
    setState(() => _loading = true);
    try {
      final q = _searchController.text.trim();
      final rows = await _crud.fetchProfessors(
        _campusId,
        query: q.isEmpty ? null : q,
        forceRefresh: force,
      );
      if (seq != _loadSeq) return;
      _profs = rows;
    } catch (e) {
      if (seq != _loadSeq) return;
      ToastService.showError('Failed to load professors');
    }
    if (mounted) setState(() => _loading = false);
  }

  void _onSearchChanged(String _) {
    _debounce.run(_load);
  }

  Future<void> _showDialog({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final nameCtrl = TextEditingController(
      text: existing?['name']?.toString() ?? '',
    );
    final chamberCtrl = TextEditingController(
      text: existing?['chamber']?.toString() ?? '',
    );
    final emailCtrl = TextEditingController(
      text: existing?['email']?.toString() ?? '',
    );
    final contactCtrl = TextEditingController(
      text: existing?['contact']?.toString() ?? '',
    );

    bool saving = false;

    await AppDialog.adaptive<void>(
      context: context,
      title: isNew ? 'Add Professor' : 'Edit Professor',
      icon: isNew ? Icons.person_add_rounded : Icons.edit_rounded,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;

          Widget field(
            String label,
            TextEditingController ctrl, {
            TextInputType? keyboardType,
          }) {
            return Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
              child: TextField(
                controller: ctrl,
                keyboardType: keyboardType,
                style: AppDesign.fieldText(context, size: 13),
                decoration: AppDesign.inputDecoration(
                  ctx,
                  label: label,
                  hint: label,
                ),
              ),
            );
          }

          final scheduleCount = (existing?['schedule'] as List?)?.length ?? 0;

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      field('Name', nameCtrl),
                      field('Chamber', chamberCtrl),
                      field(
                        'Email',
                        emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                      ),
                      field(
                        'Contact',
                        contactCtrl,
                        keyboardType: TextInputType.phone,
                      ),
                      if (!isNew && scheduleCount > 0)
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest.withValues(
                              alpha: 0.2,
                            ),
                            borderRadius: AppDesign.cardBorderRadius(ctx),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 16,
                                color: AppDesign.muted(ctx),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$scheduleCount schedule entries (managed via rebuild)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppDesign.muted(ctx),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    if (!isNew)
                      AppButton(
                        label: 'Delete',
                        icon: Icons.delete_outline_rounded,
                        variant: AppButtonVariant.danger,
                        onTap:
                            saving
                                ? null
                                : () async {
                                  final confirm = await AppDialog.confirm(
                                    context: ctx,
                                    title: 'Delete Professor',
                                    message: 'Delete ${nameCtrl.text}?',
                                    isDangerous: true,
                                  );
                                  if (confirm && ctx.mounted) {
                                    try {
                                      await _crud.deleteProfessor(
                                        _campusId,
                                        existing['docId'],
                                      );
                                      ToastService.showSuccess('Deleted');
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      _load();
                                    } catch (e) {
                                      ToastService.showError('Delete failed');
                                    }
                                  }
                                },
                      ),
                    const Spacer(),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      onTap: saving ? null : () => Navigator.pop(ctx),
                    ),
                    const SizedBox(width: 8),
                    AppButton(
                      label: 'Save',
                      icon: Icons.check_rounded,
                      isLoading: saving,
                      onTap:
                          saving
                              ? null
                              : () async {
                                final name = nameCtrl.text.trim();
                                if (name.isEmpty) {
                                  ToastService.showError('Name required');
                                  return;
                                }
                                setDialogState(() => saving = true);
                                try {
                                  final docId =
                                      isNew
                                          ? name.toLowerCase().replaceAll(
                                            RegExp(r'\s+'),
                                            '_',
                                          )
                                          : existing['docId'];
                                  final data = <String, dynamic>{
                                    'name': name,
                                    'chamber':
                                        chamberCtrl.text.trim().isEmpty
                                            ? 'Unavailable'
                                            : chamberCtrl.text.trim(),
                                    'updatedAt':
                                        DateTime.now().toIso8601String(),
                                  };
                                  if (isNew) {
                                    data['id'] = docId;
                                    data['createdAt'] =
                                        DateTime.now().toIso8601String();
                                    data['schedule'] = [];
                                  }
                                  final email = emailCtrl.text.trim();
                                  final contact = contactCtrl.text.trim();
                                  if (email.isNotEmpty) {
                                    data['email'] = email;
                                  }
                                  if (contact.isNotEmpty) {
                                    data['contact'] = contact;
                                  }
                                  await _crud.saveProfessor(
                                    _campusId,
                                    docId,
                                    data,
                                  );
                                  ToastService.showSuccess('Saved');
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  _load();
                                } catch (e) {
                                  ToastService.showError('Save failed');
                                } finally {
                                  if (ctx.mounted) {
                                    setDialogState(() => saving = false);
                                  }
                                }
                              },
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    chamberCtrl.dispose();
    emailCtrl.dispose();
    contactCtrl.dispose();
  }

  /// Chambers students reported for this campus. Hidden when there are none.
  Widget _buildChamberReports() {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: _reportsCampus == _campusId
          ? _reports
          : (_reports = _crud.pendingChamberSuggestions(_reportsCampus = _campusId)),
      builder: (context, snap) {
        final docs = snap.data ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        final reviewer = AuthService().userEmail ?? 'admin';
        return Padding(
          padding: const EdgeInsets.fromLTRB(
              AppDesign.spacingMd, 0, AppDesign.spacingMd, AppDesign.spacingSm),
          child: Card(
            child: ExpansionTile(
              initiallyExpanded: true,
              leading: Icon(Icons.edit_location_alt_outlined, color: AppDesign.warning(context)),
              title: Text('${docs.length} chamber report${docs.length == 1 ? '' : 's'} from students'),
              children: [
                for (final d in docs)
                  ListTile(
                    title: Text('${d.data()['professorName']} → ${d.data()['chamber']}'),
                    subtitle: Text('${d.data()['submittedBy']}'),
                    trailing: Wrap(spacing: 4, children: [
                      TextButton(
                        onPressed: () => _crud.rejectChamberSuggestion(d.reference, reviewer: reviewer),
                        child: const Text('Reject'),
                      ),
                      FilledButton.tonal(
                        onPressed: () async {
                          try {
                            await _crud.acceptChamberSuggestion(d, reviewer: reviewer);
                            ToastService.showSuccess('Chamber updated');
                            _load(force: true);
                          } catch (e) {
                            ToastService.showError('Could not apply: $e');
                          }
                        },
                        child: const Text('Accept'),
                      ),
                    ]),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Professor Management'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Professor Management'),
      floatingActionButton: FloatingActionButton(
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        backgroundColor: scheme.primary,
        onPressed: () => _showDialog(),
        child: const Icon(Icons.person_add_rounded, color: Colors.white),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: Row(
              children: [
                InkWell(
                  onTap: _switchCampus,
                  borderRadius: AppDesign.buttonBorderRadius(context),
                  child: _profBadge(
                    context,
                    _campusLabels[_campusId]!,
                    scheme.primary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppSearchField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    hint: 'Search by name or chamber...',
                  ),
                ),
              ],
            ),
          ),
          _buildChamberReports(),
          if (_loading)
            const Expanded(child: GenericListSkeleton())
          else if (_profs.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'No professors found',
                  style: TextStyle(color: AppDesign.muted(context)),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingMd,
                ),
                itemCount: _profs.length,
                itemBuilder: (_, i) {
                  final p = _profs[i];
                  final name = p['name']?.toString() ?? '';
                  final chamber = p['chamber']?.toString() ?? 'Unavailable';
                  final email = p['email']?.toString() ?? '';
                  final schedCount = (p['schedule'] as List?)?.length ?? 0;
                  final unavailable = chamber == 'Unavailable';

                  return Card(
                    elevation: 0,
                    surfaceTintColor: Colors.transparent,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppDesign.cardBorderRadius(context),
                      side: BorderSide(
                        color: scheme.outline.withValues(alpha: 0.12),
                      ),
                    ),
                    child: InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap: () => _showDialog(existing: p),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color:
                                  unavailable
                                      ? scheme.error
                                      : AppDesign.success(context),
                              width: 3,
                            ),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    name,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      _profBadge(
                                        context,
                                        chamber,
                                        unavailable
                                            ? scheme.error
                                            : AppDesign.success(context),
                                      ),
                                      if (email.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Icon(
                                          Icons.email_outlined,
                                          size: 14,
                                          color: AppDesign.muted(context),
                                        ),
                                      ],
                                      if (schedCount > 0) ...[
                                        const SizedBox(width: 6),
                                        _profBadge(
                                          context,
                                          '$schedCount classes',
                                          scheme.primary,
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: AppDesign.muted(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

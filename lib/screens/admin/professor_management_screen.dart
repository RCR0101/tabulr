import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'campus_search_state.dart';
import '../../services/data/admin_data_service.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/auth_service.dart';
import '../../services/ui/toast_service.dart';
import '../../models/admin_todo.dart' show countOf;
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/common/shimmer_loading.dart';

class ProfessorManagementScreen extends StatefulWidget {
  const ProfessorManagementScreen({super.key, this.campusId});

  /// The campus to start on; otherwise the admin's own.
  final String? campusId;

  @override
  State<ProfessorManagementScreen> createState() =>
      _ProfessorManagementScreenState();
}

class _ProfessorManagementScreenState extends CampusSearchState<ProfessorManagementScreen> {
  final _crud = AdminDataService();
  // Kept across rebuilds: a fresh stream per build would resubscribe to
  // Firestore on every search keystroke.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? _reports;
  String? _reportsCampus;
  @override
  CampusFetch get fetchRows => _crud.fetchProfessors;

  @override
  String get loadError => 'Failed to load professors';

  @override
  String get initialCampus => widget.campusId ?? super.initialCampus;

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

    await AppDialog.open<void>(
      context: context,
      dismissible: false,
      builder: (_) => StatefulBuilder(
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
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  ctx,
                  label: label,
                  hint: label,
                ),
              ),
            );
          }

          final scheduleCount = (existing?['schedule'] as List?)?.length ?? 0;

          return AppDialogFrame(
            title: isNew ? 'Add Professor' : 'Edit Professor',
            icon: isNew ? Icons.person_add_rounded : Icons.edit_rounded,
            content: Column(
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
            actions: [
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
                                    title: 'Delete professor?',
                                    confirmLabel: 'Delete',
                                    message: 'Delete ${nameCtrl.text}?',
                                    isDangerous: true,
                                  );
                                  if (confirm && ctx.mounted) {
                                    try {
                                      await _crud.deleteProfessor(
                                        campusId,
                                        existing['docId'],
                                      );
                                      ToastService.showSuccess('Deleted');
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      loadRows();
                                    } catch (e) {
                                      ToastService.showError('Delete failed');
                                    }
                                  }
                                },
                      ),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      onTap: saving ? null : () => Navigator.pop(ctx),
                    ),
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
                                  if (email.isNotEmpty && !RegExp(r'^\S+@\S+\.\S+$').hasMatch(email)) {
                                    ToastService.showError('That email address isn’t complete');
                                    return;
                                  }
                                  final contact = contactCtrl.text.trim();
                                  data['email'] = email.isEmpty ? null : email;
                                  data['contact'] =
                                      contact.isEmpty ? null : contact;
                                  await _crud.saveProfessor(
                                    campusId,
                                    docId,
                                    data,
                                  );
                                  ToastService.showSuccess('Saved');
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  loadRows();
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
          );
        },
      ),
    );
  }

  /// Chambers students reported for this campus. Hidden when there are none.
  Widget _buildChamberReports() {
    return StreamBuilder<List<QueryDocumentSnapshot<Map<String, dynamic>>>>(
      stream: _reportsCampus == campusId
          ? _reports
          : (_reports = _crud.pendingChamberSuggestions(_reportsCampus = campusId)),
      builder: (context, snap) {
        final docs = snap.data ?? const [];
        if (docs.isEmpty) return const SizedBox.shrink();
        final reviewer = AuthService().userEmail ?? 'admin';
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppDesign.spacingMd,
            0,
            AppDesign.spacingMd,
            AppDesign.spacingSm,
          ),
          child: AdminSection(
            title: 'Corrections from students',
            subtitle: countOf(docs.length, 'chamber to check', 'chambers to check'),
            padding: EdgeInsets.zero,
            // A long queue scrolls on its own, so the list below stays reachable.
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final d in docs)
                    ListTile(
                      title: Text('${d.data()['professorName']} → ${d.data()['chamber']}'),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${d.data()['submittedBy']}'),
                          Wrap(
                            spacing: 4,
                            children: [
                              TextButton(
                                onPressed: () =>
                                    _crud.rejectChamberSuggestion(d.reference, reviewer: reviewer),
                                child: const Text('Reject'),
                              ),
                              FilledButton.tonal(
                                onPressed: () async {
                                  try {
                                    await _crud.acceptChamberSuggestion(d, reviewer: reviewer);
                                    ToastService.showSuccess('Chamber updated');
                                    loadRows(force: true);
                                  } catch (e) {
                                    ToastService.showError('Could not apply: $e');
                                  }
                                },
                                child: const Text('Accept'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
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
        appBar: AppDesign.appBar(context, title: 'Professor Chambers'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    final searching = searchController.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Professor Chambers'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showDialog(),
        icon: const Icon(Icons.person_add_rounded),
        label: const Text('Add professor'),
      ),
      body: AdminWorkspace(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            AdminCampusBar(
              campusId: campusId,
              onCampus: switchCampus,
              controller: searchController,
              onSearch: searchChanged,
              hint: 'Search by name or chamber',
            ),
            _buildChamberReports(),
            Expanded(
              child: loading
                  ? const GenericListSkeleton()
                  : rows.isEmpty
                      ? EmptyStateWidget(
                          icon: Icons.person_search_rounded,
                          title: searching ? 'No professor matches' : 'No professors yet',
                          subtitle: searching
                              ? 'Try a surname or a chamber number.'
                              : 'Add one here, or rebuild schedules from the dashboard.',
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 88),
                          itemCount: rows.length,
                          itemBuilder: (_, i) => _row(rows[i]),
                        ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(Map<String, dynamic> p) {
    final chamber = p['chamber']?.toString() ?? 'Unavailable';
    final missing = chamber == 'Unavailable' || chamber.trim().isEmpty;
    final classes = (p['schedule'] as List?)?.length ?? 0;
    return AdminListRow(
      title: p['name']?.toString() ?? '',
      subtitle: [
        missing ? 'No chamber yet' : chamber,
        if ((p['email']?.toString() ?? '').isEmpty) 'no email',
        if (classes > 0) countOf(classes, 'class', 'classes'),
      ].join(' · '),
      subtitleIsProblem: missing,
      onTap: () => _showDialog(existing: p),
    );
  }
}

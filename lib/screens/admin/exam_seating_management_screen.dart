import '../../utils/datetime_utils.dart';
import 'package:flutter/material.dart';
import '../../widgets/admin/admin_field_pair.dart';
import 'campus_search_state.dart';
import '../../services/data/admin_data_service.dart';
import '../../services/data/admin_service.dart';
import '../../services/ui/toast_service.dart';
import '../../models/admin_todo.dart' show countOf;
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../utils/course_code.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/admin/admin_workspace.dart';

class ExamSeatingManagementScreen extends StatefulWidget {
  const ExamSeatingManagementScreen({super.key});

  @override
  State<ExamSeatingManagementScreen> createState() =>
      _ExamSeatingManagementScreenState();
}

class _ExamSeatingManagementScreenState
    extends CampusSearchState<ExamSeatingManagementScreen> {
  final _crud = AdminDataService();
  @override
  CampusFetch get fetchRows => _crud.fetchExamSeating;

  @override
  String get loadError => 'Failed to load exam seating';

  Future<void> _showDialog({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final codeCtrl = TextEditingController(
      text: docIdToCourseCode(existing?['docId']?.toString() ?? ''),
    );
    final dateCtrl = TextEditingController(
      text: existing?['exam_date']?.toString() ?? '',
    );

    final rooms = <Map<String, dynamic>>[];
    if (existing?['rooms'] is List) {
      for (final r in existing!['rooms'] as List) {
        rooms.add(Map<String, dynamic>.from(r as Map));
      }
    }

    bool saving = false;

    await AppDialog.open<void>(
      context: context,
      dismissible: false,
      builder:
          (_) => StatefulBuilder(
            builder: (ctx, setDialogState) {
              final scheme = Theme.of(ctx).colorScheme;
              final accent = scheme.primary;

              Widget roomCard(int idx) {
                final r = rooms[idx];
                // Preserve the correct field state when a sibling room is removed.
                return Container(
                  key: ObjectKey(r),
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest.withValues(
                      alpha: 0.2,
                    ),
                    borderRadius: AppDesign.cardBorderRadius(ctx),
                  ),
                  child: Column(
                    children: [
                      AdminFieldPair(
                        firstFlex: 3,
                        secondFlex: 2,
                        first: Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                initialValue: r['roomNo']?.toString() ?? '',
                                style: AppDesign.fieldText(context, size: 14),
                                decoration: AppDesign.inputDecoration(
                                  ctx,
                                  label: 'Room No',
                                  dense: true,
                                ),
                                onChanged: (v) => r['roomNo'] = v,
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 18,
                                color: scheme.error,
                              ),
                              onPressed:
                                  () =>
                                      setDialogState(() => rooms.removeAt(idx)),
                              tooltip: 'Remove room',
                              padding: const EdgeInsets.only(left: 8),
                              constraints: const BoxConstraints(
                                minWidth: 28,
                                minHeight: 28,
                              ),
                            ),
                          ],
                        ),
                        second: TextFormField(
                          initialValue: r['studentCount']?.toString() ?? '',
                          keyboardType: TextInputType.number,
                          style: AppDesign.fieldText(context, size: 14),
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            label: 'Student count',
                            dense: true,
                          ).copyWith(
                            floatingLabelBehavior: FloatingLabelBehavior.always,
                          ),
                          onChanged: (v) => r['studentCount'] = int.tryParse(v),
                        ),
                      ),
                      const SizedBox(height: 6),
                      AdminFieldPair(
                        first: TextFormField(
                          initialValue: r['idFrom']?.toString() ?? '',
                          style: AppDesign.fieldText(context, size: 12),
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            label: 'ID From',
                            dense: true,
                          ),
                          onChanged: (v) => r['idFrom'] = v,
                        ),
                        second: TextFormField(
                          initialValue: r['idTo']?.toString() ?? '',
                          style: AppDesign.fieldText(context, size: 12),
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            label: 'ID To',
                            dense: true,
                          ),
                          onChanged: (v) => r['idTo'] = v,
                        ),
                      ),
                    ],
                  ),
                );
              }

              return AppDialogFrame(
                title: isNew ? 'Add Exam Seating' : 'Edit Exam Seating',
                icon: isNew ? Icons.add_rounded : Icons.edit_rounded,
                content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppDesign.spacingSm,
                      ),
                      child: TextField(
                        controller: codeCtrl,
                        readOnly: !isNew,
                        style: AppDesign.fieldText(context, size: 14),
                        decoration: AppDesign.inputDecoration(
                          ctx,
                          label: 'Course Code',
                          hint: 'e.g. CS F111',
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(
                        bottom: AppDesign.spacingSm,
                      ),
                      child: TextField(
                        controller: dateCtrl,
                        style: AppDesign.fieldText(context, size: 14),
                        decoration: AppDesign.inputDecoration(
                          ctx,
                          label: 'Exam Date',
                          hint: 'e.g. 07/05/2026',
                        ),
                      ),
                    ),
                    const Divider(),
                    Row(
                      children: [
                        Text(
                          'Rooms',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: scheme.onSurface,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          icon: Icon(
                            Icons.add_rounded,
                            size: 16,
                            color: accent,
                          ),
                          label: Text(
                            'Add Room',
                            style: TextStyle(fontSize: 12, color: accent),
                          ),
                          onPressed:
                              () => setDialogState(
                                () => rooms.add({
                                  'roomNo': '',
                                  'idFrom': null,
                                  'idTo': null,
                                  'studentCount': null,
                                }),
                              ),
                        ),
                      ],
                    ),
                    for (var i = 0; i < rooms.length; i++) roomCard(i),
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
                                  title: 'Delete seating?',
                                  confirmLabel: 'Delete',
                                  message:
                                      'Delete seating for ${codeCtrl.text}?',
                                  isDangerous: true,
                                );
                                if (confirm && ctx.mounted) {
                                  try {
                                    await _crud.deleteExamSeating(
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
                              final code = codeCtrl.text.trim();
                              if (code.isEmpty) {
                                ToastService.showError('Course code required');
                                return;
                              }
                              final date = dateCtrl.text.trim();
                              if (date.isNotEmpty && parseExamDate(date) == null) {
                                ToastService.showError('Exam date isn’t a date. Try 07/05/2026');
                                return;
                              }
                              setDialogState(() => saving = true);
                              try {
                                final docId =
                                    isNew
                                        ? code.replaceAll(RegExp(r'\s+'), '_')
                                        : existing['docId'];
                                await _crud.saveExamSeating(campusId, docId, {
                                  'exam_date': date,
                                  'rooms': rooms,
                                });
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

  @override
  Widget build(BuildContext context) {
    if (!AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Exam Seating'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    final searching = searchController.text.trim().isNotEmpty;
    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Exam Seating'),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showDialog(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add course'),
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
              hint: 'Search by course code',
            ),
            Expanded(
              child: loading
                  ? const GenericListSkeleton()
                  : rows.isEmpty
                      ? EmptyStateWidget(
                          icon: Icons.event_seat_rounded,
                          title: searching ? 'No course matches' : 'No exam seating yet',
                          subtitle: searching
                              ? 'Try the full code, like CS F211.'
                              : 'Upload the seating PDF from the dashboard, or add a course by hand.',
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

  Widget _row(Map<String, dynamic> e) {
    final date = e['exam_date']?.toString() ?? '';
    final rooms = (e['rooms'] as List?)?.length ?? 0;
    return AdminListRow(
      title: docIdToCourseCode(e['docId']?.toString() ?? ''),
      subtitle: [
        date.isEmpty ? 'No exam date' : date,
        rooms == 0 ? 'no rooms' : countOf(rooms, 'room'),
      ].join(' · '),
      subtitleIsProblem: date.isEmpty || rooms == 0,
      onTap: () => _showDialog(existing: e),
    );
  }
}

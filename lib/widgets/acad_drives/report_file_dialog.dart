import 'package:flutter/material.dart';

import '../../models/acad_file.dart';
import '../../services/data/acad_drives_service.dart';
import '../../services/data/auth_service.dart';
import '../../services/ui/secure_logger.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// Lets a student flag a misfiled or broken file; admins review the reports.
Future<void> reportAcadFile(
  BuildContext context,
  AcadFile file, {
  String? course,
}) async {
  if (!AuthService().isBitsAccount) {
    ToastService.showInfo('Sign in with your BITS email to report a file.');
    return;
  }
  final report = await AppDialog.open<({String reason, String note})>(
    context: context,
    builder: (_) => _ReportFileDialog(file.name),
  );
  if (report == null) return;
  try {
    await AcadDrivesService().reportFile({
      'fileId': file.id,
      'fileName': file.name,
      if (course != null) 'courseCode': course,
      'reason': report.reason,
      if (report.note.isNotEmpty) 'note': report.note,
      'reportedBy': AuthService().userEmail,
      'status': 'open',
    });
    ToastService.showSuccess('Thanks. Someone will check this file.');
  } catch (e) {
    SecureLogger.warning('ACAD_DRIVES', 'Report failed', {'error': e.toString()});
    ToastService.showError("Couldn't send the report. Try again in a bit.");
  }
}

class _ReportFileDialog extends StatefulWidget {
  const _ReportFileDialog(this.fileName);

  final String fileName;

  @override
  State<_ReportFileDialog> createState() => _ReportFileDialogState();
}

class _ReportFileDialogState extends State<_ReportFileDialog> {
  static const _reasons = {
    'wrong_course': "It's for a different course",
    'wrong_type': "It's in the wrong section (like notes under past papers)",
    'wrong_exam_or_term': 'The exam or the year is wrong',
    'broken': "It won't open, or it's blank",
    'other': 'Something else',
  };

  String _reason = 'wrong_course';
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppDialogFrame(
    title: 'Report a problem',
    icon: Icons.flag_outlined,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.fileName, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 12),
        for (final e in _reasons.entries)
          AppDialogOption(
            title: e.value,
            selected: e.key == _reason,
            onTap: () => setState(() => _reason = e.key),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _note,
          maxLength: 500,
          maxLines: 2,
          decoration: AppDesign.inputDecoration(
            context,
            label: 'Anything else? (optional)',
            hint: 'Like which course it belongs to',
            dense: true,
          ),
        ),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => Navigator.pop(context),
      ),
      AppButton(
        label: 'Send report',
        onTap:
            () => Navigator.pop(context, (
              reason: _reason,
              note: _note.text.trim(),
            )),
      ),
    ],
  );
}

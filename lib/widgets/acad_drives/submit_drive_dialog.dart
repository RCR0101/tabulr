import '../../services/data/student_features.dart';
import 'package:flutter/material.dart';

import '../../models/acad_resource_type.dart';
import '../../services/data/acad_drives_service.dart';
import '../../services/data/auth_service.dart';
import '../../services/ui/secure_logger.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/app_dropdown.dart';
import '../common/course_picker_sheet.dart';

/// Sends a student's Drive link for review. The fields belong to the page, so
/// closing this by mistake keeps what was typed.
class SubmitDriveDialog extends StatefulWidget {
  const SubmitDriveDialog({
    super.key,
    required this.link,
    required this.title,
    required this.contributor,
    this.course,
  });

  final TextEditingController link;
  final TextEditingController title;
  final TextEditingController contributor;
  final String? course;

  @override
  State<SubmitDriveDialog> createState() => _SubmitDriveDialogState();
}

class _SubmitDriveDialogState extends State<SubmitDriveDialog> {
  // Optional hints: a course pins the whole drive to it when it syncs.
  late String? _course = widget.course;
  AcadResourceType? _type;
  bool _sending = false;

  Future<void> _submit() async {
    if (_sending) return;
    if (!StudentFeature.driveSubmissions.enabled) {
      ToastService.showInfo('Drive submissions are paused.');
      return;
    }
    final link = widget.link.text.trim();
    final title = widget.title.text.trim();
    final contributor = widget.contributor.text.trim();
    if (link.isEmpty || title.isEmpty || contributor.isEmpty) {
      ToastService.showError('Please fill in all required fields');
      return;
    }
    if (!link.startsWith('https://')) {
      ToastService.showError('The link has to start with https://');
      return;
    }

    setState(() => _sending = true);
    try {
      await AcadDrivesService().submitDriveLink({
        'driveLink': link,
        'title': title,
        'contributorName': contributor,
        'submittedBy': AuthService().userEmail ?? 'anonymous',
        'status': 'pending',
        if (_course != null) 'courseCode': _course,
        if (_type != null) 'resourceType': _type!.key,
      });
      ToastService.showSuccess(
        'Thank you! Your submission has been received and is pending approval.',
      );
      if (!mounted) return;
      widget.link.clear();
      widget.title.clear();
      widget.contributor.clear();
      AppDialog.closeIfOpen(context);
    } catch (e) {
      SecureLogger.error('UI', 'Failed to submit', e);
      ToastService.showError(
        'Couldn\'t send that link. Check your connection and try again.',
      );
      if (mounted) setState(() => _sending = false);
    }
  }

  /// [maxLength] is what firestore.rules accepts.
  Widget _field(
    TextEditingController controller,
    String label,
    String hint,
    int maxLength,
  ) => TextField(
    controller: controller,
    maxLength: maxLength,
    decoration: AppDesign.inputDecoration(
      context,
      label: label,
      hint: hint,
    ).copyWith(counterText: ''),
  );

  @override
  Widget build(BuildContext context) => AppDialogFrame(
    title: 'Share your notes or papers',
    subtitle: 'Goes live for everyone once it is checked',
    icon: Icons.cloud_upload_outlined,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _field(widget.link, 'Google Drive Link *', 'https://drive.google.com/file/d/...', 2047),
        const SizedBox(height: 16),
        _field(widget.title, 'Title *', 'e.g., Algorithm Analysis Notes', 199),
        const SizedBox(height: 16),
        _field(widget.contributor, 'Contributor Name *', 'Your name as it should appear', 99),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.school_outlined, size: 18),
          label: Text(_course == null
              ? 'Course (optional, leave empty for a multi-course drive)'
              : 'Course: $_course'),
          onPressed: () async {
            final picked = await showCoursePicker(context, title: 'Which course is this for?');
            if (picked == null || picked.isEmpty || !mounted) return;
            setState(() => _course = picked.first.courseCode);
          },
        ),
        const SizedBox(height: 16),
        AppDropdown<AcadResourceType?>(
          isExpanded: true,
          value: _type,
          decoration: AppDesign.inputDecoration(
            context,
            label: 'What is it? (optional)',
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('A mix / not sure')),
            for (final t in AcadResourceType.values)
              if (t != AcadResourceType.other)
                DropdownMenuItem(value: t, child: Text(t.label)),
          ],
          onChanged: (t) => setState(() => _type = t),
        ),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => Navigator.of(context).pop(),
      ),
      AppButton(
        label: 'Submit',
        isLoading: _sending,
        onTap: _sending ? null : _submit,
      ),
    ],
  );
}

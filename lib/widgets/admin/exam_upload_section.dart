import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../services/data/admin_service.dart';
import '../../services/ui/toast_service.dart';
import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dropdown.dart';
import 'admin_form.dart';

/// Exam seating from the PDF, for one campus.
class ExamUploadSection extends StatefulWidget {
  const ExamUploadSection({super.key, required this.campus});

  /// Also set from the to-do list, which opens a campus here.
  final ValueNotifier<String> campus;

  @override
  State<ExamUploadSection> createState() => _ExamUploadSectionState();
}

class _ExamUploadSectionState extends State<ExamUploadSection> with AdminForm {
  AdminService get _adminService => AdminService();

  PlatformFile? _examFile;

  final List<TextEditingController> _examHeaders = [TextEditingController()];

  bool _uploadingExam = false;

  String? _examResult;

  String? _examProgress;

  @override
  void initState() {
    super.initState();
    widget.campus.addListener(_campusChanged);
  }

  void _campusChanged() => setStateIfMounted(() {});

  @override
  void dispose() {
    widget.campus.removeListener(_campusChanged);
    for (final c in _examHeaders) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _uploadExamSeating() async {
    if (_examFile == null || _examFile!.bytes == null) return;
    setStateIfMounted(() {
      _uploadingExam = true;
      _examResult = null;
      _examProgress = 'Uploading PDF...';
    });
    try {
      setStateIfMounted(() => _examProgress = 'Processing exam seating...');
      final count = await _adminService.uploadExamSeating(
        campusCode: widget.campus.value,
        fileBytes: _examFile!.bytes!,
        fileName: _examFile!.name,
        excludeHeaders: getHeaders(_examHeaders),
      );
      setStateIfMounted(() {
        _examResult = 'Uploaded $count exams';
        _examProgress = null;
      });
      ToastService.showSuccess('Uploaded $count exams');
    } catch (e) {
      setStateIfMounted(() {
        _examResult = 'Error: $e';
        _examProgress = null;
      });
      ToastService.showError('Upload failed');
    } finally {
      setStateIfMounted(() => _uploadingExam = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return buildSection(
      title: 'Exam Seating Upload',
      subtitle: 'Add the seating PDF so students can find their rooms',
      icon: Icons.event_seat_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: AppDropdown<String>(
            value: widget.campus.value,
            items: [
              for (final c in CampusConstants.ids)
                DropdownMenuItem(value: c, child: Text(CampusConstants.labels[c] ?? c)),
            ],
            onChanged: (v) {
              if (v != null) widget.campus.value = v;
            },
          ),
        ),
        buildFilePicker(
          label: 'PDF File',
          file: _examFile,
          extensions: ['pdf'],
          onChanged: (f) => setStateIfMounted(() => _examFile = f),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        buildHeaderExclusions(_examHeaders),
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: Text("Seating for ${CampusConstants.labels[widget.campus.value]}", style: Theme.of(context).textTheme.labelLarge),
        ),
        AppButton(
          label: 'Upload Exam Seating',
          icon: Icons.cloud_upload_rounded,
          onTap:
              _examFile != null && !_uploadingExam ? _uploadExamSeating : null,
          isLoading: _uploadingExam,
          expand: true,
        ),
        if (_examProgress != null) buildProgressIndicator(_examProgress!),
        if (_examResult != null) buildResultBadge(_examResult!),
      ],
    );
  }
}

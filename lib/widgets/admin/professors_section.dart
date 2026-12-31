import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../../services/data/admin_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/web_utils.dart' as web_utils;
import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dropdown.dart';
import 'admin_form.dart';

/// Rebuilds professor schedules from the live timetable.
class ProfessorsSection extends StatefulWidget {
  const ProfessorsSection({super.key, required this.campus});

  /// Also set from the to-do list, which opens a campus here.
  final ValueNotifier<String> campus;

  @override
  State<ProfessorsSection> createState() => _ProfessorsSectionState();
}

class _ProfessorsSectionState extends State<ProfessorsSection> with AdminForm {
  AdminService get _adminService => AdminService();

  PlatformFile? _profsFile;

  bool _rebuildingProfs = false;

  String? _profsResult;

  String? _profsProgress;

  @override
  void initState() {
    super.initState();
    widget.campus.addListener(_campusChanged);
  }

  void _campusChanged() => setStateIfMounted(() {});

  @override
  void dispose() {
    widget.campus.removeListener(_campusChanged);
    super.dispose();
  }

  static const String _profsTemplateJson = '''{
  "profs": [
    {
      "name": "JOHN DOE",
      "chamber": "A-123"
    },
    {
      "name": "JANE SMITH",
      "chamber": "D-204"
    }
  ]
}
''';

  Future<void> _downloadProfsTemplate() async {
    final bytes = Uint8List.fromList(utf8.encode(_profsTemplateJson));
    const fileName = 'profs_template.json';
    try {
      if (kIsWeb) {
        web_utils.downloadBlob(bytes, fileName);
        ToastService.showSuccess('Template downloaded');
        return;
      }
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Save profs template',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: ['json'],
        bytes: bytes,
      );
      if (path != null) ToastService.showSuccess('Template saved');
    } catch (e) {
      ToastService.showError('Could not save template');
    }
  }

  Future<void> _rebuildProfessors() async {
    setStateIfMounted(() {
      _rebuildingProfs = true;
      _profsResult = null;
      _profsProgress = 'Rebuilding professor schedules...';
    });
    try {
      final result = await _adminService.rebuildProfessorSchedules(
        profsJsonBytes: _profsFile?.bytes,
        campusCode: widget.campus.value,
      );
      final total = result['professorsUpdated'] ?? 0;
      final matched = result['withSchedule'] ?? 0;
      final respelled = (result['respelled'] as List?)?.cast<Object>() ?? const [];
      setStateIfMounted(() {
        // Name-only matches moved a chamber across a spelling change: worth a look.
        _profsResult = 'Updated $total professors ($matched matched)'
            '${respelled.isEmpty ? '' : '\nMatched by spelling, check these:\n${respelled.join('\n')}'}';
        _profsProgress = null;
      });
      ToastService.showSuccess('Updated $total professors');
    } catch (e) {
      setStateIfMounted(() {
        _profsResult = 'Error: $e';
        _profsProgress = null;
      });
      ToastService.showError('Rebuild failed');
    } finally {
      setStateIfMounted(() => _rebuildingProfs = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return buildSection(
      title: 'Professor Schedules',
      subtitle: 'Refresh faculty contacts and rebuild class timings',
      icon: Icons.school_rounded,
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
          label: 'profs.json',
          file: _profsFile,
          extensions: ['json'],
          onChanged: (f) => setStateIfMounted(() => _profsFile = f),
        ),
        Text(
          'Optional. Schedules rebuild by themselves whenever the timetable changes; '
          'new faculty on the BITS website show up weekly under Upstream changes.',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(
              context,
            ).colorScheme.onSurface.withValues(alpha: AppDesign.opacityLow),
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        Align(
          alignment: Alignment.centerLeft,
          child: AppButton(
            label: 'Download template',
            icon: Icons.download_rounded,
            variant: AppButtonVariant.ghost,
            onTap: _downloadProfsTemplate,
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm + 4),
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: Text("Faculty schedules for ${CampusConstants.labels[widget.campus.value]}", style: Theme.of(context).textTheme.labelLarge),
        ),
        AppButton(
          label: 'Rebuild Schedules',
          icon: Icons.sync_rounded,
          variant: AppButtonVariant.secondary,
          onTap: !_rebuildingProfs ? _rebuildProfessors : null,
          isLoading: _rebuildingProfs,
          expand: true,
        ),
        if (_profsProgress != null) buildProgressIndicator(_profsProgress!),
        if (_profsResult != null) buildResultBadge(_profsResult!),
      ],
    );
  }
}

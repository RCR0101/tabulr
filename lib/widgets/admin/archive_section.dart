import 'package:flutter/material.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_dropdown.dart';
import 'admin_form.dart';

/// Moves a finished semester into every student's archive.
class ArchiveSection extends StatefulWidget {
  const ArchiveSection({super.key, required this.config});

  /// The app's settings being reloaded, after which the current term is known.
  final Future<void> config;

  @override
  State<ArchiveSection> createState() => _ArchiveSectionState();
}

class _ArchiveSectionState extends State<ArchiveSection> with AdminForm {
  AdminService get _adminService => AdminService();

  bool _archiving = false;

  String? _archiveResult;

  String? _archiveProgress;

  final _archiveYearController = TextEditingController();

  int _archiveSemester = 1;

  @override
  void initState() {
    super.initState();
    _fillNextArchive();
    widget.config
        .then((_) => setStateIfMounted(_fillNextArchive))
        .catchError((_) {}); // the box can still be filled in by hand
  }

  @override
  void dispose() {
    _archiveYearController.dispose();
    super.dispose();
  }

  /// Archiving opens the next semester, so the current one is next in line.
  void _fillNextArchive() {
    final term = ConfigService().currentTerm;
    if (ConfigService.termBefore(term) == null) return;
    _archiveYearController.text = term.split('_').first;
    _archiveSemester = term.endsWith('2') ? 2 : 1;
  }

  static String _termLabel(String term) =>
      'Semester ${term.split('_sem').last} of ${term.split('_').first}';

  Future<void> _archiveTimetables() async {
    final year = _archiveYearController.text.trim();
    if (year.isEmpty || !RegExp(r'^\d{4}-\d{4}$').hasMatch(year)) {
      ToastService.showError('Enter academic year in YYYY-YYYY format');
      return;
    }
    final label = _termLabel('${year}_sem$_archiveSemester');
    final sure = await AppDialog.confirm(
      context: context,
      title: 'Archive $label?',
      message:
          "This moves every student's timetables from that semester into "
          'their archive, where they can only be read.',
      confirmLabel: 'Archive',
    );
    if (!sure || !mounted) return;
    setStateIfMounted(() {
      _archiving = true;
      _archiveResult = null;
      _archiveProgress = 'Archiving timetables...';
    });
    try {
      final result = await _adminService.archiveTimetables(
        academicYear: year,
        semester: _archiveSemester,
      );
      final processed = result['usersProcessed'] ?? 0;
      final total = result['totalTimetablesArchived'] ?? 0;
      final skipped = result['usersSkipped'] ?? 0;
      final newTerm = result['currentTerm'];
      // Archiving also opens the next term, which hides every timetable built
      // in the old one — surface it so the effect is never a surprise.
      await ConfigService().reloadAppConfig();
      setStateIfMounted(() {
        _fillNextArchive();
        _archiveResult =
            'Archived $total timetables from $processed users ($skipped skipped)'
            '${newTerm != null ? '\nCurrent term is now $newTerm — timetables from earlier terms are now read-only.' : ''}';
        _archiveProgress = null;
      });
      ToastService.showSuccess('Archived $total timetables');
    } catch (e) {
      setStateIfMounted(() {
        _archiveResult = 'Error: $e';
        _archiveProgress = null;
      });
      ToastService.showError('Archive failed');
    } finally {
      setStateIfMounted(() => _archiving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return buildSection(
      title: 'Archive Timetables',
      subtitle: 'Move saved timetables into each student\'s archive and open the next term',
      icon: Icons.archive_rounded,
      children: [
        Text(
          switch (ConfigService().lastArchivedTerm) {
            final term? => 'Last archived: ${_termLabel(term)}',
            null => 'Nothing archived yet',
          },
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        TextField(
          controller: _archiveYearController,
          style: AppDesign.fieldText(context, size: 13),
          decoration: AppDesign.inputDecoration(
            context,
            label: 'Academic Year',
            hint: '2025-2026',
            dense: true,
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        AppDropdown<int>(
          isExpanded: true,
          value: _archiveSemester,
          decoration: AppDesign.inputDecoration(
            context,
            label: 'Semester',
            dense: true,
          ),
          items: const [
            DropdownMenuItem(value: 1, child: Text('Semester 1')),
            DropdownMenuItem(value: 2, child: Text('Semester 2')),
          ],
          onChanged: (v) => setStateIfMounted(() => _archiveSemester = v ?? 1),
        ),
        const SizedBox(height: AppDesign.spacingSm + 4),
        AppButton(
          label: 'Archive All Users',
          variant: AppButtonVariant.danger,
          icon: Icons.archive_rounded,
          onTap: !_archiving ? _archiveTimetables : null,
          isLoading: _archiving,
          expand: true,
        ),
        if (_archiveProgress != null)
          buildProgressIndicator(_archiveProgress!),
        if (_archiveResult != null) buildResultBadge(_archiveResult!),
      ],
    );
  }
}

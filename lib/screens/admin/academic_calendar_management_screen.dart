import '../../widgets/common/academic_date_picker.dart';
import 'package:flutter/material.dart';
import '../../constants/app_constants.dart';
import '../../utils/datetime_utils.dart';
import '../../models/academic_calendar_event.dart';
import '../../services/data/academic_calendar_service.dart';
import '../../services/data/admin_service.dart';
import '../../widgets/admin/admin_edits.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/tabulr_surface.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../widgets/common/app_dropdown.dart';

/// Admin review of a campus's academic calendar
/// (`campuses/{id}/academicCalendar/current`), which `upload_timetable` drafts
/// from the booklet.
class AcademicCalendarManagementScreen extends StatefulWidget {
  const AcademicCalendarManagementScreen({super.key});

  @override
  State<AcademicCalendarManagementScreen> createState() =>
      _AcademicCalendarManagementScreenState();
}

class _AcademicCalendarManagementScreenState
    extends State<AcademicCalendarManagementScreen> {
  late final _edits = AdminEdits(
    'academicCalendar', message: "This calendar has changes you haven't saved.", write: _save,
  );

  final _service = AcademicCalendarService();

  String _campusId = CampusConstants.ids.first;
  List<AcademicCalendarEvent> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _edits.dispose();
    super.dispose();
  }

  /// The campus whose events `_events` holds, or null until loaded. Save
  /// replaces the whole field, so Add and Save stay off until this matches the
  /// chip.
  String? _loadedCampus;

  bool get _ready => !_loading && _loadedCampus == _campusId;

  Future<void> _load() async {
    final seq = _edits.beginLoad();
    final campusId = _campusId;
    setState(() => _loading = true);
    try {
      final events = await _service.load(campusId: campusId, force: true);
      if (!mounted || !_edits.current(seq)) return;
      setState(() {
        _events = [...events];
        _loadedCampus = campusId;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || !_edits.current(seq)) return;
      setState(() => _loading = false);
      ToastService.showError('Failed to load calendar');
    }
  }

  Future<void> _switchCampus(String id) async {
    // Re-tapping the current chip retries a failed load.
    if (id == _campusId && _loadedCampus == id) return;
    if (_edits.dirty && !await _edits.confirm(context, verb: 'switch')) return;
    if (!mounted) return;
    setState(() {
      _campusId = id;
      _events = [];
      _loadedCampus = null;
    });
    await _load();
  }

  void _sortEvents() => _events.sort((a, b) => a.date.compareTo(b.date));

  Future<void> _addOrEdit([int? index]) async {
    final result = await AppDialog.open<AcademicCalendarEvent>(
      context: context,
      builder:
          (_) => _EventEditorDialog(
            campus: _campusLabel(_campusId),
            initial: index == null ? null : _events[index],
          ),
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _events.add(result);
      } else {
        _events[index] = result;
      }
      _sortEvents();
    });
    _edits.changed();
  }

  void _delete(int index) {
    setState(() => _events.removeAt(index));
    _edits.changed();
  }

  Future<String> _save() async {
    final campus = _campusId;
    await _service.save(campus, List.of(_events));
    return 'Calendar saved for ${_campusLabel(campus)}';
  }

  static String _campusLabel(String id) => CampusConstants.labels[id] ?? id;

  @override
  Widget build(BuildContext context) {
    if (!AdminService().isAdmin) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Academic Calendar'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    return AdminEditGuard(
      edits: _edits,
      child: Scaffold(
        appBar: AppDesign.appBar(
          context,
          title: 'Academic Calendar',
          actions: [
            AdminSaveAction(_edits, enabled: _ready, variant: AppButtonVariant.ghost),
            IconButton(
              icon: const Icon(Icons.add_rounded),
              tooltip: 'Add entry',
              onPressed: _ready ? () => _addOrEdit() : null,
            ),
          ],
        ),
        body: AdminWorkspace(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _campusSelector(),
              const Divider(height: 1),
              Expanded(
                child:
                    _loading
                        ? const GenericListSkeleton()
                        : _events.isEmpty
                        ? _emptyState()
                        : _list(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _campusSelector() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Wrap(
        spacing: AppDesign.spacingSm,
        runSpacing: AppDesign.spacingSm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final id in CampusConstants.ids)
            ChoiceChip(
              label: Text(_campusLabel(id)),
              selected: id == _campusId,
              onSelected: (_) => _switchCampus(id),
            ),
          if (!_loading)
            Text(
              '${_events.length} ${_events.length == 1 ? 'entry' : 'entries'}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppDesign.spacingXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.event_note_outlined,
              size: 48,
              color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
            ),
            const SizedBox(height: AppDesign.spacingMd),
            Text(
              'No calendar for ${_campusLabel(_campusId)} yet',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: AppDesign.spacingSm),
            Text(
              'Upload a timetable with an academic-calendar page range, '
              'or add entries manually with +.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.onSurface.withValues(
                  alpha: AppDesign.opacityMedium,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _list() {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingXl),
      itemCount: _events.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final e = _events[i];
        return TabulrSurface(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            children: [
              _categoryChip(e.category),
              const SizedBox(width: AppDesign.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      e.label,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _dateLabel(e),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    tooltip: 'Edit',
                    onPressed: () => _addOrEdit(i),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 18),
                    tooltip: 'Delete',
                    onPressed: () => _delete(i),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _categoryChip(AcademicEventCategory c) {
    final color = academicCategoryColor(context, c);
    return Container(
      width: 44,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      child: Text(
        academicCategoryShort(c),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  static String _dateLabel(AcademicCalendarEvent e) {
    return e.isRange
        ? '${formatDayMonthYear(e.date)} – ${formatDayMonthYear(e.endDate!)}'
        : formatDayMonthYear(e.date);
  }
}

/// Dialog to add or edit one calendar entry.
class _EventEditorDialog extends StatefulWidget {
  const _EventEditorDialog({required this.campus, this.initial});
  final String campus;
  final AcademicCalendarEvent? initial;

  @override
  State<_EventEditorDialog> createState() => _EventEditorDialogState();
}

class _EventEditorDialogState extends State<_EventEditorDialog> {
  late final TextEditingController _labelCtrl;
  late DateTime _date;
  DateTime? _endDate;
  late AcademicEventCategory _category;

  @override
  void initState() {
    super.initState();
    final e = widget.initial;
    _labelCtrl = TextEditingController(text: e?.label ?? '');
    _date = e?.date ?? DateTime.now();
    _endDate = e?.endDate;
    _category = e?.category ?? AcademicEventCategory.event;
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate({required bool isEnd}) async {
    final initial = isEnd ? (_endDate ?? _date) : _date;
    final picked = await showDatePicker(
      builder: academicDatePicker,
      context: context,
      initialDate: initial,
      firstDate: DateTime(initial.year - 2),
      lastDate: DateTime(initial.year + 3),
    );
    if (picked == null) return;
    setState(() {
      if (isEnd) {
        _endDate = picked;
      } else {
        _date = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) _endDate = null;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return AppDialogFrame(
      title: '${widget.initial == null ? 'Add entry' : 'Edit entry'} · ${widget.campus}',
      icon: Icons.event_outlined,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _labelCtrl,
              autofocus: true,
              decoration: AppDesign.inputDecoration(
                context,
                hint: 'Description',
              ),
              minLines: 1,
              maxLines: 3,
            ),
            const SizedBox(height: AppDesign.spacingMd),
            AppDropdown<AcademicEventCategory>(
              isExpanded: true,
              value: _category,
              decoration: AppDesign.inputDecoration(context, hint: 'Category'),
              items: [
                for (final c in AcademicEventCategory.values)
                  DropdownMenuItem(value: c, child: Text(_categoryLabel(c))),
              ],
              onChanged: (v) => setState(() => _category = v ?? _category),
            ),
            const SizedBox(height: AppDesign.spacingMd),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Date'),
              subtitle: Text(formatDayMonthYear(_date)),
              trailing: const Icon(Icons.calendar_today, size: 18),
              onTap: () => _pickDate(isEnd: false),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('End date (optional)'),
              subtitle: Text(_endDate == null ? 'Single day' : formatDayMonthYear(_endDate!)),
              trailing:
                  _endDate == null
                      ? const Icon(Icons.add, size: 18)
                      : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () => setState(() => _endDate = null),
                      ),
              onTap: () => _pickDate(isEnd: true),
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
          label: widget.initial == null ? 'Add to draft' : 'Update draft',
          onTap: () {
            final label = _labelCtrl.text.trim();
            if (label.isEmpty) {
              ToastService.showWarning('Add a description first.');
              return;
            }
            Navigator.pop(
              context,
              AcademicCalendarEvent(
                date: _date,
                endDate:
                    (_endDate != null && _endDate!.isAfter(_date))
                        ? _endDate
                        : null,
                label: label,
                category: _category,
              ),
            );
          },
        ),
      ],
    );
  }

  static String _categoryLabel(AcademicEventCategory c) => switch (c) {
    AcademicEventCategory.holiday => 'Holiday',
    AcademicEventCategory.exam => 'Exam window',
    AcademicEventCategory.deadline => 'Deadline',
    AcademicEventCategory.milestone => 'Milestone',
    AcademicEventCategory.event => 'Event',
  };
}

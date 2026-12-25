import 'package:flutter/material.dart';

import '../../models/announcement_source.dart';
import '../../services/ui/page_leave_warning_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/app_dropdown.dart';

class PostAnnouncementDialog extends StatefulWidget {
  final Map<String, List<String>> courseSections;
  /// Says whether it was saved; the dialog stays open if not.
  final Future<bool> Function(
    String title,
    String description,
    String courseCode,
    String sectionId,
    DateTime eventDate,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    AnnouncementSource source,
    String confidence,
  )
  onPost;

  const PostAnnouncementDialog({
    super.key,
    required this.courseSections,
    required this.onPost,
  });

  @override
  State<PostAnnouncementDialog> createState() =>
      _PostAnnouncementDialogState();
}

class _PostAnnouncementDialogState extends State<PostAnnouncementDialog> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _sourceUrlController = TextEditingController();
  String? _selectedCourse;
  String _selectedSection = '';
  DateTime? _selectedDate;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  SourceType _selectedSourceType = SourceType.none;
  String _confidence = 'fairly_sure';
  bool _isPosting = false;

  static const _leaveSource = 'announcement';

  @override
  void initState() {
    super.initState();
    _titleController.addListener(_onTyped);
    _descriptionController.addListener(_onTyped);
  }

  void _onTyped() => PageLeaveWarningService().setUnsaved(
    _leaveSource,
    _titleController.text.isNotEmpty || _descriptionController.text.isNotEmpty,
  );

  @override
  void dispose() {
    PageLeaveWarningService().clear(_leaveSource);
    _titleController.dispose();
    _descriptionController.dispose();
    _sourceUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      setState(() {
        _startTime = picked;
        if (_endTime != null && _toMinutes(_endTime!) <= _toMinutes(picked)) {
          _endTime = null;
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          _endTime ??
          (_startTime?.hour == 23
              ? const TimeOfDay(hour: 23, minute: 59)
              : TimeOfDay(
                hour: (_startTime?.hour ?? 9) + 1,
                minute: _startTime?.minute ?? 0,
              )),
    );
    if (picked == null || !mounted) return;
    if (_startTime != null && _toMinutes(picked) <= _toMinutes(_startTime!)) {
      ToastService.showError('The end time has to be after the start time');
      return;
    }
    setState(() => _endTime = picked);
  }

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  String _fmtTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $period';
  }

  bool get _canPost =>
      _titleController.text.trim().isNotEmpty &&
      _selectedCourse != null &&
      _selectedDate != null &&
      !_isPosting;

  Future<void> _post() async {
    if (!_canPost) return;
    setState(() => _isPosting = true);
    final url = _sourceUrlController.text.trim();
    final source = AnnouncementSource(
      type: _selectedSourceType,
      url: url.isNotEmpty ? url : null,
    );
    final saved = await widget.onPost(
      _titleController.text.trim(),
      _descriptionController.text.trim(),
      _selectedCourse!,
      _selectedSection,
      _selectedDate!,
      _startTime,
      _endTime,
      source,
      _confidence,
    );
    if (!mounted) return;
    if (saved) return AppDialog.closeIfOpen(context);
    setState(() => _isPosting = false);
  }

  static String _sourceTypeLabel(SourceType t) {
    switch (t) {
      case SourceType.none:
        return 'No source';
      case SourceType.officialLink:
        return 'Official link (website, notice)';
      case SourceType.emailScreenshot:
        return 'Email / notice screenshot';
      case SourceType.lmsLink:
        return 'LMS link';
      case SourceType.photo:
        return 'Photo evidence';
      case SourceType.crossReference:
        return 'Cross-referenced';
      case SourceType.secondhand:
        return 'Secondhand (heard from someone)';
    }
  }

  static bool _needsUrl(SourceType t) {
    return t != SourceType.none && t != SourceType.secondhand;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = widget.courseSections.keys.toList()..sort();

    return AppDialogFrame(
      title: 'Post an update',
      subtitle: 'For everyone taking this course',
      icon: Icons.campaign_outlined,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AppDropdown<String>(
              isExpanded: true,
              value: _selectedCourse,
              decoration: AppDesign.inputDecoration(context, label: 'Course *'),
              items:
                  courses
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
              onChanged:
                  (v) => setState(() {
                    _selectedCourse = v;
                    _selectedSection = '';
                  }),
            ),
            if (_selectedCourse != null &&
                widget.courseSections[_selectedCourse]!.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppDropdown<String>(
                isExpanded: true,
                value:
                    _selectedSection.isEmpty ? null : _selectedSection,
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Section (optional)',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All sections'),
                  ),
                  ...widget.courseSections[_selectedCourse]!.map(
                    (s) => DropdownMenuItem(value: s, child: Text(s)),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedSection = v ?? ''),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Title *',
                hint: 'e.g. Quiz postponed to next week',
              ).copyWith(counterText: ''),
              // This and the two below are what firestore.rules accepts.
              maxLength: 200,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Description (optional)',
              ),
              maxLength: 2000,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(
                _selectedDate != null
                    ? formatDayMonthYear(_selectedDate!)
                    : 'Pick event date *',
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppDesign.buttonBorderRadius(context),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickStartTime,
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(
                      _startTime != null ? _fmtTime(_startTime!) : 'Start time',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.buttonBorderRadius(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _startTime != null ? _pickEndTime : null,
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(
                      _endTime != null ? _fmtTime(_endTime!) : 'End time',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.buttonBorderRadius(context),
                      ),
                    ),
                  ),
                ),
                if (_startTime != null)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed:
                        () => setState(() {
                          _startTime = null;
                          _endTime = null;
                        }),
                    tooltip: 'Clear times',
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'Where did you hear this?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            AppDropdown<SourceType>(
              isExpanded: true,
              value: _selectedSourceType,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Source (optional)',
              ),
              items:
                  SourceType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(_sourceTypeLabel(t)),
                        ),
                      )
                      .toList(),
              onChanged:
                  (v) => setState(() {
                    _selectedSourceType = v ?? SourceType.none;
                    if (!_needsUrl(_selectedSourceType)) {
                      _sourceUrlController.clear();
                    }
                  }),
            ),
            if (_needsUrl(_selectedSourceType)) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _sourceUrlController,
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Source URL',
                  hint: 'https://...',
                ).copyWith(counterText: ''),
                maxLength: 500,
                keyboardType: TextInputType.url,
              ),
            ],
            const SizedBox(height: 12),
            AppDropdown<String>(
              isExpanded: true,
              value: _confidence,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'How sure are you?',
              ),
              items: const [
                DropdownMenuItem(value: 'certain', child: Text('Certain')),
                DropdownMenuItem(
                  value: 'fairly_sure',
                  child: Text('Fairly sure'),
                ),
                DropdownMenuItem(
                  value: 'speculative',
                  child: Text('Speculative'),
                ),
              ],
              onChanged:
                  (v) => setState(() => _confidence = v ?? 'fairly_sure'),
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
                  label: 'Post',
                  isLoading: _isPosting,
                  onTap: _canPost ? _post : null,
                ),
              ],
    );
  }
}

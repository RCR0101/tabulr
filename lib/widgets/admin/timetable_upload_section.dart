import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../services/data/admin_service.dart';
import '../../services/ui/toast_service.dart';
import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/section_header.dart';
import '../../widgets/common/app_dialog.dart';
import '../../models/data_freshness.dart';
import '../../widgets/common/app_dropdown.dart';
import 'admin_form.dart';

/// Timetable booklets, one PDF per campus, checked against live before writing.
class TimetableUploadSection extends StatefulWidget {
  const TimetableUploadSection({super.key});

  @override
  State<TimetableUploadSection> createState() => _TimetableUploadSectionState();
}

class _TimetableUploadSectionState extends State<TimetableUploadSection> with AdminForm {
  AdminService get _adminService => AdminService();

  final Map<String, PlatformFile?> _timetableFiles = {};

  final Map<String, List<TextEditingController>> _timetableHeaders = {
    for (final c in CampusConstants.ids) c: [TextEditingController()],
  };

  final Map<String, TextEditingController> _pageFromControllers = {
    for (final c in CampusConstants.ids) c: TextEditingController(),
  };

  final Map<String, TextEditingController> _pageToControllers = {
    for (final c in CampusConstants.ids) c: TextEditingController(),
  };

  // Optional academic-calendar page range: when both are filled, that campus's
  // calendar is (re)parsed from the same PDF in the same upload.
  final Map<String, TextEditingController> _calFromControllers = {
    for (final c in CampusConstants.ids) c: TextEditingController(),
  };

  final Map<String, TextEditingController> _calToControllers = {
    for (final c in CampusConstants.ids) c: TextEditingController(),
  };

  final TextEditingController _examYearController = TextEditingController(
    text: '${defaultExamYear(DateTime.now())}',
  );

  /// Which semester the booklet is for. Asked because the PDF heading is often
  /// ambiguous or missing.
  int _uploadSemester = currentTermStart(DateTime.now()).month == 12 ? 2 : 1;

  bool _uploadingTimetable = false;

  /// Overrides the backend's refusal of an upload that would drop most of the
  /// collection. Reset after every upload.
  bool _forceTimetableUpload = false;

  String? _timetableResult;

  String? _timetableProgress;

  @override
  void dispose() {
    for (final c in [
      ..._timetableHeaders.values.expand((boxes) => boxes),
      ..._pageFromControllers.values,
      ..._pageToControllers.values,
      ..._calFromControllers.values,
      ..._calToControllers.values,
    ]) {
      c.dispose();
    }
    _examYearController.dispose();
    super.dispose();
  }

  /// What reading each campus's PDF turned up, or that it is being read.
  final Map<String, String> _suggestionNote = {};

  /// Fills the empty boxes from the PDF. Anything already typed stays.
  Future<void> _suggestSettings(String campus, PlatformFile? file) async {
    setStateIfMounted(() => _suggestionNote.remove(campus));
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    setStateIfMounted(
      () => _suggestionNote[campus] = 'Reading the PDF to fill in the boxes…',
    );
    String note;
    try {
      final found = await _adminService.suggestTimetableSettings(
        campusCode: campus,
        fileBytes: bytes,
        fileName: file.name,
      );
      if (!mounted || !identical(_timetableFiles[campus], file)) return;
      void fill(
        List<int>? pages,
        TextEditingController from,
        TextEditingController to,
      ) {
        if (pages == null || from.text.isNotEmpty || to.text.isNotEmpty) return;
        from.text = '${pages.first}';
        to.text = '${pages.last}';
      }

      fill(
        found.pages,
        _pageFromControllers[campus]!,
        _pageToControllers[campus]!,
      );
      fill(
        found.calendarPages,
        _calFromControllers[campus]!,
        _calToControllers[campus]!,
      );
      final boxes = _timetableHeaders[campus]!;
      final typed = getHeaders(boxes);
      for (final header in found.headers.where((h) => !typed.contains(h))) {
        final blank = boxes.where((c) => c.text.trim().isEmpty).firstOrNull;
        if (blank != null) {
          blank.text = header;
        } else {
          boxes.add(TextEditingController(text: header));
        }
      }
      final pages = found.pages;
      final calendar = found.calendarPages;
      note = pages == null
          ? 'No timetable pages found. Check that this is the right PDF, or '
              'fill in the pages yourself.'
          : [
              'Timetable: pages ${pages.first} to ${pages.last}.',
              if (calendar != null) 'Academic calendar: page ${calendar.first}.',
              found.headers.isEmpty
                  ? 'No extra headers to leave out.'
                  : 'Extra headers to leave out: ${found.headers.length}.',
              'Check these before you upload.',
            ].join(' ');
    } catch (e) {
      note = 'Could not read suggestions from this PDF. Fill in the boxes '
          'yourself, or leave them empty.';
    }
    if (!identical(_timetableFiles[campus], file)) return;
    setStateIfMounted(() => _suggestionNote[campus] = note);
  }

  /// Shows what each campus upload would change. True only on an explicit
  /// confirm.
  Future<bool?> _showTimetableDiff(Map<String, TimetablePreview> previews) {
    final theme = Theme.of(context);
    final campuses = previews.entries.toList();
    // Bring parsing problems into view before the admin sees the override.
    final problems =
        campuses.where((e) => e.value.problems.isNotEmpty).toList();
    final blocked = problems.isNotEmpty;
    final count = campuses.length;

    Widget line(String label, int n, Color colour, List<String> sample) {
      if (n == 0) return const SizedBox.shrink();
      final title = Text(
        '$label · $n',
        style: theme.textTheme.labelLarge?.copyWith(color: colour),
      );
      if (sample.isEmpty) return title;
      return ExpansionTile(
        dense: true,
        tilePadding: const EdgeInsets.symmetric(horizontal: 10),
        childrenPadding: const EdgeInsets.only(bottom: 8),
        title: title,
        expandedAlignment: Alignment.centerLeft,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final code in sample)
                Text(code, style: theme.textTheme.bodySmall),
              if (n > sample.length)
                Text(
                  '+${n - sample.length} more',
                  style: theme.textTheme.bodySmall,
                ),
            ],
          ),
        ],
      );
    }

    return AppDialog.open<bool>(
      context: context,
      maxWidth: 560,
      builder:
          (ctx) => AppDialogFrame(
            title:
                blocked
                    ? 'Check the parsed timetable'
                    : 'Confirm timetable upload',
            subtitle:
                'Replaces live timetables for $count ${count == 1 ? 'campus' : 'campuses'}.'
                '${blocked ? ' Check the PDF page range first.' : ''}',
            icon:
                blocked
                    ? Icons.warning_amber_rounded
                    : Icons.upload_file_outlined,
            iconColor: blocked ? theme.colorScheme.error : null,
            content: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final e in [
                  ...problems,
                  ...campuses.where((e) => e.value.problems.isEmpty),
                ]) ...[
                  Text(
                    CampusConstants.labels[e.key] ?? e.key,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    e.value.isFirstUpload
                        ? '${e.value.parsed} courses parsed — first upload for this campus'
                        : '${e.value.parsed} parsed vs ${e.value.live} live '
                            '· ${e.value.unchanged} unchanged',
                    style: theme.textTheme.bodySmall,
                  ),
                  // Derived from the exam year and semester dropdown, so it
                  // is confirmed here.
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      e.value.term == null
                          ? 'Course history: not recorded (no semester given)'
                          : 'Course history: filed as ${e.value.term}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color:
                            e.value.term == null
                                ? theme.colorScheme.error
                                : theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  for (final p in e.value.problems)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '⚠ $p',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  line(
                    'Added',
                    e.value.added,
                    theme.colorScheme.primary,
                    e.value.addedSample,
                  ),
                  line(
                    'Removed',
                    e.value.removed,
                    theme.colorScheme.error,
                    e.value.removedSample,
                  ),
                  line(
                    'Changed',
                    e.value.changed,
                    theme.colorScheme.tertiary,
                    e.value.changedSample,
                  ),
                  if (e.value.isDisruptive && e.value.problems.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'This replaces more than half of the live collection — '
                        'usually a wrong page range.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  if (e.value.unreadTimes.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        'Saved without these class times, which the PDF prints '
                        'oddly: ${e.value.unreadTimes.join('; ')}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  Text(
                    'parser ${e.value.parserVersion}',
                    style: theme.textTheme.labelSmall,
                  ),
                  const SizedBox(height: 12),
                ],
              ],
            ),
            actions: [
              if (blocked)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppButton(
                      label: 'Upload anyway',
                      variant: AppButtonVariant.danger,
                      onTap: () => Navigator.pop(ctx, true),
                    ),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      onTap: () => Navigator.pop(ctx, false),
                    ),
                  ],
                )
              else ...[
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  onTap: () => Navigator.pop(ctx, false),
                ),
                AppButton(
                  label: 'Upload',
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ],
            ],
          ),
    );
  }

  Future<void> _uploadTimetables() async {
    final toUpload = <String, PlatformFile>{};
    for (final campus in CampusConstants.ids) {
      final file = _timetableFiles[campus];
      if (file != null && file.bytes != null) toUpload[campus] = file;
    }
    if (toUpload.isEmpty) return;

    setStateIfMounted(() {
      _uploadingTimetable = true;
      _timetableResult = null;
      _timetableProgress = null;
    });

    final results = <String>[];
    final total = toUpload.length;
    var done = 0;
    try {
      // Dry run first, so the upload is confirmed against the actual changes.
      // The uploaded PDFs are kept for the commit to reuse.
      final previews = <String, TimetablePreview>{};
      for (final entry in toUpload.entries) {
        final campus = entry.key;
        setStateIfMounted(
          () =>
              _timetableProgress =
                  'Checking ${CampusConstants.labels[campus]} (${previews.length + 1}/$total)...',
        );
        final from = int.tryParse(_pageFromControllers[campus]!.text.trim());
        final to = int.tryParse(_pageToControllers[campus]!.text.trim());
        previews[campus] = await _adminService.previewTimetable(
          campusCode: campus,
          fileBytes: entry.value.bytes!,
          fileName: entry.value.name,
          excludeHeaders: getHeaders(_timetableHeaders[campus]!),
          pageRange: (from != null && to != null) ? [from, to] : null,
          examYear: int.tryParse(_examYearController.text.trim()) ?? defaultExamYear(DateTime.now()),
          semester: _uploadSemester,
          keepUploadedFile: true,
        );
      }

      setStateIfMounted(() => _timetableProgress = null);
      if (!mounted) {
        for (final p in previews.values) {
          _adminService.deleteUploadedPdf(p.storagePath);
        }
        return;
      }
      final confirmed = await _showTimetableDiff(previews);
      if (confirmed != true) {
        for (final p in previews.values) {
          _adminService.deleteUploadedPdf(p.storagePath);
        }
        setStateIfMounted(() {
          _timetableResult = 'Upload cancelled — nothing was written.';
          _timetableProgress = null;
        });
        return;
      }

      final remainingPaths = {
        for (final e in previews.entries) e.key: e.value.storagePath,
      };
      try {
        for (final entry in toUpload.entries) {
          final campus = entry.key;
          final label = CampusConstants.labels[campus]!;
          setStateIfMounted(
            () => _timetableProgress = 'Uploading $label (${done + 1}/$total)...',
          );
          final from = int.tryParse(_pageFromControllers[campus]!.text.trim());
          final to = int.tryParse(_pageToControllers[campus]!.text.trim());
          final calFrom = int.tryParse(_calFromControllers[campus]!.text.trim());
          final calTo = int.tryParse(_calToControllers[campus]!.text.trim());
          final year = int.tryParse(_examYearController.text.trim()) ?? defaultExamYear(DateTime.now());
          final reusedPath = remainingPaths.remove(campus);
          final count = await _adminService.uploadTimetable(
            campusCode: campus,
            fileBytes: entry.value.bytes!,
            fileName: entry.value.name,
            excludeHeaders: getHeaders(_timetableHeaders[campus]!),
            pageRange: (from != null && to != null) ? [from, to] : null,
            calendarPageRange:
                (calFrom != null && calTo != null) ? [calFrom, calTo] : null,
            examYear: year,
            semester: _uploadSemester,
            // "Upload anyway" was pressed for the ones the check refused.
            force: _forceTimetableUpload || previews[campus]!.problems.isNotEmpty,
            existingStoragePath: reusedPath,
          );
          done++;
          results.add('$label: $count courses');
          setStateIfMounted(
            () =>
                _timetableProgress =
                    '${results.join(' | ')}${done < total ? ' | Processing...' : ''}',
          );
        }
      } finally {
        for (final unused in remainingPaths.values) {
          _adminService.deleteUploadedPdf(unused);
        }
      }
      setStateIfMounted(() {
        _timetableResult = results.join('\n');
        _timetableProgress = null;
        _forceTimetableUpload = false;
      });
      ToastService.showSuccess('Timetable upload complete');
    } catch (e) {
      setStateIfMounted(() {
        _timetableResult = 'Error: $e';
        _timetableProgress = null;
      });
      ToastService.showError('Upload failed');
    } finally {
      setStateIfMounted(() => _uploadingTimetable = false);
    }
  }

  bool get _hasTimetableFiles => _timetableFiles.values.any((f) => f != null);

  Widget _buildExamYearField() {
    final scheme = Theme.of(context).colorScheme;
    final labelStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: scheme.onSurface.withValues(alpha: AppDesign.opacityHigh),
    );
    // Wrap, not Row: on a phone the three groups drop to new lines instead of
    // squeezing the term preview (the thing that catches a wrong year) to "…".
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm + 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppDesign.spacingMd,
        runSpacing: AppDesign.spacingSm,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Exam Year', style: labelStyle),
              const SizedBox(width: AppDesign.spacingSm + 4),
              SizedBox(
                width: 88,
                child: TextField(
                  controller: _examYearController,
                  keyboardType: TextInputType.number,
                  style: AppDesign.fieldText(context),
                  onChanged:
                      (_) => setState(() {}), // keeps the term preview honest
                  decoration: AppDesign.inputDecoration(
                    context,
                    hint: '2026',
                    dense: true,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Semester', style: labelStyle),
              const SizedBox(width: AppDesign.spacingSm + 4),
              AppDropdown<int>(
                value: _uploadSemester,
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1')),
                  DropdownMenuItem(value: 2, child: Text('2')),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _uploadSemester = value);
                },
              ),
            ],
          ),
          // The term the exam year and semester resolve to, spelled out before
          // the upload rather than only in the confirmation dialog.
          Text(
            'files as ${_derivedTerm()}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withValues(
                alpha: AppDesign.opacityMedium,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Mirrors `term_id` in `functions-python/main.py`: a second semester's exams
  /// fall in the calendar year AFTER the session it belongs to opened.
  String _derivedTerm() {
    final year = int.tryParse(_examYearController.text.trim()) ?? defaultExamYear(DateTime.now());
    final start = _uploadSemester == 1 ? year : year - 1;
    final end = ((start + 1) % 100).toString().padLeft(2, '0');
    return '$start-$end Sem $_uploadSemester';
  }

  Widget _buildCampusSubheading(String campus) {
    return SectionHeader(title: CampusConstants.labels[campus]!);
  }

  Widget _buildPageRange(String campus) {
    final scheme = Theme.of(context).colorScheme;
    InputDecoration inputDeco(String hint) =>
        AppDesign.inputDecoration(context, hint: hint, dense: true);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Wrap so the note drops to the next line on a phone.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppDesign.spacingXs,
            runSpacing: 2,
            children: [
              Text(
                'Page range',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityHigh,
                  ),
                ),
              ),
              Text(
                '(optional — leave empty for all pages)',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityLow,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingSm),
          Row(
            children: [
              SizedBox(
                width: 80,
                child: TextField(
                  controller: _pageFromControllers[campus]!,
                  keyboardType: TextInputType.number,
                  style: AppDesign.fieldText(context, size: 13),
                  decoration: inputDeco('From'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingSm,
                ),
                child: Text(
                  '–',
                  style: TextStyle(
                    color: scheme.onSurface.withValues(
                      alpha: AppDesign.opacityMedium,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 80,
                child: TextField(
                  controller: _pageToControllers[campus]!,
                  keyboardType: TextInputType.number,
                  style: AppDesign.fieldText(context, size: 13),
                  decoration: inputDeco('To'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingMd),
          // Wrap so the note drops to the next line on a phone.
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppDesign.spacingXs,
            runSpacing: 2,
            children: [
              Text(
                'Academic calendar pages',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityHigh,
                  ),
                ),
              ),
              Text(
                '(optional — refreshes the calendar)',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityLow,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingSm),
          Row(
            children: [
              SizedBox(
                width: 80,
                child: TextField(
                  controller: _calFromControllers[campus]!,
                  keyboardType: TextInputType.number,
                  style: AppDesign.fieldText(context, size: 13),
                  decoration: inputDeco('From'),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingSm,
                ),
                child: Text(
                  '–',
                  style: TextStyle(
                    color: scheme.onSurface.withValues(
                      alpha: AppDesign.opacityMedium,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 80,
                child: TextField(
                  controller: _calToControllers[campus]!,
                  keyboardType: TextInputType.number,
                  style: AppDesign.fieldText(context, size: 13),
                  decoration: inputDeco('To'),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingSm),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return buildSection(
      title: 'Timetable Upload',
      subtitle: 'Add the booklet PDF, check what will change, then upload',
      icon: Icons.schedule_rounded,
      children: [
        for (final campus in CampusConstants.ids) ...[
          _buildCampusSubheading(campus),
          buildFilePicker(
            label: 'PDF',
            file: _timetableFiles[campus],
            extensions: ['pdf'],
            onChanged:
                (f) {
                  setStateIfMounted(() => _timetableFiles[campus] = f);
                  _suggestSettings(campus, f);
                },
          ),
          if (_timetableFiles[campus] != null) ...[
            if (_suggestionNote[campus] case final note?)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
                child: Text(
                  note,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            _buildPageRange(campus),
            buildHeaderExclusions(_timetableHeaders[campus]!),
          ],
        ],
        const SizedBox(height: AppDesign.spacingSm),
        _buildExamYearField(),
        // Only offered after a refusal, so it reads as a deliberate override.
        if (_timetableResult != null && _timetableResult!.contains('refusing'))
          CheckboxListTile(
            value: _forceTimetableUpload,
            onChanged:
                (v) => setStateIfMounted(
                  () => _forceTimetableUpload = v ?? false,
                ),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text(
              'Upload anyway — the drop is real, not a bad page range',
              style: TextStyle(fontSize: 13),
            ),
          ),
        if (_hasTimetableFiles)
          Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: Text("Publish ${_derivedTerm()} for ${CampusConstants.ids.where((id) => _timetableFiles[id] != null).map((id) => CampusConstants.labels[id]).join(', ')}", style: Theme.of(context).textTheme.labelLarge),
        ),
        AppButton(
          label: 'Upload Timetables',
          icon: Icons.cloud_upload_rounded,
          onTap:
              _hasTimetableFiles && !_uploadingTimetable
                  ? _uploadTimetables
                  : null,
          isLoading: _uploadingTimetable,
          expand: true,
        ),
        if (_timetableProgress != null)
          buildProgressIndicator(_timetableProgress!),
        if (_timetableResult != null) buildResultBadge(_timetableResult!),
      ],
    );
  }
}

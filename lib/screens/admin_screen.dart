import 'dart:convert';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../services/data/admin_service.dart';
import '../services/data/config_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../widgets/app_destinations.dart';
import '../utils/web_utils.dart' as web_utils;
import '../constants/app_constants.dart';
import '../utils/design_constants.dart';
import '../utils/page_transitions.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/section_header.dart';
import 'admin/academic_calendar_management_screen.dart';
import 'admin/branch_group_management_screen.dart';
import 'admin/course_guide_management_screen.dart';
import 'admin/prerequisites_management_screen.dart';
import 'admin/duplicate_courses_management_screen.dart';
import 'admin/course_management_screen.dart';
import 'admin/courses_master_management_screen.dart';
import 'admin/minor_management_screen.dart';
import 'admin/exam_seating_management_screen.dart';
import 'admin/professor_management_screen.dart';
import 'admin/bug_tracker_screen.dart';
import 'admin/drive_submissions_screen.dart';
import '../widgets/admin/admin_todo_panel.dart';
import '../widgets/admin/data_freshness_panel.dart' hide FreshnessRow;
import '../widgets/admin/upstream_notices_panel.dart';
import '../widgets/admin/bug_attention_badge.dart';
import '../widgets/common/app_dialog.dart';
import '../utils/admin_guide_content.dart';
import 'guide_screen.dart';
import '../models/admin_todo.dart';
import '../models/data_freshness.dart';
import '../services/ui/tutorial_service.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/admin/admin_workspace.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/app_tappable.dart';

class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  final AdminService _adminService = AdminService();

  static const _campuses = CampusConstants.ids;
  static const _campusLabels = CampusConstants.labels;

  final Map<String, PlatformFile?> _timetableFiles = {};
  PlatformFile? _examFile;
  PlatformFile? _profsFile;

  final Map<String, List<TextEditingController>> _timetableHeaders = {
    for (final c in _campuses) c: [TextEditingController()],
  };
  final List<TextEditingController> _examHeaders = [TextEditingController()];
  final Map<String, TextEditingController> _pageFromControllers = {
    for (final c in _campuses) c: TextEditingController(),
  };
  final Map<String, TextEditingController> _pageToControllers = {
    for (final c in _campuses) c: TextEditingController(),
  };
  // Optional academic-calendar page range: when both are filled, that campus's
  // calendar is (re)parsed from the same PDF in the same upload.
  final Map<String, TextEditingController> _calFromControllers = {
    for (final c in _campuses) c: TextEditingController(),
  };
  final Map<String, TextEditingController> _calToControllers = {
    for (final c in _campuses) c: TextEditingController(),
  };
  final TextEditingController _examYearController = TextEditingController(
    text: '${defaultExamYear(DateTime.now())}',
  );

  /// Which semester the booklet is for. Asked because the PDF heading is often
  /// ambiguous or missing.
  int _uploadSemester = 1;

  @override
  void initState() {
    super.initState();
    TutorialService().autoStart(
      context,
      DrawerScreen.admin,
      isMounted: () => mounted,
    );
    _fillNextArchive();
    ConfigService()
        .reloadAppConfig()
        .then((_) {
          if (mounted) setState(_fillNextArchive);
        })
        .catchError((_) {}); // the box can still be filled in by hand
  }

  late final Future<List<FreshnessRow>> _freshness = DataFreshnessPanel.load();

  // Where a to-do or a freshness row scrolls to.
  final _profsKey = GlobalKey();
  final _datesKey = GlobalKey();
  final _archiveKey = GlobalKey();
  final _aiKey = GlobalKey();

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    Scrollable.ensureVisible(target, duration: const Duration(milliseconds: 350), curve: Curves.easeOutCubic);
  }

  void _open(AdminPage page, [String? campus]) {
    void push(Widget screen) => Navigator.push(context, FadeSlidePageRoute<void>(page: screen));
    switch (page) {
      case AdminPage.timetable:
        _scrollTo(TutorialKeys.adminTimetableUpload);
      case AdminPage.seating:
        if (campus != null) setState(() => _examCampus = campus);
        _scrollTo(TutorialKeys.adminExamUpload);
      case AdminPage.professors:
        if (campus != null) setState(() => _profsCampus = campus);
        _scrollTo(_profsKey);
      case AdminPage.semesterDates:
        _scrollTo(_datesKey);
      case AdminPage.archive:
        _scrollTo(_archiveKey);
      case AdminPage.aiAccess:
        _scrollTo(_aiKey);
      case AdminPage.calendar:
        push(const AcademicCalendarManagementScreen());
      case AdminPage.chambers:
        push(ProfessorManagementScreen(campusId: campus));
      case AdminPage.prerequisites:
        push(const PrerequisitesManagementScreen());
      case AdminPage.courses:
        push(CourseManagementScreen(campusId: campus));
      case AdminPage.curriculum:
        push(const CourseGuideManagementScreen());
      case AdminPage.bugs:
        push(const BugTrackerScreen());
      case AdminPage.drives:
        push(const DriveSubmissionsScreen());
    }
  }

  /// A to-do about particular courses lists them first, so the admin knows
  /// which to look for.
  Future<void> _openTodo(AdminTodo todo) async {
    final page = todo.page!;
    if (todo.codes.isEmpty) return _open(page, todo.campus);
    final editable = page == AdminPage.courses;
    await AppDialog.adaptive<void>(
      context: context,
      title: todo.title,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(editable ? '${todo.detail} Tap a course to edit it.' : todo.detail),
          const SizedBox(height: AppDesign.spacingSm + 4),
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingSm,
            children: [
              for (final code in todo.codes)
                if (editable)
                  ActionChip(
                    label: Text(code),
                    onPressed: () => Navigator.push(
                      context,
                      FadeSlidePageRoute<void>(
                        page: CourseManagementScreen(campusId: todo.campus, search: code),
                      ),
                    ),
                  )
                else
                  Chip(label: Text(code)),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
        if (!editable)
          FilledButton(
            onPressed: () {
              Navigator.pop(context);
              _open(page, todo.campus);
            },
            child: const Text('Open Curriculum'),
          ),
      ],
    );
  }

  bool _uploadingTimetable = false;

  /// Overrides the backend's refusal of an upload that would drop most of the
  /// collection. Reset after every upload.
  bool _forceTimetableUpload = false;
  bool _uploadingExam = false;
  bool _rebuildingProfs = false;
  bool _archiving = false;
  String _examCampus = 'hyderabad';
  String _profsCampus = 'hyderabad';

  String? _timetableResult;
  String? _timetableProgress;
  String? _examResult;
  String? _examProgress;
  String? _profsResult;
  String? _profsProgress;
  String? _archiveResult;
  String? _archiveProgress;

  final _archiveYearController = TextEditingController();
  int _archiveSemester = 1;

  late final Map<String, DateTime> _semesterDates = {
    ...ConfigService().semesterDates,
  };
  bool _savingDates = false;
  String? _datesResult;

  /// Archiving opens the next semester, so the current one is next in line.
  void _fillNextArchive() {
    final term = ConfigService().currentTerm;
    if (ConfigService.termBefore(term) == null) return;
    _archiveYearController.text = term.split('_').first;
    _archiveSemester = term.endsWith('2') ? 2 : 1;
  }

  static String _termLabel(String term) =>
      'Semester ${term.split('_sem').last} of ${term.split('_').first}';

  @override
  void dispose() {
    for (final list in _timetableHeaders.values) {
      for (final c in list) {
        c.dispose();
      }
    }
    for (final c in _examHeaders) {
      c.dispose();
    }
    for (final c in _pageFromControllers.values) {
      c.dispose();
    }
    for (final c in _pageToControllers.values) {
      c.dispose();
    }
    for (final c in _calFromControllers.values) {
      c.dispose();
    }
    for (final c in _calToControllers.values) {
      c.dispose();
    }
    _examYearController.dispose();
    _archiveYearController.dispose();
    super.dispose();
  }

  /// What reading each campus's PDF turned up, or that it is being read.
  final Map<String, String> _suggestionNote = {};

  /// Fills the empty boxes from the PDF. Anything already typed stays.
  Future<void> _suggestSettings(String campus, PlatformFile? file) async {
    _setStateIfMounted(() => _suggestionNote.remove(campus));
    final bytes = file?.bytes;
    if (file == null || bytes == null) return;
    _setStateIfMounted(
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
      final typed = _getHeaders(boxes);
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
    _setStateIfMounted(() => _suggestionNote[campus] = note);
  }

  List<String> _getHeaders(List<TextEditingController> controllers) {
    return controllers
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
  }

  Future<void> _pickFile({
    required List<String> extensions,
    required ValueChanged<PlatformFile> onPicked,
  }) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: extensions,
      withData: true,
    );
    if (result != null && result.files.isNotEmpty) {
      onPicked(result.files.first);
    }
  }

  // Uploads are foreground actions, but the finally-blocks below still fire if
  // the admin leaves mid-op — guard every rebuild against a disposed state.
  void _setStateIfMounted(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  /// Shows what each campus upload would change. True only on an explicit
  /// confirm.
  Future<bool?> _showTimetableDiff(Map<String, TimetablePreview> previews) {
    final theme = Theme.of(context);
    final blocked = previews.values.any((p) => p.problems.isNotEmpty);

    Widget line(String label, int n, Color? colour, List<String> sample) {
      if (n == 0) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          '$label: $n${sample.isEmpty ? '' : '  —  ${sample.join(', ')}'
                  '${n > sample.length ? ', …' : ''}'}',
          style: theme.textTheme.bodySmall?.copyWith(color: colour),
        ),
      );
    }

    return AppDialog.open<bool>(
      context: context,
      maxWidth: 560,
      builder:
          (ctx) => AppDialogFrame(
            title: blocked ? 'Parse looks wrong' : 'Confirm timetable upload',
            icon: blocked ? Icons.warning_amber_rounded : Icons.upload_file_outlined,
            iconColor: blocked ? theme.colorScheme.error : null,
            content: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final e in previews.entries) ...[
                      Text(
                        _campusLabels[e.key] ?? e.key,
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
                      Text(
                        'parser ${e.value.parserVersion}',
                        style: theme.textTheme.labelSmall,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (blocked)
                      Text(
                        'The upload will be refused unless you tick "Force" and try '
                        'again. Check the page range first.',
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
            actions: [
              AppButton(
                label: 'Cancel',
                variant: AppButtonVariant.ghost,
                onTap: () => Navigator.pop(ctx, false),
              ),
              AppButton(
                label: blocked ? 'Upload anyway' : 'Upload',
                variant: blocked ? AppButtonVariant.danger : AppButtonVariant.primary,
                onTap: () => Navigator.pop(ctx, true),
              ),
            ],
          ),
    );
  }

  Future<void> _uploadTimetables() async {
    final toUpload = <String, PlatformFile>{};
    for (final campus in _campuses) {
      final file = _timetableFiles[campus];
      if (file != null && file.bytes != null) toUpload[campus] = file;
    }
    if (toUpload.isEmpty) return;

    _setStateIfMounted(() {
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
        _setStateIfMounted(
          () =>
              _timetableProgress =
                  'Checking ${_campusLabels[campus]} (${previews.length + 1}/$total)...',
        );
        final from = int.tryParse(_pageFromControllers[campus]!.text.trim());
        final to = int.tryParse(_pageToControllers[campus]!.text.trim());
        previews[campus] = await _adminService.previewTimetable(
          campusCode: campus,
          fileBytes: entry.value.bytes!,
          fileName: entry.value.name,
          excludeHeaders: _getHeaders(_timetableHeaders[campus]!),
          pageRange: (from != null && to != null) ? [from, to] : null,
          examYear: int.tryParse(_examYearController.text.trim()) ?? defaultExamYear(DateTime.now()),
          semester: _uploadSemester,
          keepUploadedFile: true,
        );
      }

      _setStateIfMounted(() => _timetableProgress = null);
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
        _setStateIfMounted(() {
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
          final label = _campusLabels[campus]!;
          _setStateIfMounted(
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
            excludeHeaders: _getHeaders(_timetableHeaders[campus]!),
            pageRange: (from != null && to != null) ? [from, to] : null,
            calendarPageRange:
                (calFrom != null && calTo != null) ? [calFrom, calTo] : null,
            examYear: year,
            semester: _uploadSemester,
            force: _forceTimetableUpload,
            existingStoragePath: reusedPath,
          );
          done++;
          results.add('$label: $count courses');
          _setStateIfMounted(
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
      _setStateIfMounted(() {
        _timetableResult = results.join('\n');
        _timetableProgress = null;
        _forceTimetableUpload = false;
      });
      ToastService.showSuccess('Timetable upload complete');
    } catch (e) {
      _setStateIfMounted(() {
        _timetableResult = 'Error: $e';
        _timetableProgress = null;
      });
      ToastService.showError('Upload failed');
    } finally {
      _setStateIfMounted(() => _uploadingTimetable = false);
    }
  }

  Future<void> _uploadExamSeating() async {
    if (_examFile == null || _examFile!.bytes == null) return;
    _setStateIfMounted(() {
      _uploadingExam = true;
      _examResult = null;
      _examProgress = 'Uploading PDF...';
    });
    try {
      _setStateIfMounted(() => _examProgress = 'Processing exam seating...');
      final count = await _adminService.uploadExamSeating(
        campusCode: _examCampus,
        fileBytes: _examFile!.bytes!,
        fileName: _examFile!.name,
        excludeHeaders: _getHeaders(_examHeaders),
      );
      _setStateIfMounted(() {
        _examResult = 'Uploaded $count exams';
        _examProgress = null;
      });
      ToastService.showSuccess('Uploaded $count exams');
    } catch (e) {
      _setStateIfMounted(() {
        _examResult = 'Error: $e';
        _examProgress = null;
      });
      ToastService.showError('Upload failed');
    } finally {
      _setStateIfMounted(() => _uploadingExam = false);
    }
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
    _setStateIfMounted(() {
      _rebuildingProfs = true;
      _profsResult = null;
      _profsProgress = 'Rebuilding professor schedules...';
    });
    try {
      final result = await _adminService.rebuildProfessorSchedules(
        profsJsonBytes: _profsFile?.bytes,
        campusCode: _profsCampus,
      );
      final total = result['professorsUpdated'] ?? 0;
      final matched = result['withSchedule'] ?? 0;
      final respelled = (result['respelled'] as List?)?.cast<Object>() ?? const [];
      _setStateIfMounted(() {
        // Name-only matches moved a chamber across a spelling change: worth a look.
        _profsResult = 'Updated $total professors ($matched matched)'
            '${respelled.isEmpty ? '' : '\nMatched by spelling, check these:\n${respelled.join('\n')}'}';
        _profsProgress = null;
      });
      ToastService.showSuccess('Updated $total professors');
    } catch (e) {
      _setStateIfMounted(() {
        _profsResult = 'Error: $e';
        _profsProgress = null;
      });
      ToastService.showError('Rebuild failed');
    } finally {
      _setStateIfMounted(() => _rebuildingProfs = false);
    }
  }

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
    _setStateIfMounted(() {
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
      _setStateIfMounted(() {
        _fillNextArchive();
        _archiveResult =
            'Archived $total timetables from $processed users ($skipped skipped)'
            '${newTerm != null ? '\nCurrent term is now $newTerm — timetables from earlier terms are now read-only.' : ''}';
        _archiveProgress = null;
      });
      ToastService.showSuccess('Archived $total timetables');
    } catch (e) {
      _setStateIfMounted(() {
        _archiveResult = 'Error: $e';
        _archiveProgress = null;
      });
      ToastService.showError('Archive failed');
    } finally {
      _setStateIfMounted(() => _archiving = false);
    }
  }

  Future<void> _saveSemesterDates() async {
    // Sanity: each start must not be after its matching end.
    bool ordered(String a, String b) =>
        !_semesterDates[a]!.isAfter(_semesterDates[b]!);
    if (!ordered('semesterStart', 'semesterEnd') ||
        !ordered('midsemStart', 'midsemEnd') ||
        !ordered('endsemStart', 'endsemEnd')) {
      ToastService.showError(
        'Each start date must be on or before its end date',
      );
      return;
    }
    _setStateIfMounted(() {
      _savingDates = true;
      _datesResult = null;
    });
    try {
      await ConfigService().saveSemesterDates(_semesterDates);
      _setStateIfMounted(() => _datesResult = 'Semester dates saved');
      ToastService.showSuccess('Semester dates saved');
    } catch (e) {
      _setStateIfMounted(() => _datesResult = 'Error: $e');
      ToastService.showError('Save failed');
    } finally {
      _setStateIfMounted(() => _savingDates = false);
    }
  }

  Future<void> _pickSemesterDate(String key) async {
    final current = _semesterDates[key]!;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 2),
      lastDate: DateTime(current.year + 3),
    );
    if (picked != null) {
      _setStateIfMounted(() {
        _semesterDates[key] = picked;
        _datesResult = null;
      });
    }
  }

  bool get _hasTimetableFiles => _timetableFiles.values.any((f) => f != null);

  Widget _buildSection({
    required String title,
    required IconData icon,
    required List<Widget> children,
    String? subtitle,
    Key? key,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return AdminSection(
      key: key,
      title: title,
      subtitle: subtitle,
      trailing: Icon(icon, size: 19, color: scheme.primary),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _buildFilePicker({
    required String label,
    required PlatformFile? file,
    required List<String> extensions,
    required ValueChanged<PlatformFile?> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.spacingSm + 4,
        vertical: AppDesign.spacingSm,
      ),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color:
              file != null
                  ? scheme.primary.withValues(alpha: 0.3)
                  : scheme.outline.withValues(alpha: 0.15),
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            SizedBox(
              width: 80,
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityHigh,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Expanded(
              child: InkWell(
                onTap:
                    () => _pickFile(
                      extensions: extensions,
                      onPicked: (f) => onChanged(f),
                    ),
                borderRadius: AppDesign.buttonBorderRadius(context),
                child: Row(
                  children: [
                    Icon(
                      file != null
                          ? Icons.check_circle_rounded
                          : Icons.upload_file_rounded,
                      size: 18,
                      color:
                          file != null
                              ? scheme.primary
                              : scheme.onSurface.withValues(
                                alpha: AppDesign.opacityMedium,
                              ),
                    ),
                    const SizedBox(width: AppDesign.spacingSm),
                    Expanded(
                      child: Text(
                        file?.name ?? 'No file selected',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color:
                              file != null
                                  ? scheme.onSurface
                                  : scheme.onSurface.withValues(
                                    alpha: AppDesign.opacityLow,
                                  ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (file != null)
              IconButton(
                icon: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: scheme.onSurface.withValues(
                    alpha: AppDesign.opacityMedium,
                  ),
                ),
                onPressed: () => onChanged(null),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                splashRadius: 14,
              ),
          ],
        ),
      ),
    );
  }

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
    return SectionHeader(title: _campusLabels[campus]!);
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

  Widget _buildHeaderExclusions(List<TextEditingController> controllers) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wrap (not Row) so the hint drops to the next line on narrow phones
        // instead of overflowing off the right edge.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppDesign.spacingXs,
          runSpacing: 2,
          children: [
            Text(
              'Additional headers to exclude',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface.withValues(
                  alpha: AppDesign.opacityHigh,
                ),
              ),
            ),
            Text(
              '(defaults are built-in, add semester-specific ones here)',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingSm),
        for (var i = 0; i < controllers.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.spacingXs + 2),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: controllers[i],
                    style: AppDesign.fieldText(context, size: 13),
                    decoration: AppDesign.inputDecoration(
                      context,
                      hint: 'e.g. COMP CODE, SEATING ARRANGEMENT...',
                      dense: true,
                    ),
                  ),
                ),
                if (controllers.length > 1)
                  IconButton(
                    icon: Icon(
                      Icons.remove_circle_outline_rounded,
                      size: 18,
                      color: scheme.error.withValues(alpha: 0.7),
                    ),
                    onPressed: () {
                      _setStateIfMounted(() {
                        controllers[i].dispose();
                        controllers.removeAt(i);
                      });
                    },
                    padding: const EdgeInsets.only(left: AppDesign.spacingXs),
                    constraints: const BoxConstraints(
                      minWidth: 28,
                      minHeight: 28,
                    ),
                  ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: InkWell(
            onTap: () {
              _setStateIfMounted(
                () => controllers.add(TextEditingController()),
              );
            },
            borderRadius: AppDesign.buttonBorderRadius(context),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDesign.spacingXs,
                horizontal: AppDesign.spacingSm,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_rounded, size: 16, color: scheme.primary),
                  const SizedBox(width: AppDesign.spacingXs),
                  Text(
                    'Add header',
                    style: TextStyle(fontSize: 13, color: scheme.primary),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
      ],
    );
  }

  Widget _buildProgressIndicator(String message) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingSm),
      child: Row(
        children: [
          SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: scheme.primary,
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm + 2),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 13, color: scheme.onSurface),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultBadge(String result) {
    final isError = result.startsWith('Error');
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingSm),
      child: Row(
        children: [
          Icon(
            isError
                ? Icons.error_outline_rounded
                : Icons.check_circle_outline_rounded,
            size: 16,
            color: isError ? scheme.error : scheme.primary,
          ),
          const SizedBox(width: AppDesign.spacingSm),
          Expanded(
            child: Text(
              result,
              style: TextStyle(
                fontSize: 13,
                color: isError ? scheme.error : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _managementCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
    Key? key,
    Widget? badge,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final phone = MediaQuery.sizeOf(context).width < 800;
    return TabulrSurface(
      key: key,
      onTap: onTap,
          level: TabulrSurfaceLevel.panel,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 19, color: color),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: phone ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    if (!phone) const SizedBox(height: 2),
                    if (!phone) Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurface.withValues(
                          alpha: AppDesign.opacityMedium,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (badge != null) badge,
              if (!phone) Icon(
                Icons.chevron_right_rounded,
                color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
              ),
            ],
          ),
        );
  }

  List<Widget> _managementCards() {
    final accent = Theme.of(context).colorScheme.primary;
    final secondary = Theme.of(context).colorScheme.secondary;
    final tertiary = Theme.of(context).colorScheme.tertiary;
    return [
      _managementCard(
        key: TutorialKeys.adminManagement,
        icon: Icons.menu_book_rounded,
        title: 'Course Management',
        subtitle: 'Courses, sections & exams',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const CourseManagementScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.inventory_2_outlined,
        title: 'Courses Master',
        subtitle: 'The whole catalogue, offered or not',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const CoursesMasterManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.workspace_premium_outlined,
        title: 'Minor Programmes',
        subtitle: 'Minor catalogue & course groups',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const MinorManagementScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.event_seat_rounded,
        title: 'Exam Seating',
        subtitle: 'Rooms & allocations',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const ExamSeatingManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.person_rounded,
        title: 'Professor Chambers',
        subtitle: 'Chamber & contact info',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const ProfessorManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.auto_stories_rounded,
        title: 'Curriculum',
        subtitle: 'Compulsory courses per branch',
        color: accent,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const CourseGuideManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.workspaces_rounded,
        title: 'Branch Groups',
        subtitle: 'First-year course groups',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const BranchGroupManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.account_tree_rounded,
        title: 'Prerequisites',
        subtitle: 'Prereqs & co-requisites',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const PrerequisitesManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.content_copy_rounded,
        title: 'Duplicate Courses',
        subtitle: 'Equivalence groups',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const DuplicateCoursesManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.event_note_rounded,
        title: 'Academic Calendar',
        subtitle: 'Holidays, deadlines & exams',
        color: tertiary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: const AcademicCalendarManagementScreen(),
              ),
            ),
      ),
      _managementCard(
        icon: Icons.add_link_rounded,
        title: 'Drive Submissions',
        subtitle: 'Approve new Acad Drive links',
        color: secondary,
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const DriveSubmissionsScreen()),
            ),
      ),
      _managementCard(
        icon: Icons.bug_report_rounded,
        title: 'Bug Tracker',
        subtitle: 'User reports & status',
        color: accent,
        badge: const BugAttentionBadge(),
        onTap:
            () => Navigator.push(
              context,
              FadeSlidePageRoute(page: const BugTrackerScreen()),
            ),
      ),
    ];
  }

  Widget _timetableUploadSection() {
    return _buildSection(
      key: TutorialKeys.adminTimetableUpload,
      title: 'Timetable Upload',
      subtitle: 'Preview diffs against live before writing any changes',
      icon: Icons.schedule_rounded,
      children: [
        for (final campus in _campuses) ...[
          _buildCampusSubheading(campus),
          _buildFilePicker(
            label: 'PDF',
            file: _timetableFiles[campus],
            extensions: ['pdf'],
            onChanged:
                (f) {
                  _setStateIfMounted(() => _timetableFiles[campus] = f);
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
            _buildHeaderExclusions(_timetableHeaders[campus]!),
          ],
        ],
        const SizedBox(height: AppDesign.spacingSm),
        _buildExamYearField(),
        // Only offered after a refusal, so it reads as a deliberate override.
        if (_timetableResult != null && _timetableResult!.contains('refusing'))
          CheckboxListTile(
            value: _forceTimetableUpload,
            onChanged:
                (v) => _setStateIfMounted(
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
          _buildProgressIndicator(_timetableProgress!),
        if (_timetableResult != null) _buildResultBadge(_timetableResult!),
      ],
    );
  }

  Widget _examUploadSection() {
    return _buildSection(
      key: TutorialKeys.adminExamUpload,
      title: 'Exam Seating',
      subtitle: 'Parse and diff-update room allocations for any campus',
      icon: Icons.event_seat_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: AppDropdown<String>(
            value: _examCampus,
            items: [
              for (final c in _campuses)
                DropdownMenuItem(value: c, child: Text(_campusLabels[c] ?? c)),
            ],
            onChanged: (v) {
              if (v != null) _setStateIfMounted(() => _examCampus = v);
            },
          ),
        ),
        _buildFilePicker(
          label: 'PDF File',
          file: _examFile,
          extensions: ['pdf'],
          onChanged: (f) => _setStateIfMounted(() => _examFile = f),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        _buildHeaderExclusions(_examHeaders),
        AppButton(
          label: 'Upload Exam Seating',
          icon: Icons.cloud_upload_rounded,
          onTap:
              _examFile != null && !_uploadingExam ? _uploadExamSeating : null,
          isLoading: _uploadingExam,
          expand: true,
        ),
        if (_examProgress != null) _buildProgressIndicator(_examProgress!),
        if (_examResult != null) _buildResultBadge(_examResult!),
      ],
    );
  }

  Widget _profsSection() {
    return _buildSection(
      key: _profsKey,
      title: 'Professor Schedules',
      subtitle: 'Refresh faculty contacts and rebuild class timings',
      icon: Icons.school_rounded,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
          child: AppDropdown<String>(
            value: _profsCampus,
            items: [
              for (final c in _campuses)
                DropdownMenuItem(value: c, child: Text(_campusLabels[c] ?? c)),
            ],
            onChanged: (v) {
              if (v != null) _setStateIfMounted(() => _profsCampus = v);
            },
          ),
        ),
        _buildFilePicker(
          label: 'profs.json',
          file: _profsFile,
          extensions: ['json'],
          onChanged: (f) => _setStateIfMounted(() => _profsFile = f),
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
        AppButton(
          label: 'Rebuild Schedules',
          icon: Icons.sync_rounded,
          onTap: !_rebuildingProfs ? _rebuildProfessors : null,
          isLoading: _rebuildingProfs,
          expand: true,
        ),
        if (_profsProgress != null) _buildProgressIndicator(_profsProgress!),
        if (_profsResult != null) _buildResultBadge(_profsResult!),
      ],
    );
  }

  Widget _archiveSection() {
    return _buildSection(
      key: _archiveKey,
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
          onChanged: (v) => _setStateIfMounted(() => _archiveSemester = v ?? 1),
        ),
        const SizedBox(height: AppDesign.spacingSm + 4),
        AppButton(
          label: 'Archive All Users',
          icon: Icons.archive_rounded,
          onTap: !_archiving ? _archiveTimetables : null,
          isLoading: _archiving,
          expand: true,
        ),
        if (_archiveProgress != null)
          _buildProgressIndicator(_archiveProgress!),
        if (_archiveResult != null) _buildResultBadge(_archiveResult!),
      ],
    );
  }

  /// Titles of the [_switchSection]s being saved.
  final Set<String> _savingSwitches = {};

  /// Switches every live calendar link off at once. Feeds then serve an empty
  /// calendar, which clears subscribers' events.
  Widget _calendarLinksSection() => _switchSection(
        title: 'Live Calendar Links',
        icon: Icons.event_repeat_rounded,
        off: ConfigService().calendarFeedsOff,
        onText: 'On: students can subscribe to their timetable from their calendar app.',
        offText: 'Off: every link serves an empty calendar and the app hides the option.',
        confirmTitle: 'Turn off all calendar links?',
        confirmMessage: 'Every subscribed calendar empties at its next refresh. '
            'Turning them back on restores them; nobody needs to resubscribe.',
        subject: 'Calendar links are',
        setOff: ConfigService().setCalendarFeedsOff,
      );

  /// Switches the MCP server (workers/tabulr-mcp) off for students, e.g. if it
  /// eats into the Cloudflare account's shared daily requests.
  Widget _aiAccessSection() => _switchSection(
        key: _aiKey,
        title: 'Connect AI',
        icon: Icons.smart_toy_outlined,
        off: ConfigService().mcpOff,
        onText: 'On: students can connect an AI assistant from the My timetables page.',
        offText: 'Off for students: their assistants are refused and the app hides '
            'the button. Admin accounts still work.',
        confirmTitle: 'Turn off AI access for students?',
        confirmMessage: 'Their assistants stop getting answers from Tabulr within about a minute. '
            'Admin accounts keep working. Turning it back on restores '
            'everyone; nobody needs to reconnect.',
        subject: 'AI access is',
        setOff: ConfigService().setMcpOff,
      );

  Widget _switchSection({
    Key? key,
    required String title,
    required IconData icon,
    required bool off,
    required String onText,
    required String offText,
    required String confirmTitle,
    required String confirmMessage,
    required String subject,
    required Future<void> Function(bool off) setOff,
  }) {
    final color = off ? AppDesign.danger(context) : AppDesign.success(context);
    return _buildSection(
      key: key,
      title: title,
      icon: icon,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                off ? offText : onText,
                style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600),
              ),
            ),
            Switch(
              value: !off,
              onChanged: _savingSwitches.contains(title)
                  ? null
                  : (on) async {
                      if (!on) {
                        final ok = await AppDialog.confirm(
                          context: context,
                          title: confirmTitle,
                          message: confirmMessage,
                          confirmLabel: 'Turn off',
                        );
                        if (!ok) return;
                      }
                      _setStateIfMounted(() => _savingSwitches.add(title));
                      try {
                        await setOff(!on);
                        ToastService.showSuccess('$subject ${on ? 'on' : 'off'}');
                      } catch (e) {
                        ToastService.showError('Could not change it: $e');
                      } finally {
                        _setStateIfMounted(() => _savingSwitches.remove(title));
                      }
                    },
            ),
          ],
        ),
      ],
    );
  }

  Widget _semesterDatesSection() {
    final scheme = Theme.of(context).colorScheme;
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

    return _buildSection(
      key: _datesKey,
      title: 'Semester Dates',
      subtitle: 'Start, end, and exam windows used across calendars & exports',
      icon: Icons.date_range_rounded,
      children: [
        Text(
          'Drives the Calendar and exports. Applies to all users on next open.',
          style: TextStyle(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        for (final key in ConfigService.dateKeys)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.spacingXs + 2),
            child: AppTappable(
              borderRadius: AppDesign.cardBorderRadius(context),
              onTap: _savingDates ? null : () => _pickSemesterDate(key),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingSm + 4,
                  vertical: AppDesign.spacingSm + 2,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: AppDesign.cardBorderRadius(context),
                  border: Border.all(
                    color: scheme.outline.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ConfigService.dateLabels[key] ?? key,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurface.withValues(
                            alpha: AppDesign.opacityHigh,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      fmt(_semesterDates[key]!),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: AppDesign.spacingSm),
                    Icon(
                      Icons.edit_calendar_rounded,
                      size: 16,
                      color: AppDesign.muted(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: AppDesign.spacingSm),
        AppButton(
          label: 'Save Dates',
          icon: Icons.check_rounded,
          onTap: !_savingDates ? _saveSemesterDates : null,
          isLoading: _savingDates,
          expand: true,
        ),
        if (_datesResult != null) _buildResultBadge(_datesResult!),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final padding = ResponsiveService.getAdaptivePadding(
      context,
      const EdgeInsets.all(AppDesign.spacingMd),
    );
    final wide = MediaQuery.sizeOf(context).width >= 800;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Admin',
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.menu_book_outlined, size: 18),
            label: const Text('Handbook'),
            onPressed: () => Navigator.push(
              context,
              FadeSlidePageRoute(
                page: GuideScreen(
                  sections: adminGuideSections,
                  title: 'Admin handbook',
                  subtitle: 'What each part does, and the semester routine',
                  linkable: false,
                ),
              ),
            ),
          ),
        ],
      ),
      body: AdminWorkspace(
        padding: EdgeInsets.zero,
        child: SingleChildScrollView(
          padding: padding,
          child: wide ? _wideLayout() : _narrowLayout(),
        ),
      ),
    );
  }

  /// What needs doing comes first, then the pages, then uploads and settings.
  List<Widget> _top() => [
        AdminTodoPanel(freshness: _freshness, onOpen: _openTodo),
        const SizedBox(height: AppDesign.spacingMd),
        const UpstreamNoticesPanel(),
        _managementGrid(),
        const SizedBox(height: AppDesign.spacingMd),
        DataFreshnessPanel(rows: _freshness, onOpen: _open),
        const SizedBox(height: AppDesign.spacingMd),
      ];

  Widget _narrowLayout() {
    return Column(
      children: [
        ..._top(),
        Column(
          spacing: AppDesign.spacingMd,
          children: [
            _timetableUploadSection(),
            _archiveSection(),
            _examUploadSection(),
            _profsSection(),
            _semesterDatesSection(),
            _calendarLinksSection(),
            _aiAccessSection(),
          ],
        ),
      ],
    );
  }

  /// Cards of one width, so partial rows stay symmetric.
  Widget _managementGrid() {
    final phone = MediaQuery.sizeOf(context).width < 800;
    final perRow = phone ? 2 : 3;
    final gap = phone ? AppDesign.spacingSm : AppDesign.spacingMd;
    final cards = _managementCards();
    return LayoutBuilder(
      builder: (context, constraints) {
        final cardWidth = (constraints.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          alignment: WrapAlignment.center,
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: cardWidth, child: card),
          ],
        );
      },
    );
  }

  Widget _statusPill(String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      );

  Widget _wideLayout() {
    return Column(
      children: [
        AdminToolbar(
          leading: const Text(
            'Operations',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          children: [
            _statusPill(
              '${_campuses.length} campuses',
              Theme.of(context).colorScheme.primary,
            ),
            _statusPill(
              ConfigService().mcpOff ? 'Connect AI off' : 'Connect AI on',
              ConfigService().mcpOff
                  ? AppDesign.warning(context)
                  : AppDesign.success(context),
            ),
            _statusPill(
              ConfigService().calendarFeedsOff
                  ? 'Calendar links off'
                  : 'Calendar links on',
              ConfigService().calendarFeedsOff
                  ? AppDesign.warning(context)
                  : AppDesign.success(context),
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingMd),
        ..._top(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              flex: 3,
              child: Column(
                spacing: AppDesign.spacingMd,
                children: [_timetableUploadSection(), _archiveSection()],
              ),
            ),
            const SizedBox(width: AppDesign.spacingMd),
            Expanded(
              flex: 2,
              child: Column(
                spacing: AppDesign.spacingMd,
                children: [
                  _examUploadSection(),
                  _profsSection(),
                  _semesterDatesSection(),
                  _calendarLinksSection(),
                  _aiAccessSection(),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}

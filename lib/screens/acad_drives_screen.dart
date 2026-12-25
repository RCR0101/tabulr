import '../services/ui/secure_logger.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../utils/web_utils.dart' as web_utils;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../services/data/acad_drives_service.dart';
import '../services/data/drive_zip.dart';
import '../services/data/admin_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../services/data/auth_service.dart';
import '../utils/design_constants.dart';
import '../models/acad_file.dart';
import '../models/acad_resource_type.dart';
import '../widgets/acad_tag_editor.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/tutorial_service.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_search_field.dart';
import '../services/data/courses_master_service.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/course_picker_sheet.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/acad_drives/folder_tree.dart';
import '../widgets/acad_drives/file_card.dart';
import '../widgets/acad_drives/course_row.dart';
import '../widgets/acad_drives/drive_style.dart';

enum CourseSortOption { nameAsc, nameDesc, fileCountAsc, fileCountDesc, pyqDesc }

/// Newest first goes by the term a paper was set in (undated files last); the
/// crawl date on a file means nothing to a student, so it is not offered.
enum FileSortOption { yearDesc, nameAsc, nameDesc, sizeDesc, sizeAsc }

class AcadDrivesScreen extends StatefulWidget {
  const AcadDrivesScreen({super.key, this.initialCourse});

  /// Opens straight on this course's files, for links from other screens.
  final String? initialCourse;

  /// Stands in for the courses on the student's timetables in tests.
  @visibleForTesting
  static Set<String>? enrolledCodesForTest;

  /// A course another page asked to show (see AppShell.openAcadDrives).
  static final requestedCourse = ValueNotifier<String?>(null);

  /// Exam dates per course and today's date, for tests.
  @visibleForTesting
  static Map<String, ({DateTime? midsem, DateTime? compre})>? examsForTest;
  @visibleForTesting
  static DateTime Function()? clockForTest;
  @visibleForTesting
  static Map<String, Set<String>>? instructorsForTest;

  @override
  State<AcadDrivesScreen> createState() => _AcadDrivesScreenState();
}

class _AcadDrivesScreenState extends State<AcadDrivesScreen> {
  String? _selectedCourse;
  bool _showingBookmarks = false;
  Map<String, String> _selectedDriveLinks = {};
  List<AcadCourse> _courses = [];
  List<AcadFile> _courseFiles = [];
  List<AcadFile> _bookmarkedFiles = [];
  bool _isLoading = true;
  bool _isLoadingFiles = false;
  int _fileRequestId = 0;

  // Tree expansion for the open course: drives start open, folders closed.
  final Set<String> _collapsedDrives = {};
  final Set<String> _expandedFolders = {};
  final Set<AcadResourceType> _collapsedTypes = {};
  bool _byFolder = false;
  bool _coursesFailed = false;
  bool _filesFailed = false;

  bool _isSubmitting = false;
  String _searchQuery = '';
  CourseSortOption _courseSortOption = CourseSortOption.fileCountDesc;
  FileSortOption _fileSortOption = FileSortOption.yearDesc;
  AcadResourceType? _typeFilter;

  /// Only files whose folders name your section's instructor.
  bool _mineOnly = false;
  final TextEditingController _searchController = TextEditingController();
  final AcadDrivesService _drivesService = AcadDrivesService();
  Set<String> _enrolledCourseCodes = {};

  /// Your courses' exam dates and your sections' instructors, from your timetables.
  Map<String, ({DateTime? midsem, DateTime? compre})> _myExams = {};
  Map<String, Set<String>> _myInstructors = {};

  // Submit form controllers
  final TextEditingController _driveLinkController = TextEditingController();
  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _contributorController = TextEditingController();
  // Optional hints: a course pins the whole drive to it when it syncs.
  String? _submitCourse;
  AcadResourceType? _submitType;

  @override
  void initState() {
    super.initState();
    _loadEnrolledCourses();
    AcadDrivesScreen.requestedCourse.addListener(_onRequestedCourse);
    final initial = widget.initialCourse?.trim().toUpperCase();
    if (initial != null && initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _loadCourseFiles(initial);
      });
    }
    _loadCourses().then((_) {
      if (mounted) {
        TutorialService().autoStart(
          context,
          DrawerScreen.acadDrives,
          isMounted: () => mounted,
        );
      }
    });
    CommandPaletteActions.register(
      DrawerScreen.acadDrives,
      () => [
        CommandPaletteEntry(
          label: 'Submit Drive link',
          subtitle: 'Submit a new academic resource link',
          icon: Icons.add_link,
          category: CommandCategory.context,
          onSelect: _showSubmitDialog,
        ),
        if (_selectedCourse != null)
          CommandPaletteEntry(
            label: 'Back to courses',
            subtitle: 'Return to course list',
            icon: Icons.arrow_back,
            category: CommandCategory.context,
            onSelect: _goBackToCourses,
          ),
      ],
    );
  }

  @override
  void dispose() {
    CommandPaletteActions.unregister(DrawerScreen.acadDrives);
    _searchController.dispose();
    _driveLinkController.dispose();
    _titleController.dispose();
    _contributorController.dispose();
    AcadDrivesScreen.requestedCourse.removeListener(_onRequestedCourse);
    super.dispose();
  }

  void _onRequestedCourse() {
    final code = AcadDrivesScreen.requestedCourse.value;
    if (code != null && mounted) _loadCourseFiles(code);
  }

  Future<void> _loadEnrolledCourses() async {
    try {
      final codes = <String>{};
      final exams = <String, ({DateTime? midsem, DateTime? compre})>{};
      final instructors = <String, Set<String>>{};
      if (AcadDrivesScreen.enrolledCodesForTest case final seeded?) {
        codes.addAll(seeded);
        exams.addAll(AcadDrivesScreen.examsForTest ?? const {});
        instructors.addAll(AcadDrivesScreen.instructorsForTest ?? const {});
      } else {
        for (final tt in await TimetableService().getAllTimetables()) {
          final mine = <String>{};
          for (final sel in tt.selectedSections) {
            final code = sel.courseCode.trim().toUpperCase();
            mine.add(code);
            if (sel.section.instructor.trim().isNotEmpty) {
              instructors.putIfAbsent(code, () => {}).add(sel.section.instructor.trim());
            }
          }
          codes.addAll(mine);
          // One pass over the catalogue per timetable, not one per section.
          for (final c in tt.availableCourses) {
            final code = c.courseCode.trim().toUpperCase();
            if (!mine.contains(code)) continue;
            exams[code] = (midsem: c.midSemExam?.date, compre: c.endSemExam?.date);
          }
        }
      }
      if (codes.isEmpty || !mounted) return;
      setState(() {
        _enrolledCourseCodes = codes.map((c) => c.toUpperCase()).toSet();
        _myExams = exams;
        _myInstructors = instructors;
      });
    } catch (e) {
      SecureLogger.warning(
        'ACAD_DRIVES',
        'Failed to load enrolled course codes',
        {'error': e.toString()},
      );
    }
  }

  Future<void> _loadCourses({bool refresh = false}) async {
    if (_courses.isEmpty) setState(() => _isLoading = true);
    try {
      final data = await _drivesService.fetchAllCoursesData(refresh: refresh);
      if (!mounted) return;
      setState(() {
        _courses = _withTitles(data);
        _isLoading = false;
        _coursesFailed = false;
      });
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Course index failed', {'error': e.toString()});
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _coursesFailed = _courses.isEmpty;
      });
    }
  }

  /// The courses with their titles from the course list.
  List<AcadCourse> _withTitles(List<AcadCourse> courses) {
    final master = CoursesMasterService();
    return [
      for (final c in courses)
        if (c.code == unsortedCourseCode)
          c.named('Files not matched to a course yet')
        else if (master.getTitle(c.code) case final title when title != c.code)
          c.named(title)
        else
          c,
    ];
  }

  /// Opens a course straight on its past papers.
  Future<void> _openPapers(String code) async {
    await _loadCourseFiles(code);
    if (mounted && _selectedCourse == code) setState(() => _typeFilter = AcadResourceType.pyq);
  }

  Future<void> _loadCourseFiles(String courseCode, {bool refresh = false}) async {
    final requestId = ++_fileRequestId;
    setState(() {
      _isLoadingFiles = true;
      _selectedCourse = courseCode;
      _showingBookmarks = false;
      _filesFailed = false;
      _selectedDriveLinks = {};
      _courseFiles = [];
      _typeFilter = null;
      _mineOnly = false;
      _byFolder = false;
      _collapsedDrives.clear();
      _expandedFolders.clear();
      _collapsedTypes.clear();
      // A course search must not carry over as a filter on its files.
      _searchController.clear();
      _searchQuery = '';
    });

    try {
      final result = await _drivesService.fetchCourseFiles(
        courseCode,
        refresh: refresh,
      );
      if (_isAdmin) {
        try {
          await _drivesService.applyTagFixes(result.files);
        } catch (e) {
          SecureLogger.warning('ACAD_DRIVES', 'Tag fixes unavailable', {'error': e.toString()});
        }
      }
      if (!mounted || requestId != _fileRequestId) return;
      setState(() {
        _courseFiles = result.files;
        _selectedDriveLinks = result.driveLinks;
        _isLoadingFiles = false;
      });
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Course shard failed', {'error': e.toString()});
      if (!mounted || requestId != _fileRequestId) return;
      setState(() {
        _courseFiles = [];
        _isLoadingFiles = false;
        _filesFailed = true;
      });
    }
  }

  void _goBackToCourses() {
    _fileRequestId++;
    setState(() {
      _selectedCourse = null;
      _showingBookmarks = false;
      _selectedDriveLinks = {};
      _courseFiles = [];
      _bookmarkedFiles = [];
      _searchController.clear();
      _searchQuery = '';
    });
  }

  void _toggleBookmark(String fileId) {
    UserSettingsService().toggleAcadDriveBookmark(fileId);
    setState(() {});
  }

  Future<void> _loadBookmarks() async {
    // Shares the request id with course files: both fill the file pane, and
    // whichever was asked for last is the one to show.
    final requestId = ++_fileRequestId;
    setState(() {
      _isLoadingFiles = true;
      _showingBookmarks = true;
      _selectedCourse = null;
      _searchController.clear();
      _searchQuery = '';
    });

    try {
      final bookmarkIds = UserSettingsService().acadDriveBookmarks;
      if (bookmarkIds.isEmpty) {
        if (!mounted || requestId != _fileRequestId) return;
        setState(() {
          _bookmarkedFiles = [];
          _isLoadingFiles = false;
        });
        return;
      }
      final files = await _drivesService.fetchFilesByIds(bookmarkIds);
      if (!mounted || requestId != _fileRequestId) return;
      setState(() {
        _bookmarkedFiles = files;
        _isLoadingFiles = false;
      });
    } catch (e) {
      if (!mounted || requestId != _fileRequestId) return;
      setState(() {
        _bookmarkedFiles = [];
        _isLoadingFiles = false;
      });
      SecureLogger.error('UI', 'Failed to load bookmarks', e);
      ToastService.showError(
        'Couldn\'t load your bookmarks. Check your connection and try again.',
      );
    }
  }

  bool _isEnrolledCourse(AcadCourse course) =>
      course.codes.any(_enrolledCourseCodes.contains);

  /// Every course in the current sort order, the student's own courses first.
  List<AcadCourse> get _sortedCourses {
    final key = (_courses, _courseSortOption, _enrolledCourseCodes);
    if (_sortedMemo case (final k, final v) when k == key) return v;
    final sorted = List.of(_courses);
    int byCode(AcadCourse a, AcadCourse b) =>
        a.code.toLowerCase().compareTo(b.code.toLowerCase());
    int byCount(AcadCourse a, AcadCourse b) => a.fileCount.compareTo(b.fileCount);
    sorted.sort(switch (_courseSortOption) {
      CourseSortOption.nameAsc => byCode,
      CourseSortOption.nameDesc => (a, b) => byCode(b, a),
      CourseSortOption.fileCountAsc => byCount,
      CourseSortOption.fileCountDesc => (a, b) => byCount(b, a),
      CourseSortOption.pyqDesc => (a, b) => b.pastPaperCount.compareTo(a.pastPaperCount),
    });
    bool unsorted(AcadCourse c) => c.code == unsortedCourseCode;
    final result = [
      ...sorted.where(_isEnrolledCourse),
      ...sorted.where((c) => !_isEnrolledCourse(c) && !unsorted(c)),
      ...sorted.where(unsorted),
    ];
    _sortedMemo = (key, result);
    return result;
  }

  (Object, List<AcadCourse>)? _sortedMemo;

  List<AcadCourse> get _filteredCourses {
    if (_searchQuery.isEmpty) return _sortedCourses;
    final query = _searchQuery.toLowerCase();
    return _sortedCourses.where((course) {
      return course.codes.any((c) => c.toLowerCase().contains(query)) ||
          course.name.toLowerCase().contains(query);
    }).toList();
  }

  /// Files the search found by what they say, not their name.
  Set<String> _inside = const {};

  Future<void> _searchInside() async {
    final code = _selectedCourse;
    final query = _searchQuery;
    if (code == null || code == unsortedCourseCode || query.trim().length < 3) {
      if (_inside.isNotEmpty) setState(() => _inside = const {});
      return;
    }
    try {
      final words = await _drivesService.fetchCourseWords(code);
      // They typed on, or moved to another course.
      if (!mounted || code != _selectedCourse || query != _searchQuery) return;
      setState(() => _inside = words.search(query));
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Search inside files failed', {'error': e.toString()});
    }
  }

  static bool _nameHas(AcadFile file, String query) =>
      file.name.toLowerCase().contains(query) ||
      file.path.toLowerCase().contains(query) ||
      file.tags.join(' ').toLowerCase().contains(query);

  List<AcadFile> get _filteredFiles {
    final key = (_courseFiles, _searchQuery, _typeFilter, _fileSortOption, _mineOnly, _inside);
    final mine = _mineOnly ? _myInstructorTokens : const <String>{};
    if (_filesMemo case (final k, final v) when k == key) return v;
    final query = _searchQuery.toLowerCase();
    final filtered = _courseFiles.where((file) {
      if (_typeFilter != null &&
          file.type != _typeFilter) {
        return false;
      }
      if (_mineOnly && !acadMentions(file, mine)) return false;
      if (query.isEmpty) return true;
      return _nameHas(file, query) || _inside.contains(file.id);
    }).toList();

    // Keys computed once per file, not once per comparison. Name breaks ties.
    final names = {
      for (final f in filtered) f: f.name.toLowerCase(),
    };
    final keys = {
      for (final f in filtered)
        f: switch (_fileSortOption) {
          FileSortOption.yearDesc => -acadTermKey(f),
          FileSortOption.nameAsc || FileSortOption.nameDesc => 0,
          FileSortOption.sizeAsc => f.size,
          FileSortOption.sizeDesc => -(f.size),
        },
    };
    final byNameDesc = _fileSortOption == FileSortOption.nameDesc;
    filtered.sort((a, b) {
      final c = keys[a]!.compareTo(keys[b]!);
      if (c != 0) return c;
      final n = names[a]!.compareTo(names[b]!);
      return byNameDesc ? -n : n;
    });
    _filesMemo = (key, filtered);
    return filtered;
  }

  (Object, List<AcadFile>)? _filesMemo;

  void _openFile(AcadFile file, String type) async {
    if (kIsWeb) {
      final url = type == 'drive' ? file.driveLink : file.url;
      if (url != null) {
        web_utils.openUrl(url);
      } else {
        ToastService.showError('File URL not available');
      }
    }
  }

  bool _isDownloading = false;

  /// The files a zip download left out, each with a plain reason and, where
  /// there is a link, a button to open that one file directly.
  void _showDownloadFailures(List<DownloadFailure> failures) {
    if (!mounted) return;
    final text = Theme.of(context).textTheme;
    AppDialog.adaptive(
      context: context,
      title: '${failures.length} ${failures.length == 1 ? 'file' : 'files'} not in the zip',
      icon: Icons.error_outline_rounded,
      iconColor: AppDesign.warning(context),
      content: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: failures.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (context, i) {
            final f = failures[i];
            final slash = f.path.lastIndexOf('/');
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(f.path.substring(slash + 1),
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (slash > 0)
                    Text(f.path.substring(0, slash),
                        style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
                  Text(f.reason, style: text.bodySmall?.copyWith(color: AppDesign.warning(context))),
                ],
              ),
              trailing: f.url == null
                  ? null
                  : IconButton(
                      tooltip: 'Open this file',
                      icon: const Icon(Icons.open_in_new_rounded),
                      onPressed: () => launchUrl(Uri.parse(f.url!), mode: LaunchMode.externalApplication),
                    ),
            );
          },
        ),
    );
  }

  /// Every recent paper and solution for one exam, in a zip to keep offline.
  Future<void> _saveExamPack(String code, String exam) async {
    if (_isDownloading) return;
    final AcadCourseFiles course;
    try {
      course = await _drivesService.fetchCourseFiles(code);
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Exam pack failed', {'error': e.toString()});
      ToastService.showError('Could not load the papers for $code. Try again.');
      return;
    }
    if (!mounted) return;
    final label = acadExamLabel(exam) ?? exam;
    final pack = acadExamPack(course.files, exam);
    if (pack.isEmpty) {
      ToastService.showInfo('No $label papers are marked for $code yet. Open the course to see all its files.');
      return;
    }
    final tree = FolderTree();
    for (final f in pack) {
      tree.addFile([acadTermLabel(f) ?? 'Year not known'], f);
    }
    await _downloadAsZip('$code $label papers', tree);
  }

  Future<void> _downloadAsZip(String zipName, FolderTree folderTree) async {
    if (!kIsWeb) {
      ToastService.showError('Mass download is only available on web');
      return;
    }
    if (_isDownloading) return;

    final zip = DriveZip(folderTree.collectAllFiles());
    final failures = zip.failures;
    if (zip.total == 0) {
      ToastService.showError('None of these files can be downloaded',
          actionLabel: 'See why', onAction: () => _showDownloadFailures(failures));
      return;
    }

    _isDownloading = true;
    final total = zip.total;
    final progressNotifier = ValueNotifier<String>('Preparing $total files…');
    final progressValue = ValueNotifier<double>(0);

    AppDialog.open<void>(
      context: context,
      dismissible: false,
      builder:
          (ctx) => PopScope(
            canPop: false,
            child: AppDialogFrame(
              title: 'Making your zip',
              subtitle: zipName,
              icon: Icons.folder_zip_outlined,
              content: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ValueListenableBuilder<String>(
                    valueListenable: progressNotifier,
                    builder: (_, text, _) => Text(text),
                  ),
                  const SizedBox(height: 12),
                  ValueListenableBuilder<double>(
                    valueListenable: progressValue,
                    builder:
                        (_, value, _) => LinearProgressIndicator(
                          value: value > 0 ? value : null,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                        ),
                  ),
                ],
              ),
              actions: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  onTap: () {
                    zip.cancelled = true;
                    Navigator.of(ctx).pop();
                  },
                ),
              ],
            ),
          ),
    );

    try {
      await zip.fetch((done) {
        progressValue.value = done / total;
        progressNotifier.value = 'Downloading $done/$total files…';
      });

      if (zip.cancelled) {
        ToastService.showInfo('Download cancelled');
        return;
      }

      if (zip.fetched == 0) {
        if (mounted) Navigator.of(context).pop();
        ToastService.showError('None of the ${failures.length} files could be downloaded',
            actionLabel: 'See why', onAction: () => _showDownloadFailures(failures));
        return;
      }

      progressNotifier.value = 'Creating zip…';
      progressValue.value = 0;

      await Future.delayed(const Duration(milliseconds: 50));

      final zipBytes = await zip.encode();
      if (mounted) Navigator.of(context).pop();

      if (zipBytes == null) {
        ToastService.showError('Couldn\'t create zip file');
        return;
      }

      final sanitized = zipName.replaceAll(RegExp(r'[^\w\s\-.]'), '_');
      web_utils.downloadBlob(zipBytes, '$sanitized.zip');

      if (failures.isEmpty) {
        ToastService.showSuccess('Downloaded ${zip.fetched} files');
      } else {
        ToastService.showWarning(
            'Downloaded ${zip.fetched} files; ${failures.length} are missing from the zip',
            actionLabel: 'See which', onAction: () => _showDownloadFailures(failures));
      }
    } catch (e) {
      if (mounted) Navigator.of(context).pop();
      SecureLogger.error('UI', 'Download failed', e);
      ToastService.showError(
        'The download didn\'t finish. Check your connection and try again.',
      );
    } finally {
      _isDownloading = false;
      progressNotifier.dispose();
      progressValue.dispose();
    }
  }

  Future<void> _showFileInfo(AcadFile file) async {
    return AppDialog.adaptive(
      context: context,
      title: file.name,
      icon: Icons.info_outline,
      content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoRow('Size', _formatFileSize(file.size)),
            InfoRow('Uploaded', _formatDate(file.uploadedAt)),

            if (file.contributor case final contributor?)
              InfoRow('Contributor', contributor),

            if (file.driveName case final drive?) InfoRow('Drive', drive),

            if (file.courseCodes?.firstOrNull case final code?)
              InfoRow('Course', code),

            if (file.tags.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Tags',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children:
                    file.tags
                        .map(
                          (tag) => Chip(
                            label: Text(
                              tag,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            backgroundColor:
                                Theme.of(
                                  context,
                                ).colorScheme.secondaryContainer,
                          ),
                        )
                        .toList(),
              ),
            ],
          ],
        ),
    );
  }

  static const _reportReasons = {
    'wrong_course': "It's for a different course",
    'wrong_type': "It's in the wrong section (like notes under past papers)",
    'wrong_exam_or_term': 'The exam or the year is wrong',
    'broken': "It won't open, or it's blank",
    'other': 'Something else',
  };

  /// Lets a student flag a misfiled or broken file; admins review the reports.
  Future<void> _reportFile(AcadFile file) async {
    if (!AuthService().isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to report a file.');
      return;
    }
    var reason = 'wrong_course';
    final note = TextEditingController();
    final send = await AppDialog.adaptive<bool>(
      context: context,
      title: 'Report a problem',
      subtitle: file.name,
      icon: Icons.flag_outlined,
      content: StatefulBuilder(
        builder: (context, setLocal) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in _reportReasons.entries)
              AppDialogOption(
                title: e.value,
                selected: e.key == reason,
                onTap: () => setLocal(() => reason = e.key),
              ),
            const SizedBox(height: 8),
            TextField(
              controller: note,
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
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context, false),
        ),
        AppButton(
          label: 'Send report',
          onTap: () => Navigator.pop(context, true),
        ),
      ],
    );
    final text = note.text.trim();
    note.dispose();
    if (send != true) return;
    try {
      await _drivesService.reportFile({
        'fileId': file.id,
        'fileName': file.name,
        if (_selectedCourse != null) 'courseCode': _selectedCourse,
        'reason': reason,
        if (text.isNotEmpty) 'note': text,
        'reportedBy': AuthService().userEmail,
        'status': 'open',
        'reportedAt': FieldValue.serverTimestamp(),
      });
      ToastService.showSuccess('Thanks. Someone will check this file.');
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Report failed', {'error': e.toString()});
      ToastService.showError("Couldn't send the report. Try again in a bit.");
    }
  }

  /// False, not an error, where Firebase isn't up: whether to offer tagging must
  /// never be what stops a course's files from showing.
  bool get _isAdmin {
    try {
      return AdminService().isAdmin;
    } catch (_) {
      return false;
    }
  }

  /// Lets an admin put a file under the right type, exam, term and courses.
  Future<void> _editTags(AcadFile file) async {
    final fileId = file.id;
    final tags = await showAcadTagEditor(context, file, course: _selectedCourse);
    if (tags == null || !mounted) return;
    try {
      await _drivesService.saveFileTags(fileId, tags);
      if (!mounted) return;
      setState(() {
        file.applyTags(tags);
        // New lists: the filtered and paired views are cached against these.
        _courseFiles = [..._courseFiles];
        _bookmarkedFiles = [..._bookmarkedFiles];
      });
      ToastService.showSuccess('Tags saved. Students see them after the next Acad Drives sync.');
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Retag failed', {'error': e.toString()});
      ToastService.showError("Couldn't save the tags. Check your admin access and try again.");
    }
  }

  Future<void> _showSubmitDialog() async {
    if (!AuthService().isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to submit a drive link.');
      return;
    }
    _submitCourse = _selectedCourse;
    _submitType = null;
    return AppDialog.adaptive(
      context: context,
      title: 'Share your notes or papers',
      subtitle: 'Goes live for everyone once it is checked',
      icon: Icons.cloud_upload_outlined,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _driveLinkController,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Google Drive Link *',
                hint: 'https://drive.google.com/file/d/...',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Title *',
                hint: 'e.g., Algorithm Analysis Notes',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _contributorController,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Contributor Name *',
                hint: 'Your name as it should appear',
              ),
            ),
            const SizedBox(height: 16),
            StatefulBuilder(
              builder: (context, setDialogState) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    icon: const Icon(Icons.school_outlined, size: 18),
                    label: Text(_submitCourse == null
                        ? 'Course (optional, leave empty for a multi-course drive)'
                        : 'Course: $_submitCourse'),
                    onPressed: () async {
                      final picked = await showCoursePicker(context, title: 'Which course is this for?');
                      if (picked == null || picked.isEmpty) return;
                      setDialogState(() => _submitCourse = picked.first.courseCode);
                    },
                  ),
                  const SizedBox(height: 16),
                  AppDropdown<AcadResourceType?>(
                    isExpanded: true,
                    value: _submitType,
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
                    onChanged: (t) => setDialogState(() => _submitType = t),
                  ),
                ],
              ),
            ),
          ],
        ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(),
        ),
        AppButton(label: 'Submit', onTap: _isSubmitting ? null : _submitLink),
      ],
    );
  }

  Future<void> _submitLink() async {
    if (_driveLinkController.text.isEmpty ||
        _titleController.text.isEmpty ||
        _contributorController.text.isEmpty) {
      ToastService.showError('Please fill in all required fields');
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    try {
      final authService = AuthService();
      final userEmail = authService.userEmail;

      final submissionData = {
        'driveLink': _driveLinkController.text.trim(),
        'title': _titleController.text.trim(),
        'contributorName': _contributorController.text.trim(),
        'submittedBy': userEmail ?? 'anonymous',
        'status': 'pending',
        'submittedAt': FieldValue.serverTimestamp(),
        if (_submitCourse != null) 'courseCode': _submitCourse,
        if (_submitType != null) 'resourceType': _submitType!.key,
      };

      await _drivesService.submitDriveLink(submissionData);

      ToastService.showSuccess(
        'Thank you! Your submission has been received and is pending approval.',
      );

      if (mounted) {
        Navigator.of(context).pop();
      }

      _driveLinkController.clear();
      _titleController.clear();
      _contributorController.clear();
    } catch (e) {
      SecureLogger.error('UI', 'Failed to submit', e);
      ToastService.showError(
        'Couldn\'t send that link. Check your connection and try again.',
      );
    } finally {
      setState(() {
        _isSubmitting = false;
      });
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  static const _courseSortLabels = {
    CourseSortOption.fileCountDesc: 'Most files',
    CourseSortOption.pyqDesc: 'Most past papers',
    CourseSortOption.fileCountAsc: 'Fewest files',
    CourseSortOption.nameAsc: 'Code A–Z',
    CourseSortOption.nameDesc: 'Code Z–A',
  };

  static const _fileSortLabels = {
    FileSortOption.yearDesc: 'Newest first',
    FileSortOption.nameAsc: 'Name A–Z',
    FileSortOption.nameDesc: 'Name Z–A',
    FileSortOption.sizeDesc: 'Largest first',
    FileSortOption.sizeAsc: 'Smallest first',
  };

  void _showSortPicker<T>({
    required String title,
    required T current,
    required Map<T, String> labels,
    required ValueChanged<T> onPick,
  }) {
    AppDialog.adaptive(
      context: context,
      title: title,
      icon: Icons.swap_vert_rounded,
      content: Column(
        children: [
          for (final e in labels.entries)
            AppDialogOption(
              title: e.value,
              selected: e.key == current,
              onTap: () {
                setState(() => onPick(e.key));
                Navigator.pop(context);
              },
            ),
        ],
      ),
    );
  }

  /// A sort control that names the order in force, so it reads as a value.
  Widget _sortButton(String label, VoidCallback onTap) => TextButton.icon(
    onPressed: onTap,
    icon: const Icon(Icons.swap_vert_rounded, size: 18),
    label: Text(label),
    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
  );

  static const _months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  String _formatDate(DateTime? date) {
    if (date == null) return 'Unknown';
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }

  AcadCourse? _courseEntryFor(String? code) {
    if (code == null) return null;
    final c = code.toUpperCase();
    for (final course in _courses) {
      if (course.codes.contains(c)) return course;
    }
    return null;
  }

  void _onResourceSearchChanged(String value) {
    setState(() => _searchQuery = value);
    _searchInside();
  }

  void _clearResourceSearch() {
    _searchController.clear();
    setState(() => _searchQuery = '');
  }

  Future<void> _refreshCourses() => _loadCourses(refresh: true);

  BoxDecoration _panel(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return BoxDecoration(
      color: scheme.surfaceContainerLow,
      borderRadius: AppDesign.cardBorderRadius(context),
      border: Border.all(color: scheme.outlineVariant.withValues(alpha: .5)),
    );
  }

  Widget _savedButton() {
    final n = UserSettingsService().acadDriveBookmarks.length;
    final label = Text(n == 0 ? 'Saved' : 'Saved · $n');
    const icon = Icon(Icons.bookmarks_outlined, size: 18);
    return _showingBookmarks
        ? FilledButton.icon(onPressed: _goBackToCourses, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: _loadBookmarks, icon: icon, label: label);
  }

  /// Search stays put above every view; on phones the saved and share buttons
  /// sit under it on the course list only, where there is room.
  Widget _buildSearchBar(bool mobile) {
    final hint =
        _showingBookmarks
            ? 'Search saved files'
            : _selectedCourse != null
            ? 'Search names and text in $_selectedCourse'
            : 'Search courses, e.g. CS F111 or Chemistry';
    final search = Semantics(
      key: TutorialKeys.acadDrivesSearch,
      label: 'Search Acad Drives',
      textField: true,
      child: AppSearchField(
        controller: _searchController,
        hint: hint,
        dense: true,
        onChanged: _onResourceSearchChanged,
        onClear: _clearResourceSearch,
      ),
    );
    final share = FilledButton.tonalIcon(
      key: TutorialKeys.acadDrivesSubmit,
      onPressed: _showSubmitDialog,
      icon: const Icon(Icons.add_link_rounded, size: 18),
      label: const Text('Share a drive'),
    );
    if (!mobile) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Row(
          children: [
            Expanded(child: search),
            const SizedBox(width: 10),
            _savedButton(),
            const SizedBox(width: 8),
            share,
          ],
        ),
      );
    }
    final onHome = _selectedCourse == null && !_showingBookmarks;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          search,
          if (onHome) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _savedButton()),
                const SizedBox(width: 8),
                Expanded(child: share),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildContent(bool wide) {
    if (_showingBookmarks) return _buildBookmarksView();
    if (_selectedCourse == null) return _buildCoursesView();
    if (!wide) return _buildFilesView(inset: 16);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCourseNavigator(),
          const SizedBox(width: 20),
          Expanded(child: _buildFilesView(inset: 0)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mobile = ResponsiveService.isMobile(context);
    final inside = _selectedCourse != null || _showingBookmarks;
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Academic Drives',
        leading:
            inside
                ? IconButton(
                  onPressed: _goBackToCourses,
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'All courses',
                )
                : null,
        actions: [
          PageInfoHelper.infoButton(
            context,
            PageInfoHelper.acadDrives,
            key: TutorialKeys.infoAcadDrives,
          ),
          const SizedBox(width: AppDesign.spacingSm),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 1050;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1320),
              child: Column(
                children: [
                  _buildSearchBar(mobile),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: AppDesign.motionStandard,
                      switchInCurve: AppDesign.curveStandard,
                      switchOutCurve: AppDesign.curveStandard,
                      child: KeyedSubtree(
                        key: ValueKey(
                          _showingBookmarks
                              ? '_bookmarks'
                              : (_selectedCourse ?? '_courses'),
                        ),
                        child: _buildContent(wide),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// A centred explanation with, where there is one, the thing to do next.
  Widget _message({
    required IconData icon,
    required String title,
    required String body,
    Widget? action,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppDesign.spacingXl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: scheme.primary),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              Text(
                body,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              ),
              if (action != null) ...[const SizedBox(height: 16), action],
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(
    String title, {
    Key? key,
    String? caption,
    Widget? trailing,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      key: key,
      padding: EdgeInsets.fromLTRB(16, 18, trailing == null ? 16 : 8, 8),
      child: Row(
        children: [
          Text(
            title,
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (caption != null) ...[
            const SizedBox(width: 8),
            Text(
              caption,
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          const Spacer(),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _examRow(({String code, String exam, DateTime date, DateTime today}) e) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final days = DateTime(e.date.year, e.date.month, e.date.day)
        .difference(DateTime(e.today.year, e.today.month, e.today.day))
        .inDays;
    final when = days == 0 ? 'today' : days == 1 ? 'tomorrow' : 'in $days days';
    final papers = pyqLabel(_courseEntryFor(e.code)?.pastPapers) ?? 'No past papers yet';
    final hue = driveTypeColor(AcadResourceType.pyq, context);
    return Material(
      color: scheme.surfaceContainerLow,
      borderRadius: AppDesign.cardBorderRadius(context),
      child: InkWell(
        borderRadius: AppDesign.cardBorderRadius(context),
        onTap: () => _openPapers(e.code),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
          child: Row(
            children: [
              Icon(Icons.event_note_rounded, color: hue, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${e.code} · ${acadExamLabel(e.exam)} $when',
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${_shortDate(e.date)} · $papers',
                      style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              if (kIsWeb && pyqLabel(_courseEntryFor(e.code)?.pastPapers) != null)
                IconButton(
                  onPressed: () => _saveExamPack(e.code, e.exam),
                  icon: const Icon(Icons.download_rounded, size: 20),
                  tooltip: 'Save the ${acadExamLabel(e.exam)} papers for offline',
                ),
              Text('See papers', style: text.labelLarge?.copyWith(color: hue, fontWeight: FontWeight.w700)),
              Icon(Icons.chevron_right_rounded, color: hue),
            ],
          ),
        ),
      ),
    );
  }

  Widget _courseRow(
    AcadCourse course, {
    bool compact = false,
    int? titleLines,
  }) {
    final code = course.code;
    final starredCodes = UserSettingsService().starredCourses;
    return CourseRow(
      course: course,
      compact: compact,
      titleLines: titleLines,
      selected: code == _selectedCourse,
      starred: starredCodes.contains(code),
      onTap: () => _loadCourseFiles(code),
      onToggleStar:
          compact || code == unsortedCourseCode
              ? null
              : () {
                UserSettingsService().toggleStarredCourse(code);
                setState(() {});
              },
    );
  }

  Widget _buildCoursesView() {
    final mobile = ResponsiveService.isMobile(context);
    if (_isLoading) return AcadDrivesSkeleton(grid: !mobile);
    if (_coursesFailed) {
      return _message(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load the course list",
        body: 'Check your connection and try again.',
        action: FilledButton(
          onPressed: _refreshCourses,
          child: const Text('Try again'),
        ),
      );
    }

    final courses = _filteredCourses;
    final searching = _searchQuery.isNotEmpty;
    if (courses.isEmpty) {
      return _message(
        icon: Icons.search_off_rounded,
        title: searching ? 'No course matches "$_searchQuery"' : 'No courses yet',
        body:
            searching
                ? 'Try the course code, like CS F111, or a word from its name, like Chemistry.'
                : 'Nobody has shared a drive yet. If you have one, share it.',
        action:
            searching
                ? TextButton(
                  onPressed: _clearResourceSearch,
                  child: const Text('Clear search'),
                )
                : null,
      );
    }

    final starredCodes = UserSettingsService().starredCourses;
    final enrolled =
        searching ? const <AcadCourse>[] : courses.where(_isEnrolledCourse).toList();
    final starred =
        searching
            ? const <AcadCourse>[]
            : courses
                .where((c) => !_isEnrolledCourse(c) && starredCodes.contains(c.code))
                .toList();
    final rest =
        searching
            ? courses
            : courses
                .where((c) => !_isEnrolledCourse(c) && !starredCodes.contains(c.code))
                .toList();

    Widget section(List<AcadCourse> items) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver:
          mobile
              ? SliverList.separated(
                itemCount: items.length,
                itemBuilder: (_, i) => _courseRow(items[i]),
                separatorBuilder: (_, __) => const SizedBox(height: 6),
              )
              : SliverGrid(
                delegate: SliverChildBuilderDelegate(
                  (_, i) => _courseRow(items[i], titleLines: 2),
                  childCount: items.length,
                ),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 440,
                  mainAxisExtent: 96,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
              ),
    );

    String plural(int n, String word) => '$n $word${n == 1 ? '' : 's'}';
    final today = AcadDrivesScreen.clockForTest?.call() ?? DateTime.now();
    final upcoming = [
      for (final MapEntry(key: code, value: e) in _myExams.entries)
        if (acadNextExam(midsem: e.midsem, compre: e.compre, today: today) case final next?)
          (code: code, exam: next.exam, date: next.date, today: today),
    ]..sort((a, b) => a.date.compareTo(b.date));
    // One order for every section, so the control sits on each header.
    final sortButton = _sortButton(
      _courseSortLabels[_courseSortOption]!,
      () => _showSortPicker(
        title: 'Sort courses',
        current: _courseSortOption,
        labels: _courseSortLabels,
        onPick: (v) => _courseSortOption = v,
      ),
    );
    final grouped = enrolled.isNotEmpty || starred.isNotEmpty;

    return RefreshIndicator(
      onRefresh: _refreshCourses,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (!searching)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Past papers, slides and notes that seniors shared on Google Drive, sorted by course. Pick a course to see its files.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (!searching && upcoming.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionHeader('Exams coming up', caption: 'past papers for each'),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: upcoming.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) => _examRow(upcoming[i]),
              ),
            ),
          ],
          if (enrolled.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionHeader(
                'Your courses',
                key: TutorialKeys.acadDrivesYourCourses,
                caption: 'from your timetables',
                trailing: sortButton,
              ),
            ),
            section(enrolled),
          ],
          if (starred.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: _sectionHeader('Starred', trailing: sortButton),
            ),
            section(starred),
          ],
          SliverToBoxAdapter(
            child: _sectionHeader(
              searching ? 'Matching courses' : grouped ? 'All courses' : 'Courses',
              caption: plural(rest.length, 'course'),
              trailing: sortButton,
            ),
          ),
          section(rest),
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }

  Widget _buildCourseNavigator() {
    final courses = _sortedCourses;
    return Container(
      width: 300,
      decoration: _panel(context),
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 16),
      child: ListView.builder(
        padding: const EdgeInsets.all(6),
        itemCount: courses.length,
        itemBuilder: (_, i) => _courseRow(courses[i], compact: true),
      ),
    );
  }

  /// Files per resource type in the open course; files the crawler never
  /// classified count as Other.
  Map<AcadResourceType, int> get _typeCounts {
    final counts = <AcadResourceType, int>{};
    for (final file in _courseFiles) {
      final type = file.type;
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// The filtered files split by type, in the enum's order (past papers first).
  List<(AcadResourceType, List<AcadFile>)> _typeGroups(
    List<AcadFile> files,
  ) {
    if (_typeMemo case (final k, final v) when identical(k, files)) return v;
    final groups = <AcadResourceType, List<AcadFile>>{};
    for (final f in files) {
      groups
          .putIfAbsent(
            f.type,
            () => [],
          )
          .add(f);
    }
    final result = [
      for (final t in AcadResourceType.values)
        if (groups[t] case final g?) (t, g),
    ];
    _typeMemo = (files, result);
    return result;
  }

  (Object, List<(AcadResourceType, List<AcadFile>)>)? _typeMemo;

  /// What's missing from a course's past papers, worded as a request, or null.
  String? _papersWanted(String code) {
    final papers = _courseEntryFor(code)?.pastPapers ?? const [];
    if (papers.isEmpty || papers.first == 0) return 'No past papers here yet.';
    if (papers.length < 3) return null;
    final now = (AcadDrivesScreen.clockForTest?.call() ?? DateTime.now()).year;
    final last = papers[2];
    return now - last >= 3 ? 'Newest past paper is from $last.' : null;
  }

  Widget _buildCourseHeader(String code, double inset) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final mobile = ResponsiveService.isMobile(context);
    final unsorted = code == unsortedCourseCode;
    final title = _courseEntryFor(code)?.name ?? '';
    final starred = UserSettingsService().starredCourses.contains(code);
    final files = _courseFiles.length;
    final drives = _courseFiles.map((f) => f.driveName).toSet().length;
    final ask = unsorted ? null : _papersWanted(code);
    final summary =
        unsorted
            ? 'The sorter could not tell which course these $files files belong to. Search by file name to find one.'
            : '$files file${files == 1 ? '' : 's'} from $drives drive${drives == 1 ? '' : 's'} shared by students';

    final star = Tooltip(
      message: 'Starred courses stay at the top of the course list',
      child:
          starred
              ? FilledButton.tonalIcon(
                onPressed: () => setState(() => UserSettingsService().toggleStarredCourse(code)),
                icon: const Icon(Icons.star_rounded, size: 18),
                label: const Text('Starred'),
              )
              : OutlinedButton.icon(
                onPressed: () => setState(() => UserSettingsService().toggleStarredCourse(code)),
                icon: const Icon(Icons.star_outline_rounded, size: 18),
                label: const Text('Star'),
              ),
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 12, inset, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  unsorted ? 'Unsorted files' : code,
                  style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                if (title.isNotEmpty && !unsorted)
                  Text(
                    title,
                    style: text.titleMedium?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                if (!_isLoadingFiles && files > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    summary,
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                  if (ask != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        children: [
                          Text(ask, style: text.bodySmall?.copyWith(color: driveTypeColor(AcadResourceType.pyq, context), fontWeight: FontWeight.w600)),
                          TextButton(
                            onPressed: _showSubmitDialog,
                            style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: const EdgeInsets.symmetric(horizontal: 6)),
                            child: const Text('Share yours'),
                          ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (!unsorted) ...[const SizedBox(width: 8), star],
          if (!mobile)
            IconButton(
              onPressed: () => _loadCourseFiles(code, refresh: true),
              icon: const Icon(Icons.refresh_rounded, size: 20),
              tooltip: 'Reload files',
            ),
        ],
      ),
    );
  }

  /// Type chips (they filter), the type/folder switch and the sort order.
  int _mineCount() {
    final tokens = _myInstructorTokens;
    return tokens.isEmpty ? 0 : _courseFiles.where((f) => acadMentions(f, tokens)).length;
  }

  Widget _buildFileControls({
    required Map<AcadResourceType, int> counts,
    required bool canGroupByType,
    required bool byFolder,
    required double inset,
  }) {
    final mobile = ResponsiveService.isMobile(context);
    final chips = [
      for (final t in <AcadResourceType?>[
        null,
        ...AcadResourceType.values.where(counts.containsKey),
      ])
        ChoiceChip(
          avatar:
              t == null
                  ? null
                  : Icon(driveTypeIcon(t), size: 16, color: driveTypeColor(t, context)),
          label: Text(
            t == null ? 'All · ${_courseFiles.length}' : '${t.label} · ${counts[t]}',
          ),
          showCheckmark: false,
          selected: _typeFilter == t,
          onSelected: (_) => setState(() => _typeFilter = t),
        ),
      if (_mineCount() case final n when n > 0)
        FilterChip(
          avatar: Icon(Icons.person_pin_rounded, size: 16, color: Theme.of(context).colorScheme.tertiary),
          label: Text('Your instructor · $n'),
          tooltip: 'Files whose folders name your section\'s instructor',
          showCheckmark: false,
          selected: _mineOnly,
          onSelected: (on) => setState(() => _mineOnly = on),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (canGroupByType)
          mobile
              ? SizedBox(
                height: 44,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: EdgeInsets.symmetric(horizontal: inset, vertical: 4),
                  itemCount: chips.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) => chips[i],
                ),
              )
              : Padding(
                padding: EdgeInsets.fromLTRB(inset, 6, inset, 0),
                child: Wrap(spacing: 6, runSpacing: 6, children: chips),
              ),
        Padding(
          padding: EdgeInsets.fromLTRB(inset, 8, inset == 0 ? 0 : inset - 8, 4),
          child: Row(
            children: [
              if (canGroupByType)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('By type'),
                      icon: Icon(Icons.category_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: true,
                      label: Text('By folder'),
                      icon: Icon(Icons.account_tree_outlined, size: 18),
                    ),
                  ],
                  selected: {byFolder},
                  showSelectedIcon: false,
                  style: const ButtonStyle(visualDensity: VisualDensity.compact),
                  onSelectionChanged: (s) => setState(() => _byFolder = s.first),
                ),
              const Spacer(),
              _sortButton(
                _fileSortLabels[_fileSortOption]!,
                () => _showSortPicker(
                  title: 'Sort files',
                  current: _fileSortOption,
                  labels: _fileSortLabels,
                  onPick: (v) => _fileSortOption = v,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilesView({required double inset}) {
    final code = _selectedCourse!;
    Future<void> refresh() => _loadCourseFiles(code, refresh: true);
    final counts = _typeCounts;
    final canGroupByType = counts.length > 1;
    final byFolder = _byFolder || !canGroupByType;
    final files =
        _isLoadingFiles ? const <AcadFile>[] : _filteredFiles;

    Widget? message;
    if (_filesFailed) {
      message = _message(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load the files",
        body: 'Check your connection and try again.',
        action: FilledButton(onPressed: refresh, child: const Text('Try again')),
      );
    } else if (!_isLoadingFiles && _courseFiles.isEmpty) {
      message = _message(
        icon: Icons.folder_off_outlined,
        title: 'No files for $code yet',
        body:
            'If you have notes or past papers for this course, share your Google Drive folder. It shows up here once it has been checked.',
        action: FilledButton.tonalIcon(
          onPressed: _showSubmitDialog,
          icon: const Icon(Icons.add_link_rounded, size: 18),
          label: const Text('Share a drive'),
        ),
      );
    } else if (!_isLoadingFiles && files.isEmpty) {
      message = _message(
        icon: Icons.search_off_rounded,
        title: 'Nothing here matches',
        body:
            _searchQuery.isNotEmpty
                ? 'No ${_typeFilter?.label.toLowerCase() ?? 'file'} in $code mentions "$_searchQuery". Scanned pages can only be found by name.'
                : 'No files of this type.',
        action: TextButton(
          onPressed: () {
            _searchController.clear();
            setState(() {
              _searchQuery = '';
              _typeFilter = null;
            });
          },
          child: const Text('Show all files'),
        ),
      );
    }

    // Only rows that are visible get built: a course can hold thousands of
    // files, and building whole subtrees cost seconds on big courses.
    Widget panel(Widget sliver) => SliverPadding(
      padding: EdgeInsets.fromLTRB(inset, 5, inset, 5),
      sliver: DecoratedSliver(decoration: _panel(context), sliver: sliver),
    );

    return RefreshIndicator(
      onRefresh: refresh,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _buildCourseHeader(code, inset)),
          if (_isLoadingFiles)
            const SliverToBoxAdapter(
              child: SizedBox(
                height: 520,
                child: GenericListSkeleton(count: 8, itemHeight: 56),
              ),
            )
          else if (_courseFiles.isNotEmpty)
            SliverToBoxAdapter(
              child: _buildFileControls(
                counts: counts,
                canGroupByType: canGroupByType,
                byFolder: byFolder,
                inset: inset,
              ),
            ),
          if (message != null)
            SliverFillRemaining(hasScrollBody: false, child: message)
          else if (byFolder)
            for (final drive in _driveTrees(files)) panel(_buildDriveSliver(drive))
          else
            for (final (type, group) in _typeGroups(files))
              panel(_buildTypeSliver(type, group)),
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }

  /// Name words of your instructors for the open course (any of its codes).
  Set<String> get _myInstructorTokens {
    final entry = _courseEntryFor(_selectedCourse);
    final codes = entry == null ? [_selectedCourse ?? ''] : entry.codes;
    return acadNameTokens([for (final c in codes) ...?_myInstructors[c.toUpperCase()]]);
  }

  /// Each paper's solution in this course, worked out once per course load.
  Map<String, AcadFile> get _solutions {
    if (_solutionsMemo case (final k, final v) when identical(k, _courseFiles)) return v;
    final v = acadSolutionsFor(_courseFiles);
    _solutionsMemo = (_courseFiles, v);
    return v;
  }

  (Object, Map<String, AcadFile>)? _solutionsMemo;

  Widget _fileRow(
    AcadFile file, {
    bool showDrive = false,
    double indent = 0,
    VoidCallback? afterToggle,
  }) {
    final fileId = file.id;
    final solution = _solutions[fileId];
    return FileCard(
      file: file,
      indent: indent,
      showDrive: showDrive,
      onOpen: (type) => _openFile(file, type),
      onOpenSolution: solution == null ? null : () => _openFile(solution, 'download'),
      mentions:
          _searchQuery.isNotEmpty &&
                  !_showingBookmarks &&
                  _inside.contains(fileId) &&
                  !_nameHas(file, _searchQuery.toLowerCase())
              ? _searchQuery.trim()
              : null,
      onInfo: () => _showFileInfo(file),
      onReport: () => _reportFile(file),
      onEditTags: _isAdmin && fileId.isNotEmpty ? () => _editTags(file) : null,
      formatFileSize: _formatFileSize,
      isBookmarked: UserSettingsService().isAcadDriveBookmarked(fileId),
      onToggleBookmark:
          fileId.isEmpty
              ? null
              : () {
                _toggleBookmark(fileId);
                afterToggle?.call();
              },
    );
  }

  Widget _buildTypeSliver(
    AcadResourceType type,
    List<AcadFile> files,
  ) {
    final open = !_collapsedTypes.contains(type);
    final byExam = _byExam(type);
    // A sub-heading (String) before each group; none when there is only one.
    final groups = _subGroups(type, files);
    final rows = <Object>[
      for (final (label, group) in groups) ...[
        if (groups.length > 1) '$label  ${group.length}',
        ...group,
      ],
    ];
    return SliverList.builder(
      itemCount: 1 + (open ? rows.length : 0),
      itemBuilder: (context, i) {
        if (i > 0) {
          final row = rows[i - 1];
          if (row is String) return _subHeader(row);
          return _fileRow(row as AcadFile, showDrive: byExam || groups.length == 1);
        }
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final hue = driveTypeColor(type, context);
        return AppTappable(
          onTap: () => setState(() {
            if (!_collapsedTypes.remove(type)) _collapsedTypes.add(type);
          }),
          borderRadius: AppDesign.cardBorderRadius(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                Icon(driveTypeIcon(type), color: hue, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: type.label,
                          style: TextStyle(fontWeight: FontWeight.w700, color: hue),
                        ),
                        TextSpan(
                          text: '  ${files.length}',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    style: text.titleSmall,
                  ),
                ),
                if (kIsWeb)
                  IconButton(
                    onPressed: () {
                      final tree = FolderTree();
                      for (final f in files) {
                        final parts = f.path.split('/');
                        tree.addFile([
                          f.driveName ?? 'Drive',
                          ...parts.take(parts.length - 1),
                        ], f);
                      }
                      _downloadAsZip('$_selectedCourse ${type.label}', tree);
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    tooltip: 'Download all ${files.length} as a zip',
                    visualDensity: VisualDensity.compact,
                  ),
                Icon(
                  open ? Icons.expand_less : Icons.expand_more,
                  color: scheme.onSurfaceVariant,
                  size: 20,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// Papers split by exam; everything else by the drive it came from, since
  /// one senior's drive is one consistent set (one instructor, one year).
  static bool _byExam(AcadResourceType t) =>
      t == AcadResourceType.pyq || t == AcadResourceType.solutions;

  /// Groups in display order; files keep the sort order chosen above.
  static List<(String, List<AcadFile>)> _subGroups(
    AcadResourceType type,
    List<AcadFile> files,
  ) {
    final groups = <String, List<AcadFile>>{};
    for (final f in files) {
      final key = _byExam(type)
          ? acadExamLabel(f.exam) ?? 'Exam not marked'
          : f.driveName ?? 'Drive';
      groups.putIfAbsent(key, () => []).add(f);
    }
    const examOrder = ['Mid-sem', 'Compre', 'Quiz', 'Test', 'Exam not marked'];
    final keys = groups.keys.toList()
      ..sort(_byExam(type)
          ? (a, b) => examOrder.indexOf(a).compareTo(examOrder.indexOf(b))
          : (a, b) => groups[b]!.length.compareTo(groups[a]!.length));
    return [for (final k in keys) (k, groups[k]!)];
  }

  Widget _subHeader(String label) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: scheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildBookmarksView() {
    if (_isLoadingFiles) {
      return const GenericListSkeleton(count: 8, itemHeight: 56);
    }
    if (_bookmarkedFiles.isEmpty) {
      return _message(
        icon: Icons.bookmarks_outlined,
        title: 'Nothing saved yet',
        body:
            'Open a course and tap the bookmark next to any file to keep it here.',
        action: OutlinedButton(
          onPressed: _goBackToCourses,
          child: const Text('Browse courses'),
        ),
      );
    }

    final q = _searchQuery.toLowerCase();
    String codeOf(AcadFile f) =>
        f.courseCodes?.firstOrNull ?? '';
    final groups = <String, List<AcadFile>>{};
    for (final file in _bookmarkedFiles) {
      final code = codeOf(file);
      if (q.isNotEmpty &&
          !file.name.toLowerCase().contains(q) &&
          !code.toLowerCase().contains(q)) {
        continue;
      }
      groups.putIfAbsent(code, () => []).add(file);
    }
    if (groups.isEmpty) {
      return _message(
        icon: Icons.search_off_rounded,
        title: 'No saved file matches "$_searchQuery"',
        body: 'Search by file name or course code.',
        action: TextButton(
          onPressed: _clearResourceSearch,
          child: const Text('Clear search'),
        ),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final codes = groups.keys.toList()..sort();
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Saved files',
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        for (final code in codes)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 5, 16, 5),
            sliver: DecoratedSliver(
              decoration: _panel(context),
              sliver: SliverList.builder(
                itemCount: 1 + groups[code]!.length,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    final title = _courseEntryFor(code)?.name ?? '';
                    return ListTile(
                      dense: true,
                      title: Text(
                        code.isEmpty ? 'Other files' : code,
                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      subtitle: title.isEmpty ? null : Text(title),
                      trailing:
                          code.isEmpty
                              ? null
                              : TextButton(
                                onPressed: () => _loadCourseFiles(code),
                                child: const Text('Open course'),
                              ),
                      textColor: scheme.onSurface,
                    );
                  }
                  final file = groups[code]![i - 1];
                  return _fileRow(
                    file,
                    showDrive: true,
                    afterToggle: () => setState(
                      () => _bookmarkedFiles.removeWhere((f) => f.id == file.id),
                    ),
                  );
                },
              ),
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
      ],
    );
  }

  /// Drives biggest first, each with its folder tree and contributor.
  List<({String name, String? contributor, FolderTree tree})> _driveTrees(
    List<AcadFile> files,
  ) {
    if (_drivesMemo case (final k, final v) when identical(k, files)) return v;
    final trees = <String, FolderTree>{};
    final contributors = <String, String>{};
    for (final file in files) {
      final driveName = file.driveName ?? 'Unknown Drive';
      final contributor = file.contributor;
      if (contributor != null && contributor.isNotEmpty) {
        contributors.putIfAbsent(driveName, () => contributor);
      }
      final parts = file.path.split('/');
      final folderPath =
          parts.length > 1 ? parts.sublist(0, parts.length - 1) : ['General'];
      trees.putIfAbsent(driveName, FolderTree.new).addFile(folderPath, file);
    }
    final names = trees.keys.toList()
      ..sort((a, b) {
        final c = trees[b]!.totalFileCount.compareTo(trees[a]!.totalFileCount);
        return c != 0 ? c : naturalSort(a, b);
      });
    final result = [
      for (final name in names)
        (name: name, contributor: contributors[name], tree: trees[name]!),
    ];
    _drivesMemo = (files, result);
    return result;
  }

  (Object, List<({String name, String? contributor, FolderTree tree})>)?
  _drivesMemo;

  Widget _buildDriveSliver(
    ({String name, String? contributor, FolderTree tree}) drive,
  ) {
    final rows = <({int level, String? key, String? name, FolderTree? tree, AcadFile? file})>[];
    void addRows(FolderTree tree, String key, int level) {
      for (final name in tree.sortedFolderNames) {
        final sub = tree.subfolders[name]!;
        final subKey = '$key/$name';
        rows.add((level: level, key: subKey, name: name, tree: sub, file: null));
        if (_expandedFolders.contains(subKey)) addRows(sub, subKey, level + 1);
      }
      for (final file in tree.files) {
        rows.add((level: level, key: null, name: null, tree: null, file: file));
      }
    }

    final expanded = !_collapsedDrives.contains(drive.name);
    if (expanded) addRows(drive.tree, drive.name, 0);

    return SliverList.builder(
      itemCount: 1 + rows.length,
      itemBuilder: (context, i) {
        if (i == 0) return _buildDriveHeader(drive, expanded);
        final row = rows[i - 1];
        final file = row.file;
        if (file != null) return _fileRow(file, indent: row.level * 20.0);
        return _buildFolderRow(row.name!, row.key!, row.tree!, row.level);
      },
    );
  }

  Widget _buildDriveHeader(
    ({String name, String? contributor, FolderTree tree}) drive,
    bool expanded,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final total = drive.tree.totalFileCount;
    final driveLink = _selectedDriveLinks[drive.name];
    final contributor = drive.contributor;
    return AppTappable(
      onTap: () => setState(() {
        if (!_collapsedDrives.remove(drive.name)) {
          _collapsedDrives.add(drive.name);
        }
      }),
      borderRadius: AppDesign.cardBorderRadius(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            DriveDot(drive.name, size: 12),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    drive.name,
                    style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      '$total file${total == 1 ? '' : 's'}',
                      if (contributor != null && contributor.isNotEmpty)
                        'shared by $contributor',
                    ].join(' · '),
                    style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            if (driveLink != null)
              IconButton(
                onPressed: () => launchUrl(Uri.parse(driveLink)),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                tooltip: 'Open this drive in Google Drive',
                visualDensity: VisualDensity.compact,
              ),
            if (kIsWeb)
              IconButton(
                onPressed: () => _downloadAsZip(drive.name, drive.tree),
                icon: const Icon(Icons.download_rounded, size: 18),
                tooltip: 'Download all files as zip',
                visualDensity: VisualDensity.compact,
              ),
            Icon(
              expanded ? Icons.expand_less : Icons.expand_more,
              color: scheme.onSurfaceVariant,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderRow(String name, String key, FolderTree tree, int level) {
    final scheme = Theme.of(context).colorScheme;
    final expanded = _expandedFolders.contains(key);
    final muted = scheme.onSurfaceVariant;
    return AppTappable(
      borderRadius: AppDesign.cardBorderRadius(context),
      onTap: () => setState(() {
        if (!_expandedFolders.remove(key)) _expandedFolders.add(key);
      }),
      child: Container(
        padding: EdgeInsets.only(left: 14.0 + level * 20.0, right: 8, top: 9, bottom: 9),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .35)),
          ),
        ),
        child: Row(
          children: [
            Icon(
              expanded ? Icons.folder_open_rounded : Icons.folder_rounded,
              color: muted,
              size: 20,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                name,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Text(
              '${tree.totalFileCount} file${tree.totalFileCount == 1 ? '' : 's'}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: muted),
            ),
            if (kIsWeb)
              IconButton(
                onPressed: () => _downloadAsZip(name, tree),
                icon: const Icon(Icons.download_rounded, size: 16),
                tooltip: 'Download folder as zip',
                visualDensity: VisualDensity.compact,
                color: muted,
              ),
            const SizedBox(width: 4),
            Icon(expanded ? Icons.expand_less : Icons.expand_more, color: muted, size: 18),
          ],
        ),
      ),
    );
  }
}

/// "Fri 12 Dec".
String _shortDate(DateTime d) =>
    '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]} ${d.day} '
    '${_AcadDrivesScreenState._months[d.month - 1]}';

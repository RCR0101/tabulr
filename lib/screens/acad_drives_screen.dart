import 'dart:typed_data';
import '../services/ui/secure_logger.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../utils/web_utils.dart' as web_utils;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:archive/archive.dart' deferred as arch;
import '../services/data/acad_drives_service.dart';
import '../services/data/admin_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../services/data/auth_service.dart';
import '../utils/design_constants.dart';
import '../models/acad_resource_type.dart';
import '../widgets/acad_tag_editor.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../services/ui/tutorial_service.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_search_field.dart';
import '../services/data/courses_master_service.dart';
import '../utils/page_info_helper.dart';
import '../utils/download_failure.dart';
import '../widgets/common/course_picker_sheet.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/common/app_dropdown.dart';

enum CourseSortOption { nameAsc, nameDesc, fileCountAsc, fileCountDesc, pyqDesc }

/// Newest first goes by the term a paper was set in (undated files last); the
/// crawl date on a file means nothing to a student, so it is not offered.
enum FileSortOption { yearDesc, nameAsc, nameDesc, sizeDesc, sizeAsc }

int _naturalSort(String a, String b) {
  final regex = RegExp(r'(\d+|\D+)');
  final aParts =
      regex.allMatches(a.toLowerCase()).map((m) => m.group(0)!).toList();
  final bParts =
      regex.allMatches(b.toLowerCase()).map((m) => m.group(0)!).toList();

  final minLength =
      aParts.length < bParts.length ? aParts.length : bParts.length;

  for (int i = 0; i < minLength; i++) {
    final aPart = aParts[i];
    final bPart = bParts[i];

    final aNum = int.tryParse(aPart);
    final bNum = int.tryParse(bPart);

    if (aNum != null && bNum != null) {
      final comparison = aNum.compareTo(bNum);
      if (comparison != 0) return comparison;
    } else {
      final comparison = aPart.compareTo(bPart);
      if (comparison != 0) return comparison;
    }
  }

  return aParts.length.compareTo(bParts.length);
}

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
  List<Map<String, dynamic>> _courses = [];
  List<Map<String, dynamic>> _courseFiles = [];
  List<Map<String, dynamic>> _bookmarkedFiles = [];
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
        _courses = _parseCourseMaps(data);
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

  List<Map<String, dynamic>> _parseCourseMaps(
    List<Map<String, dynamic>> rawMaps,
  ) {
    final master = CoursesMasterService();
    return rawMaps.map((data) {
      final code = (data['code'] ?? '').toString();
      final title = code == _unsortedCode
          ? 'Files not matched to a course yet'
          : master.getTitle(code);
      return {
        'code': code,
        'name': title != code ? title : '',
        'fileCount': data['fileCount'] ?? 0,
        'driveCount': data['driveCount'] ?? 0,
        'pyq': data['pyq'],
        'aliases': [for (final a in (data['aliases'] as List?) ?? const []) a.toString()],
      };
    }).toList();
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

  /// A course's own code and the codes listed under it.
  static Iterable<String> _codesOf(Map<String, dynamic> course) => [
    (course['code'] ?? '').toString().trim().toUpperCase(),
    for (final a in (course['aliases'] as List?) ?? const []) a.toString().toUpperCase(),
  ];

  bool _isEnrolledCourse(Map<String, dynamic> course) =>
      _codesOf(course).any(_enrolledCourseCodes.contains);

  /// Every course in the current sort order, the student's own courses first.
  List<Map<String, dynamic>> get _sortedCourses {
    final key = (_courses, _courseSortOption, _enrolledCourseCodes);
    if (_sortedMemo case (final k, final v) when k == key) return v;
    final sorted = List.of(_courses);
    int byCode(Map a, Map b) => a['code'].toString().toLowerCase().compareTo(
      b['code'].toString().toLowerCase(),
    );
    int byCount(Map a, Map b) =>
        (a['fileCount'] as int).compareTo(b['fileCount'] as int);
    int pyqs(Map c) => c['pyq'] is List ? ((c['pyq'] as List).first as num).toInt() : 0;
    sorted.sort(switch (_courseSortOption) {
      CourseSortOption.nameAsc => byCode,
      CourseSortOption.nameDesc => (a, b) => byCode(b, a),
      CourseSortOption.fileCountAsc => byCount,
      CourseSortOption.fileCountDesc => (a, b) => byCount(b, a),
      CourseSortOption.pyqDesc => (a, b) => pyqs(b).compareTo(pyqs(a)),
    });
    bool unsorted(Map c) => c['code'] == _unsortedCode;
    final result = [
      ...sorted.where(_isEnrolledCourse),
      ...sorted.where((c) => !_isEnrolledCourse(c) && !unsorted(c)),
      ...sorted.where(unsorted),
    ];
    _sortedMemo = (key, result);
    return result;
  }

  (Object, List<Map<String, dynamic>>)? _sortedMemo;

  List<Map<String, dynamic>> get _filteredCourses {
    if (_searchQuery.isEmpty) return _sortedCourses;
    final query = _searchQuery.toLowerCase();
    return _sortedCourses.where((course) {
      return _codesOf(course).any((c) => c.toLowerCase().contains(query)) ||
          course['name'].toString().toLowerCase().contains(query);
    }).toList();
  }

  /// Files the search found by what they say, not their name.
  Set<String> _inside = const {};

  Future<void> _searchInside() async {
    final code = _selectedCourse;
    final query = _searchQuery;
    if (code == null || code == _unsortedCode || query.trim().length < 3) {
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

  static bool _nameHas(Map<String, dynamic> file, String query) =>
      (file['name'] ?? '').toString().toLowerCase().contains(query) ||
      (file['path'] ?? '').toString().toLowerCase().contains(query) ||
      (file['tags'] as List<dynamic>? ?? []).join(' ').toLowerCase().contains(query);

  List<Map<String, dynamic>> get _filteredFiles {
    final key = (_courseFiles, _searchQuery, _typeFilter, _fileSortOption, _mineOnly, _inside);
    final mine = _mineOnly ? _myInstructorTokens : const <String>{};
    if (_filesMemo case (final k, final v) when k == key) return v;
    final query = _searchQuery.toLowerCase();
    final filtered = _courseFiles.where((file) {
      if (_typeFilter != null &&
          AcadResourceType.fromKey(file['resource_type'] as String?) !=
              _typeFilter) {
        return false;
      }
      if (_mineOnly && !acadMentions(file, mine)) return false;
      if (query.isEmpty) return true;
      return _nameHas(file, query) || _inside.contains(file['id']);
    }).toList();

    // Keys computed once per file, not once per comparison. Name breaks ties.
    final names = {
      for (final f in filtered) f: (f['name'] ?? '').toString().toLowerCase(),
    };
    final keys = {
      for (final f in filtered)
        f: switch (_fileSortOption) {
          FileSortOption.yearDesc => -acadTermKey(f),
          FileSortOption.nameAsc || FileSortOption.nameDesc => 0,
          FileSortOption.sizeAsc => (f['size'] as num?) ?? 0,
          FileSortOption.sizeDesc => -((f['size'] as num?) ?? 0),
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

  (Object, List<Map<String, dynamic>>)? _filesMemo;

  void _openFile(Map<String, dynamic> file, String type) async {
    if (kIsWeb) {
      String? url;
      if (type == 'drive') {
        url = file['folderMetadata']?['drive_link'];
      } else if (type == 'download') {
        url = file['url'];
      }

      if (url != null) {
        web_utils.openUrl(url);
      } else {
        ToastService.showError('File URL not available');
      }
    }
  }

  bool _isDownloading = false;
  bool _downloadCancelled = false;

  /// The files a zip download left out, each with a plain reason and, where
  /// there is a link, a button to open that one file directly.
  void _showDownloadFailures(List<({String path, String? url, String reason})> failures) {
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
    final tree = _FolderTree();
    for (final f in pack) {
      tree.addFile([acadTermLabel(f) ?? 'Year not known'], f);
    }
    await _downloadAsZip('$code $label papers', tree);
  }

  Future<void> _downloadAsZip(String zipName, _FolderTree folderTree) async {
    if (!kIsWeb) {
      ToastService.showError('Mass download is only available on web');
      return;
    }
    if (_isDownloading) return;

    final allFiles = folderTree.collectAllFiles();
    // Every file that doesn't make it into the zip, with why, so the student
    // can see exactly what is missing instead of just a count.
    final failures = <({String path, String? url, String reason})>[];
    final downloadable = <({String path, Map<String, dynamic> file})>[];
    for (final f in allFiles) {
      final url = f.file['url']?.toString().trim() ?? '';
      final uri = Uri.tryParse(url);
      if (url.isEmpty || url == 'NA' || uri == null) {
        failures.add((path: f.path, url: null, reason: downloadFailureReason()));
      } else if (uri.scheme != 'https') {
        failures.add((path: f.path, url: url, reason: downloadFailureReason(insecure: true)));
      } else {
        downloadable.add(f);
      }
    }

    if (downloadable.isEmpty) {
      ToastService.showError('None of these files can be downloaded',
          actionLabel: 'See why', onAction: () => _showDownloadFailures(failures));
      return;
    }

    _isDownloading = true;
    _downloadCancelled = false;
    final total = downloadable.length;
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
                    _downloadCancelled = true;
                    Navigator.of(ctx).pop();
                  },
                ),
              ],
            ),
          ),
    );

    try {
      await arch.loadLibrary();
      final archive = arch.Archive();
      int fetched = 0;
      int failed = 0;
      var daySpent = false;

      for (final entry in downloadable) {
        if (_downloadCancelled) break;
        final url = entry.file['url'].toString().trim();
        if (daySpent) {
          // Every further request would be refused, and refusals count too.
          failed++;
          failures.add((path: entry.path, url: url,
              reason: downloadFailureReason(status: 429, daily: true)));
          continue;
        }
        try {
          final response = await http.get(Uri.parse(url)).timeout(const Duration(minutes: 2));
          if (_downloadCancelled) break;
          if (response.statusCode == 200) {
            archive.addFile(
              arch.ArchiveFile(
                entry.path,
                response.bodyBytes.length,
                response.bodyBytes,
              ),
            );
            fetched++;
          } else {
            failed++;
            daySpent = response.headers['x-limit'] == 'day';
            failures.add((path: entry.path, url: url,
                reason: downloadFailureReason(status: response.statusCode, daily: daySpent)));
          }
        } catch (e) {
          failed++;
          failures.add((path: entry.path, url: url, reason: downloadFailureReason(error: e)));
        }
        progressValue.value = (fetched + failed) / total;
        progressNotifier.value =
            'Downloading ${fetched + failed}/$total files…';
      }

      if (_downloadCancelled) {
        _isDownloading = false;
        _downloadCancelled = false;
        ToastService.showInfo('Download cancelled');
        return;
      }

      if (fetched == 0) {
        if (mounted) Navigator.of(context).pop();
        ToastService.showError('None of the ${failures.length} files could be downloaded',
            actionLabel: 'See why', onAction: () => _showDownloadFailures(failures));
        return;
      }

      progressNotifier.value = 'Creating zip…';
      progressValue.value = 0;

      await Future.delayed(const Duration(milliseconds: 50));

      final zipBytes = arch.ZipEncoder().encode(archive);
      if (mounted) Navigator.of(context).pop();

      if (zipBytes == null) {
        ToastService.showError('Couldn\'t create zip file');
        return;
      }

      final sanitized = zipName.replaceAll(RegExp(r'[^\w\s\-.]'), '_');
      web_utils.downloadBlob(Uint8List.fromList(zipBytes), '$sanitized.zip');

      if (failures.isEmpty) {
        ToastService.showSuccess('Downloaded $fetched files');
      } else {
        ToastService.showWarning(
            'Downloaded $fetched files; ${failures.length} are missing from the zip',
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

  Future<void> _showFileInfo(Map<String, dynamic> file) async {
    return AppDialog.adaptive(
      context: context,
      title: file['name'] ?? 'Unknown File',
      icon: Icons.info_outline,
      content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _InfoRow('Size', _formatFileSize(file['size'] ?? 0)),
            _InfoRow('Uploaded', _formatDate(file['uploadedAt'])),

            if (file['contributor'] != null)
              _InfoRow('Contributor', file['contributor']),

            if (file['driveName'] != null) _InfoRow('Drive', file['driveName']),

            if (file['course_codes'] != null &&
                (file['course_codes'] as List).isNotEmpty)
              _InfoRow(
                'Course',
                (file['course_codes'] as List).first.toString(),
              ),

            if (file['tags'] != null && (file['tags'] as List).isNotEmpty) ...[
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
                    (file['tags'] as List<dynamic>)
                        .map(
                          (tag) => Chip(
                            label: Text(
                              tag.toString(),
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
  Future<void> _reportFile(Map<String, dynamic> file) async {
    if (!AuthService().isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to report a file.');
      return;
    }
    var reason = 'wrong_course';
    final note = TextEditingController();
    final send = await AppDialog.adaptive<bool>(
      context: context,
      title: 'Report a problem',
      subtitle: (file['name'] ?? '').toString(),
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
        'fileId': (file['id'] ?? '').toString(),
        'fileName': (file['name'] ?? '').toString(),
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
  Future<void> _editTags(Map<String, dynamic> file) async {
    final fileId = (file['id'] ?? '').toString();
    final tags = await showAcadTagEditor(context, file, course: _selectedCourse);
    if (tags == null || !mounted) return;
    try {
      await _drivesService.saveFileTags(fileId, tags);
      if (!mounted) return;
      setState(() {
        AcadDrivesService.applyTags(file, tags);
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

  static IconData _getFileIconData(String mimeType) {
    final mt = mimeType.toLowerCase();
    if (mt.contains('pdf')) return Icons.picture_as_pdf_rounded;
    if (mt.contains('image')) return Icons.image_rounded;
    if (mt.contains('video')) return Icons.videocam_rounded;
    if (mt.contains('audio')) return Icons.audiotrack_rounded;
    if (mt.contains('spreadsheet') ||
        mt.contains('excel') ||
        mt.contains('csv')) {
      return Icons.table_chart_rounded;
    }
    if (mt.contains('presentation') || mt.contains('powerpoint')) {
      return Icons.slideshow_rounded;
    }
    if (mt.contains('document') ||
        mt.contains('word') ||
        mt.contains('msword')) {
      return Icons.article_rounded;
    }
    if (mt.contains('zip') || mt.contains('rar') || mt.contains('compressed')) {
      return Icons.folder_zip_rounded;
    }
    if (mt.contains('text')) return Icons.description_rounded;
    return Icons.insert_drive_file_rounded;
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

  String _formatDate(dynamic value) {
    final date =
        value is Timestamp ? value.toDate() : DateTime.tryParse('${value ?? ''}');
    if (date == null) return 'Unknown';
    return '${date.day} ${_months[date.month - 1]} ${date.year}';
  }

  Map<String, dynamic>? _courseEntryFor(String? code) {
    if (code == null) return null;
    final c = code.toUpperCase();
    for (final course in _courses) {
      if (_codesOf(course).contains(c)) return course;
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
    final papers = _pyqLabel(_courseEntryFor(e.code)?['pyq']) ?? 'No past papers yet';
    final hue = _typeColor(AcadResourceType.pyq, context);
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
              if (kIsWeb && _pyqLabel(_courseEntryFor(e.code)?['pyq']) != null)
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
    Map<String, dynamic> course, {
    bool compact = false,
    int? titleLines,
  }) {
    final code = (course['code'] ?? '').toString();
    final starredCodes = UserSettingsService().starredCourses;
    return _CourseRow(
      course: course,
      compact: compact,
      titleLines: titleLines,
      selected: code == _selectedCourse,
      starred: starredCodes.contains(code),
      onTap: () => _loadCourseFiles(code),
      onToggleStar:
          compact || code == _unsortedCode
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
        searching ? const <Map<String, dynamic>>[] : courses.where(_isEnrolledCourse).toList();
    final starred =
        searching
            ? const <Map<String, dynamic>>[]
            : courses
                .where((c) => !_isEnrolledCourse(c) && starredCodes.contains(c['code']))
                .toList();
    final rest =
        searching
            ? courses
            : courses
                .where((c) => !_isEnrolledCourse(c) && !starredCodes.contains(c['code']))
                .toList();

    Widget section(List<Map<String, dynamic>> items) => SliverPadding(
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
      final type = AcadResourceType.fromKey(file['resource_type'] as String?);
      counts[type] = (counts[type] ?? 0) + 1;
    }
    return counts;
  }

  /// The filtered files split by type, in the enum's order (past papers first).
  List<(AcadResourceType, List<Map<String, dynamic>>)> _typeGroups(
    List<Map<String, dynamic>> files,
  ) {
    if (_typeMemo case (final k, final v) when identical(k, files)) return v;
    final groups = <AcadResourceType, List<Map<String, dynamic>>>{};
    for (final f in files) {
      groups
          .putIfAbsent(
            AcadResourceType.fromKey(f['resource_type'] as String?),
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

  (Object, List<(AcadResourceType, List<Map<String, dynamic>>)>)? _typeMemo;

  /// What's missing from a course's past papers, worded as a request, or null.
  String? _papersWanted(String code) {
    final pyq = _courseEntryFor(code)?['pyq'];
    if (pyq is! List || pyq.isEmpty || pyq[0] == 0) return 'No past papers here yet.';
    if (pyq.length < 3 || pyq[2] is! num) return null;
    final now = (AcadDrivesScreen.clockForTest?.call() ?? DateTime.now()).year;
    final last = (pyq[2] as num).toInt();
    return now - last >= 3 ? 'Newest past paper is from $last.' : null;
  }

  Widget _buildCourseHeader(String code, double inset) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final mobile = ResponsiveService.isMobile(context);
    final unsorted = code == _unsortedCode;
    final title = (_courseEntryFor(code)?['name'] ?? '').toString();
    final starred = UserSettingsService().starredCourses.contains(code);
    final files = _courseFiles.length;
    final drives = _courseFiles.map((f) => f['driveName']).toSet().length;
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
                          Text(ask, style: text.bodySmall?.copyWith(color: _typeColor(AcadResourceType.pyq, context), fontWeight: FontWeight.w600)),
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
                  : Icon(_typeIcon(t), size: 16, color: _typeColor(t, context)),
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
        _isLoadingFiles ? const <Map<String, dynamic>>[] : _filteredFiles;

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
    final codes = entry == null ? [_selectedCourse ?? ''] : _codesOf(entry);
    return acadNameTokens([for (final c in codes) ...?_myInstructors[c.toUpperCase()]]);
  }

  /// Each paper's solution in this course, worked out once per course load.
  Map<String, Map<String, dynamic>> get _solutions {
    if (_solutionsMemo case (final k, final v) when identical(k, _courseFiles)) return v;
    final v = acadSolutionsFor(_courseFiles);
    _solutionsMemo = (_courseFiles, v);
    return v;
  }

  (Object, Map<String, Map<String, dynamic>>)? _solutionsMemo;

  Widget _fileRow(
    Map<String, dynamic> file, {
    bool showDrive = false,
    double indent = 0,
    VoidCallback? afterToggle,
  }) {
    final fileId = file['id'] as String? ?? '';
    final solution = _solutions[fileId];
    return _FileCard(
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
    List<Map<String, dynamic>> files,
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
          return _fileRow(row as Map<String, dynamic>, showDrive: byExam || groups.length == 1);
        }
        final scheme = Theme.of(context).colorScheme;
        final text = Theme.of(context).textTheme;
        final hue = _typeColor(type, context);
        return AppTappable(
          onTap: () => setState(() {
            if (!_collapsedTypes.remove(type)) _collapsedTypes.add(type);
          }),
          borderRadius: AppDesign.cardBorderRadius(context),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
            child: Row(
              children: [
                Icon(_typeIcon(type), color: hue, size: 20),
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
                      final tree = _FolderTree();
                      for (final f in files) {
                        final parts = (f['path'] as String? ?? '').split('/');
                        tree.addFile([
                          (f['driveName'] ?? 'Drive').toString(),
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
  static List<(String, List<Map<String, dynamic>>)> _subGroups(
    AcadResourceType type,
    List<Map<String, dynamic>> files,
  ) {
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final f in files) {
      final key = _byExam(type)
          ? acadExamLabel(f['exam'] as String?) ?? 'Exam not marked'
          : (f['driveName'] ?? 'Drive').toString();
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
    String codeOf(Map<String, dynamic> f) =>
        ((f['course_codes'] as List?)?.firstOrNull ?? '').toString();
    final groups = <String, List<Map<String, dynamic>>>{};
    for (final file in _bookmarkedFiles) {
      final code = codeOf(file);
      if (q.isNotEmpty &&
          !(file['name'] ?? '').toString().toLowerCase().contains(q) &&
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
                    final title = (_courseEntryFor(code)?['name'] ?? '').toString();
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
                      () => _bookmarkedFiles.removeWhere((f) => f['id'] == file['id']),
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
  List<({String name, String? contributor, _FolderTree tree})> _driveTrees(
    List<Map<String, dynamic>> files,
  ) {
    if (_drivesMemo case (final k, final v) when identical(k, files)) return v;
    final trees = <String, _FolderTree>{};
    final contributors = <String, String>{};
    for (final file in files) {
      final driveName = file['driveName'] as String? ?? 'Unknown Drive';
      final contributor = file['contributor'] as String?;
      if (contributor != null && contributor.isNotEmpty) {
        contributors.putIfAbsent(driveName, () => contributor);
      }
      final parts = (file['path'] as String? ?? '').split('/');
      final folderPath =
          parts.length > 1 ? parts.sublist(0, parts.length - 1) : ['General'];
      trees.putIfAbsent(driveName, _FolderTree.new).addFile(folderPath, file);
    }
    final names = trees.keys.toList()
      ..sort((a, b) {
        final c = trees[b]!.totalFileCount.compareTo(trees[a]!.totalFileCount);
        return c != 0 ? c : _naturalSort(a, b);
      });
    final result = [
      for (final name in names)
        (name: name, contributor: contributors[name], tree: trees[name]!),
    ];
    _drivesMemo = (files, result);
    return result;
  }

  (Object, List<({String name, String? contributor, _FolderTree tree})>)?
  _drivesMemo;

  Widget _buildDriveSliver(
    ({String name, String? contributor, _FolderTree tree}) drive,
  ) {
    final rows = <({int level, String? key, String? name, _FolderTree? tree, Map<String, dynamic>? file})>[];
    void addRows(_FolderTree tree, String key, int level) {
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
    ({String name, String? contributor, _FolderTree tree}) drive,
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
            _DriveDot(drive.name, size: 12),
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

  Widget _buildFolderRow(String name, String key, _FolderTree tree, int level) {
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

/// "21 past papers · 2016–2024" from the index's `[count, firstYear?, lastYear?]`.
/// "Fri 12 Dec".
String _shortDate(DateTime d) =>
    '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]} ${d.day} '
    '${_AcadDrivesScreenState._months[d.month - 1]}';

String? _pyqLabel(Object? pyq) {
  if (pyq is! List || pyq.isEmpty || pyq[0] is! num) return null;
  final n = pyq[0] as num;
  final label = '$n past paper${n == 1 ? '' : 's'}';
  if (pyq.length < 3) return label;
  return '$label · ${pyq[1] == pyq[2] ? '${pyq[1]}' : '${pyq[1]}–${pyq[2]}'}';
}

/// The index lists files no course matched under this code.
const _unsortedCode = 'unclassified';

/// A hue per resource type, shown with the type's name: never colour alone.
Color _typeColor(AcadResourceType type, BuildContext context) {
  if (type == AcadResourceType.other) {
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }
  final hue = switch (type) {
    AcadResourceType.pyq => 16.0,
    AcadResourceType.solutions => 140.0,
    AcadResourceType.lectures => 212.0,
    AcadResourceType.notes => 275.0,
    AcadResourceType.assignments => 178.0,
    AcadResourceType.books => 330.0,
    AcadResourceType.handout => 42.0,
    AcadResourceType.other => 0.0,
  };
  return _hueColor(hue, context);
}

IconData _typeIcon(AcadResourceType type) => switch (type) {
  AcadResourceType.pyq => Icons.history_edu_rounded,
  AcadResourceType.solutions => Icons.fact_check_outlined,
  AcadResourceType.lectures => Icons.slideshow_rounded,
  AcadResourceType.notes => Icons.edit_note_rounded,
  AcadResourceType.assignments => Icons.science_outlined,
  AcadResourceType.books => Icons.menu_book_rounded,
  AcadResourceType.handout => Icons.description_outlined,
  AcadResourceType.other => Icons.insert_drive_file_outlined,
};

Color _hueColor(double hue, BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(1, hue, dark ? .7 : .62, dark ? .72 : .40).toColor();
}

/// A drive's colour, stable across visits, always shown beside its name.
class _DriveDot extends StatelessWidget {
  const _DriveDot(this.name, {this.size = 8});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hash = name.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x7fffffff);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: _hueColor((hash % 12) * 30.0, context),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _CourseRow extends StatelessWidget {
  const _CourseRow({
    required this.course,
    required this.onTap,
    this.compact = false,
    this.titleLines,
    this.selected = false,
    this.starred = false,
    this.onToggleStar,
  });

  final Map<String, dynamic> course;
  final VoidCallback onTap;
  final bool compact;
  final int? titleLines;
  final bool selected;
  final bool starred;
  final VoidCallback? onToggleStar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final code = (course['code'] ?? '').toString();
    final unsorted = code == _unsortedCode;
    final title = (course['name'] ?? '').toString();
    final files = course['fileCount'] ?? 0;
    final drives = course['driveCount'] ?? 0;
    final filesLabel = '$files file${files == 1 ? '' : 's'}';
    final drivesLabel = '$drives drive${drives == 1 ? '' : 's'}';
    final pyq = _pyqLabel(course['pyq']);
    final aliases = [for (final a in (course['aliases'] as List?) ?? const []) a.toString()];
    final ink = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    final muted = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;

    return Material(
      color:
          selected
              ? scheme.secondaryContainer
              : compact
              ? Colors.transparent
              : scheme.surfaceContainerLow,
      borderRadius: AppDesign.cardBorderRadius(context),
      child: InkWell(
        borderRadius: AppDesign.cardBorderRadius(context),
        onTap: onTap,
        child: Padding(
          padding:
              compact
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                  : EdgeInsets.fromLTRB(14, 10, onToggleStar == null ? 14 : 2, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: unsorted ? 'Unsorted files' : code),
                        if (aliases.isNotEmpty)
                          TextSpan(
                            text: '  also ${aliases.join(', ')}',
                            style: text.labelSmall?.copyWith(color: muted, fontWeight: FontWeight.w500),
                          ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (title.isNotEmpty)
                      Text(
                        title,
                        style: text.bodySmall?.copyWith(color: muted),
                        maxLines: titleLines,
                        overflow: titleLines == null ? null : TextOverflow.ellipsis,
                      ),
                    if (compact)
                      Text(
                        '$filesLabel · $drivesLabel',
                        style: text.labelSmall?.copyWith(color: muted),
                      ),
                    if (pyq != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          pyq,
                          style: text.labelMedium?.copyWith(
                            color: selected ? ink : _typeColor(AcadResourceType.pyq, context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      filesLabel,
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    Text(drivesLabel, style: text.labelSmall?.copyWith(color: muted)),
                  ],
                ),
              ],
              if (onToggleStar != null)
                IconButton(
                  onPressed: onToggleStar,
                  icon: Icon(
                    starred ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 22,
                  ),
                  color: starred ? scheme.tertiary : scheme.onSurfaceVariant,
                  tooltip: starred ? 'Remove star' : 'Star: keep at the top',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileCard extends StatelessWidget {
  const _FileCard({
    required this.file,
    required this.onOpen,
    required this.onInfo,
    required this.formatFileSize,
    this.indent = 0,
    this.showDrive = false,
    this.isBookmarked = false,
    this.onToggleBookmark,
    this.onOpenSolution,
    this.onReport,
    this.onEditTags,
    this.mentions,
  });

  /// The search this file answers inside, when its name doesn't show it.
  final String? mentions;

  /// Opens the tag editor; admins only.
  final VoidCallback? onEditTags;

  /// Opens the report dialog for this file.
  final VoidCallback? onReport;

  final Map<String, dynamic> file;
  /// Opens this paper's solution, when the same exam and term has one.
  final VoidCallback? onOpenSolution;
  final void Function(String) onOpen;
  final VoidCallback onInfo;
  final String Function(int) formatFileSize;
  final double indent;
  final bool showDrive;
  final bool isBookmarked;
  final VoidCallback? onToggleBookmark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hasDriveLink =
        file['folderMetadata']?['drive_link'] != null &&
        file['folderMetadata']?['drive_link'] != 'NA';
    final hasDownloadUrl =
        file['url'] != null &&
        file['url'] != 'NA' &&
        file['url'].toString().trim().isNotEmpty;
    final primaryAction =
        hasDownloadUrl
            ? 'download'
            : hasDriveLink
            ? 'drive'
            : null;
    final type = AcadResourceType.fromKey(file['resource_type'] as String?);
    final tint = _typeColor(type, context);
    final exam = [acadExamLabel(file['exam'] as String?), acadTermLabel(file)]
        .whereType<Object>()
        .join(' ');
    final drive = file['driveName'] as String?;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return AppTappable(
      borderRadius: AppDesign.cardBorderRadius(context),
      onTap: primaryAction == null ? onInfo : () => onOpen(primaryAction),
      child: Container(
        padding: EdgeInsets.fromLTRB(14 + indent, 8, 2, 8),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .35)),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .13),
                borderRadius: AppDesign.innerBorderRadius(context),
              ),
              child: Icon(
                _AcadDrivesScreenState._getFileIconData(
                  (file['mimeType'] ?? '').toString(),
                ),
                size: 18,
                color: tint,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    (file['name'] ?? 'Unknown file').toString(),
                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (exam.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: AppDesign.chipBorderRadius(context),
                          ),
                          child: Text(
                            exam,
                            style: text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      Text(formatFileSize(file['size'] ?? 0), style: muted),
                      if (mentions != null)
                        Text(
                          'Mentions "$mentions"',
                          style: text.bodySmall?.copyWith(color: scheme.primary),
                        ),
                      if (onOpenSolution != null)
                        InkWell(
                          onTap: onOpenSolution,
                          borderRadius: AppDesign.chipBorderRadius(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.task_alt_rounded, size: 14, color: _typeColor(AcadResourceType.solutions, context)),
                                const SizedBox(width: 3),
                                Text(
                                  'Solution',
                                  style: text.labelSmall?.copyWith(
                                    color: _typeColor(AcadResourceType.solutions, context),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (showDrive && drive != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: _DriveDot(drive),
                            ),
                            const SizedBox(width: 5),
                            Flexible(child: Text(drive, style: muted)),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onToggleBookmark != null)
              IconButton(
                onPressed: onToggleBookmark,
                icon: Icon(
                  isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  size: 20,
                ),
                tooltip: isBookmarked ? 'Remove from saved' : 'Save for later',
                color: isBookmarked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_vert_rounded, size: 20, color: scheme.onSurfaceVariant),
              onSelected: (value) => switch (value) {
                'info' => onInfo(),
                'report' => onReport?.call(),
                'tags' => onEditTags?.call(),
                _ => onOpen(value),
              },
              itemBuilder:
                  (context) => [
                    if (hasDownloadUrl)
                      const PopupMenuItem(
                        value: 'download',
                        child: ListTile(
                          leading: Icon(Icons.download_rounded),
                          title: Text('Open / download'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    if (hasDriveLink)
                      const PopupMenuItem(
                        value: 'drive',
                        child: ListTile(
                          leading: Icon(Icons.open_in_new_rounded),
                          title: Text('Open in Google Drive'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'info',
                      child: ListTile(
                        leading: Icon(Icons.info_outline_rounded),
                        title: Text('File details'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (onEditTags != null)
                      const PopupMenuItem(
                        value: 'tags',
                        child: ListTile(
                          leading: Icon(Icons.sell_outlined),
                          title: Text('Edit tags'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    if (onReport != null)
                      const PopupMenuItem(
                        value: 'report',
                        child: ListTile(
                          leading: Icon(Icons.flag_outlined),
                          title: Text('Report a problem'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                  ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FolderTree {
  final Map<String, _FolderTree> subfolders = {};
  final List<Map<String, dynamic>> files = [];

  void addFile(List<String> folderPath, Map<String, dynamic> file) {
    if (folderPath.isEmpty) {
      files.add(file);
    } else {
      subfolders
          .putIfAbsent(folderPath.first, _FolderTree.new)
          .addFile(folderPath.sublist(1), file);
    }
  }

  // Read on every build of a visible row; the tree is immutable once built.
  late final int totalFileCount = files.length +
      subfolders.values.fold(0, (n, f) => n + f.totalFileCount);
  late final List<String> sortedFolderNames =
      subfolders.keys.toList()..sort(_naturalSort);

  List<({String path, Map<String, dynamic> file})> collectAllFiles([
    String prefix = '',
  ]) {
    final result = <({String path, Map<String, dynamic> file})>[];
    // A zip keeps one file per path, and drives share names like "Midsem.pdf".
    final used = <String>{};
    for (final file in files) {
      final full = (file['name'] ?? 'unknown').toString();
      final dot = full.lastIndexOf('.');
      final at = dot > 0 ? dot : full.length;
      var name = full;
      for (var n = 2; !used.add(name.toLowerCase()); n++) {
        name = '${full.substring(0, at)} ($n)${full.substring(at)}';
      }
      result.add((path: prefix.isEmpty ? name : '$prefix/$name', file: file));
    }
    for (final entry in subfolders.entries) {
      final subPrefix = prefix.isEmpty ? entry.key : '$prefix/${entry.key}';
      result.addAll(entry.value.collectAllFiles(subPrefix));
    }
    return result;
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

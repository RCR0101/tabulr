import '../services/data/student_features.dart';
import '../widgets/common/app_button_styles.dart';
import '../widgets/common/app_sort_button.dart';
import '../widgets/common/section_header.dart';
import '../services/ui/secure_logger.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../utils/web_utils.dart' as web_utils;
import '../services/data/acad_drives_service.dart';
import '../services/data/drive_zip.dart';
import '../services/data/admin_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/data/auth_service.dart';
import '../utils/design_constants.dart';
import '../models/acad_file.dart';
import '../models/acad_file_groups.dart';
import '../models/acad_resource_type.dart';
import '../widgets/acad_tag_editor.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/tutorial_service.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_dropdown.dart';
import '../models/acad_drive_search.dart';
import '../widgets/common/app_search_field.dart';
import '../services/data/courses_master_service.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/acad_drives/folder_tree.dart';
import '../widgets/acad_drives/file_card.dart';
import '../widgets/acad_drives/course_row.dart';
import '../widgets/acad_drives/department_grid.dart';
import '../widgets/acad_drives/exam_papers_row.dart';
import '../widgets/acad_drives/drive_message.dart';
import '../widgets/acad_drives/drive_style.dart';
import '../widgets/acad_drives/submit_drive_dialog.dart';
import '../widgets/acad_drives/drive_download.dart';
import '../widgets/acad_drives/file_info_dialog.dart';
import '../widgets/acad_drives/report_file_dialog.dart';

part 'acad_drives_browser.dart';

class AcadDrivesScreen extends StatefulWidget {
  const AcadDrivesScreen({super.key, this.initialCourse, this.initialPapers = false});

  final bool initialPapers;

  /// Opens straight on this course's files, for links from other screens.
  final String? initialCourse;

  /// Stands in for the courses on the student's timetables in tests.
  @visibleForTesting
  static Set<String>? enrolledCodesForTest;

  /// A course another page asked to show (see AppShell.openAcadDrives).
  static final requestedCourse = ValueNotifier<({String code, bool papers})?>(null);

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

class _AcadDrivesScreenState extends State<AcadDrivesScreen> with WatchStudentFeatures {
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

  /// File groups showing every file, not just the first few.
  final Set<String> _openGroups = {};

  /// The department being browsed on the course list, or null.
  String? _department;
  bool _byFolder = false;
  bool _coursesFailed = false;
  bool _filesFailed = false;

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

  @override
  void initState() {
    super.initState();
    _onReturn = AppLifecycleListener(
      onResume: () {
        if (_courseFiles.isNotEmpty || _bookmarkedFiles.isNotEmpty) {
          _drivesService.ensureFileToken();
        }
      },
    );
    _loadEnrolledCourses();
    AcadDrivesScreen.requestedCourse.addListener(_onRequestedCourse);
    final initial = widget.initialCourse?.trim().toUpperCase();
    if (initial != null && initial.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _fileRequestId != 0) return;
        _loadCourseFiles(initial, papers: widget.initialPapers);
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
        if (StudentFeature.driveSubmissions.enabled) CommandPaletteEntry(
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

  /// Renews an old link token when the tab is opened again, so the next file
  /// opens at once.
  late final AppLifecycleListener _onReturn;

  @override
  void dispose() {
    _onReturn.dispose();
    CommandPaletteActions.unregister(DrawerScreen.acadDrives);
    _searchController.dispose();
    _driveLinkController.dispose();
    _titleController.dispose();
    _contributorController.dispose();
    AcadDrivesScreen.requestedCourse.removeListener(_onRequestedCourse);
    super.dispose();
  }

  void _onRequestedCourse() {
    final request = AcadDrivesScreen.requestedCourse.value;
    if (request != null && mounted) {
      _loadCourseFiles(request.code, papers: request.papers);
    }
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

  Future<void> _loadCourseFiles(String courseCode, {bool refresh = false, bool papers = false}) async {
    final requestId = ++_fileRequestId;
    setState(() {
      _isLoadingFiles = true;
      _selectedCourse = courseCode;
      _showingBookmarks = false;
      _filesFailed = false;
      _selectedDriveLinks = {};
      _courseFiles = [];
      if (!refresh) _typeFilter = papers ? AcadResourceType.pyq : null;
      _mineOnly = false;
      _byFolder = false;
      _collapsedDrives.clear();
      _expandedFolders.clear();
      _openGroups.clear();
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
      if (_selectedCourse == null && !_showingBookmarks) _department = null;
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
    final result = sortAcadCourses(_courses, _courseSortOption, _enrolledCourseCodes);
    _sortedMemo = (key, result);
    return result;
  }

  (Object, List<AcadCourse>)? _sortedMemo;

  List<AcadCourse> get _filteredCourses {
    return filterAcadCourses(_sortedCourses, _searchQuery);
  }

  /// Files the search found by what they say, not their name.
  (String, String, Set<String>)? _matches;
  Set<String> get _inside => switch (_matches) {
    (final code, final query, final ids)
        when StudentFeature.files.enabled && code == _selectedCourse && query == _searchQuery => ids,
    _ => const <String>{},
  };

  Future<void> _searchInside() async {
    if (!StudentFeature.files.enabled) return;
    final code = _selectedCourse;
    final query = _searchQuery;
    if (code == null || code == unsortedCourseCode || query.trim().length < 3) {
      return;
    }
    try {
      final words = await _drivesService.fetchCourseWords(code);
      // They typed on, or moved to another course.
      if (!mounted || code != _selectedCourse || query != _searchQuery) return;
      setState(() => _matches = (code, query, words.search(query)));
    } catch (e) {
      SecureLogger.warning('ACAD_DRIVES', 'Search inside files failed', {'error': e.toString()});
    }
  }

  List<AcadFile> get _filteredFiles {
    final key = (
      _courseFiles, _searchQuery, _typeFilter, _fileSortOption, _inside,
      ifMine: _mineOnly ? (_myInstructors, _selectedCourse, _courses) : null,
    );
    if (_filesMemo case (final k, final v) when k == key) return v;
    final filtered = filterAcadFiles(
      _courseFiles,
      search: _searchQuery,
      order: _fileSortOption,
      type: _typeFilter,
      instructorTokens: _mineOnly ? _myInstructorTokens : null,
      inside: _inside,
    );
    _filesMemo = (key, filtered);
    return filtered;
  }

  (Object, List<AcadFile>)? _filesMemo;

  Future<void> _openFile(AcadFile file, String type) async {
    if (kIsWeb && StudentFeature.files.enabled) {
      final url = type == 'drive' ? file.driveLink : file.url;
      if (url != null) {
        // Awaited only when it has to be: some browsers block a tab that opens
        // long after the tap.
        if (type != 'drive' && !AcadDrivesService.hasFreshToken) {
          await _drivesService.ensureFileToken();
        }
        if (mounted && StudentFeature.files.enabled) web_utils.openUrl(AcadDrivesService.withToken(url));
      } else {
        ToastService.showError('File URL not available');
      }
    }
  }

  late final _downloads = DriveDownload(_drivesService);

  /// Every recent paper and solution for one exam, in a zip to keep offline.
  Future<void> _saveExamPack(String code, String exam) async {
    if (_downloads.busy || !StudentFeature.zip.enabled) return;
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

  Future<void> _downloadAsZip(String name, FolderTree tree) =>
      _downloads.start(context, name, DriveZip(tree.collectAllFiles()));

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
    if (!StudentFeature.driveSubmissions.enabled) return;
    if (!AuthService().isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to submit a drive link.');
      return;
    }
    // The fields live on this page: a reconnect must not rebuild it under them.
    PageLeaveWarningService().setUnsaved('acadDrives', true);
    await AppDialog.open<void>(
      context: context,
      builder: (_) => SubmitDriveDialog(
        link: _driveLinkController,
        title: _titleController,
        contributor: _contributorController,
        course: _selectedCourse,
      ),
    );
    PageLeaveWarningService().clear('acadDrives');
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
    return BoxDecoration(
      color: AppDesign.cardColor(context),
      borderRadius: AppDesign.cardBorderRadius(context),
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
            ? StudentFeature.files.enabled ? 'Search names and text in $_selectedCourse' : 'Search file names'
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
            if (StudentFeature.driveSubmissions.enabled) share,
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
                if (StudentFeature.driveSubmissions.enabled) Expanded(child: share),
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
    final files = KeyedSubtree(
      key: ValueKey(_selectedCourse),
      child: _buildFilesView(inset: wide ? 0 : 16),
    );
    if (!wide) return files;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCourseNavigator(),
          const SizedBox(width: 20),
          Expanded(child: files),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mobile = ResponsiveService.isMobile(context);
    final inside =
        _selectedCourse != null || _showingBookmarks || _department != null;
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Acad Drives',
        leading:
            inside
                ? IconButton(
                  onPressed: _goBackToCourses,
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back',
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
                  if (!StudentFeature.files.enabled)
                    const Padding(padding: EdgeInsets.all(8), child: Text('File access is paused. You can browse listings, save bookmarks and report files.')),
                  Expanded(
                    child: _buildContent(wide),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _toggleCourseStar(String code) {
    UserSettingsService().toggleStarredCourse(code);
    setState(() {});
  }

  void _sortCourses(CourseSortOption option) =>
      setState(() => _courseSortOption = option);

  void _openDepartment(String department) =>
      setState(() => _department = department);

  void _removeBookmarkRow(AcadFile file) =>
      setState(() => _bookmarkedFiles.removeWhere((f) => f.id == file.id));

  /// Files per resource type in the open course; files the crawler never
  /// classified count as Other.
  Map<AcadResourceType, int> get _typeCounts {
    if (_countsMemo case (final k, final v) when identical(k, _courseFiles)) return v;
    final counts = <AcadResourceType, int>{};
    for (final file in _courseFiles) {
      counts[file.type] = (counts[file.type] ?? 0) + 1;
    }
    _countsMemo = (_courseFiles, counts);
    return counts;
  }

  (Object, Map<AcadResourceType, int>)? _countsMemo;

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
                onPressed: () => _toggleCourseStar(code),
                icon: const Icon(Icons.star_rounded, size: 18),
                label: const Text('Starred'),
              )
              : OutlinedButton.icon(
                onPressed: () => _toggleCourseStar(code),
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
                  if (ask != null && StudentFeature.driveSubmissions.enabled)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        children: [
                          Text(ask, style: text.bodySmall?.copyWith(color: driveTypeColor(AcadResourceType.pyq, context), fontWeight: FontWeight.w600)),
                          TextButton(
                            onPressed: _showSubmitDialog,
                            style: AppButtonStyles.inline,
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

  int _mineCount() {
    final key = (_courseFiles, _myInstructors, _courses);
    if (_mineMemo case (final k, final v) when k == key) return v;
    final tokens = _myInstructorTokens;
    final n = tokens.isEmpty ? 0 : _courseFiles.where((f) => acadMentions(f, tokens)).length;
    _mineMemo = (key, n);
    return n;
  }

  (Object, int)? _mineMemo;

  /// What to show, the sort order and the type/folder switch.
  Widget _buildFileControls({
    required Map<AcadResourceType, int> counts,
    required bool canGroupByType,
    required bool byFolder,
    required double inset,
  }) {
    final mobile = ResponsiveService.isMobile(context);
    final scheme = Theme.of(context).colorScheme;
    final mine = _mineCount();
    DropdownMenuItem<Object> option(
      Object value,
      IconData icon,
      Color colour,
      String label,
    ) => DropdownMenuItem(
      value: value,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: colour),
          const SizedBox(width: 10),
          Text(label),
        ],
      ),
    );
    // A type, or one of these two.
    const everything = 'all', instructor = 'mine';
    final show = AppDropdown<Object>(
      value: _mineOnly ? instructor : _typeFilter ?? everything,
      height: 44,
      isExpanded: mobile,
      items: [
        option(
          everything,
          Icons.folder_copy_outlined,
          scheme.onSurfaceVariant,
          'All files · ${_courseFiles.length}',
        ),
        // Files whose folders name your section's instructor.
        if (mine > 0)
          option(
            instructor,
            Icons.person_pin_rounded,
            scheme.tertiary,
            'From your instructor · $mine',
          ),
        for (final t in AcadResourceType.values)
          if (counts[t] case final n?)
            option(t, driveTypeIcon(t), driveTypeColor(t, context), '${t.label} · $n'),
      ],
      onChanged:
          (v) => setState(() {
            _mineOnly = v == instructor;
            _typeFilter = v is AcadResourceType ? v : null;
          }),
    );
    final folders = TextButton.icon(
      onPressed: () => setState(() => _byFolder = !_byFolder),
      icon: Icon(
        byFolder ? Icons.category_outlined : Icons.folder_outlined,
        size: 18,
      ),
      label: Text(byFolder ? 'Group by type' : 'Show folders'),
      style: AppButtonStyles.compact,
    );
    final sort = AppSortButton(
      title: 'Sort files',
      value: _fileSortOption,
      labels: driveFileSortLabels,
      onChanged: (v) => setState(() => _fileSortOption = v),
    );
    final choose = canGroupByType || mine > 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 8, inset, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (choose && mobile) ...[show, const SizedBox(height: 4)],
          Row(
            children: [
              if (choose && !mobile) ...[show, const SizedBox(width: 8)],
              if (canGroupByType) folders,
              const Spacer(),
              sort,
            ],
          ),
        ],
      ),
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
      message = DriveMessage(
        icon: Icons.cloud_off_rounded,
        title: "Couldn't load the files",
        body: 'Check your connection and try again.',
        action: FilledButton(onPressed: refresh, child: const Text('Try again')),
      );
    } else if (!_isLoadingFiles && _courseFiles.isEmpty) {
      message = DriveMessage(
        icon: Icons.folder_off_outlined,
        title: 'No files for $code yet',
        body: !StudentFeature.driveSubmissions.enabled ? 'Check back later.' :
            'If you have notes or past papers for this course, share your Google Drive folder. It shows up here once it has been checked.',
        action: !StudentFeature.driveSubmissions.enabled ? null : FilledButton.tonalIcon(
          onPressed: _showSubmitDialog,
          icon: const Icon(Icons.add_link_rounded, size: 18),
          label: const Text('Share a drive'),
        ),
      );
    } else if (!_isLoadingFiles && files.isEmpty) {
      message = DriveMessage(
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
      padding: EdgeInsets.fromLTRB(inset, 6, inset, 6),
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
            for (final group in _fileGroups(files)) panel(_buildGroup(group)),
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
    bool examShown = false,
    double indent = 0,
    VoidCallback? afterToggle,
  }) {
    final fileId = file.id;
    final solution = _solutions[fileId];
    return FileCard(
      file: file,
      indent: indent,
      showDrive: showDrive,
      examShown: examShown,
      onOpen: (type) => _openFile(file, type),
      onOpenSolution: solution == null || !StudentFeature.files.enabled ? null : () => _openFile(solution, 'download'),
      mentions:
          _searchQuery.isNotEmpty &&
                  !_showingBookmarks &&
                  _inside.contains(fileId) &&
                  !acadNameMatches(file, _searchQuery.toLowerCase())
              ? _searchQuery.trim()
              : null,
      onInfo: () => showAcadFileInfo(context, file),
      onReport: () => reportAcadFile(context, file, course: _selectedCourse),
      onEditTags: _isAdmin && fileId.isNotEmpty ? () => _editTags(file) : null,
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

  /// The cards on a course page: one per type while looking at everything, then
  /// one per exam or drive once a type is picked.
  List<_FileGroup> _fileGroups(List<AcadFile> files) => [
    for (final (type, group) in _typeGroups(files))
      if (_typeFilter == null)
        (type: type, label: type.label, whole: true, files: group)
      else
        for (final (label, sub) in acadFileGroups(type, group))
          (type: type, label: label, whole: false, files: sub),
  ];

  /// A card of files: its name, the first few, and a way to the rest.
  Widget _buildGroup(_FileGroup group) {
    final (:type, :label, :whole, :files) = group;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hue = driveTypeColor(type, context);
    final key = '${type.name}/$label';
    final few = whole ? 3 : 8;
    // One file more than the limit is shown; a button for it would take as much room.
    final all = _openGroups.contains(key) || files.length <= few + 1;
    final shown = all ? files.length : few;
    void more() => setState(() {
      if (whole) {
        _typeFilter = type;
      } else {
        _openGroups.add(key);
      }
    });

    return SliverPadding(
      padding: const EdgeInsets.only(bottom: 8),
      sliver: SliverList.builder(
        itemCount: 1 + shown + (all ? 0 : 1),
        itemBuilder: (context, i) {
          if (i > shown) {
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.only(left: 48),
                child: TextButton(
                  onPressed: more,
                  child: Text('See all ${files.length}'),
                ),
              ),
            );
          }
          if (i > 0) {
            return _fileRow(files[i - 1], examShown: !whole && groupByExam(type));
          }
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
            child: Row(
              children: [
                if (whole) ...[
                  Icon(driveTypeIcon(type), color: hue, size: 22),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: label,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(
                          text: '  ${files.length}',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                    style: text.titleMedium,
                  ),
                ),
                if (kIsWeb && StudentFeature.zip.enabled)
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
                      _downloadAsZip('$_selectedCourse $label', tree);
                    },
                    icon: const Icon(Icons.download_rounded, size: 20),
                    tooltip: 'Download all ${files.length} as a zip',
                    color: scheme.onSurfaceVariant,
                  )
                else
                  const SizedBox(height: 40),
              ],
            ),
          );
        },
      ),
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
            if (driveLink != null && StudentFeature.files.enabled)
              IconButton(
                onPressed: () => launchUrl(Uri.parse(driveLink)),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                tooltip: 'Open this drive in Google Drive',
                visualDensity: VisualDensity.compact,
              ),
            if (kIsWeb && StudentFeature.zip.enabled)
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
            if (kIsWeb && StudentFeature.zip.enabled)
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

typedef _FileGroup =
    ({AcadResourceType type, String label, bool whole, List<AcadFile> files});

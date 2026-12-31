import '../services/data/student_features.dart';
import '../widgets/common/section_header.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter_typeahead/flutter_typeahead.dart';
import '../services/data/exam_seating_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/ui/secure_logger.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/data/profile_service.dart';
import '../models/timetable.dart';
import '../utils/course_code.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/command_palette.dart';
import '../widgets/app_destinations.dart';
import '../widgets/app_shell.dart';
import 'course_screen.dart';
import '../widgets/tutorial_service.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/exam_seat_card.dart';

/// A combined exam's code with its slash restored for display. The stored id
/// uses a hyphen.
String displayExamCode(String code) => code.replaceAll('-', ' / ');

/// The courses to look up when the page opens. A saved list from an earlier
/// semester shares nothing with the timetable, and is dropped. Otherwise both
/// count: a missing exam is worse than an extra one.
Set<String> examPlanCodes(Iterable<String> timetable, Iterable<String> saved) {
  final current = saved.any((s) => timetable.any((t) => examCoversCourse(s, t)));
  return {...timetable, if (timetable.isEmpty || current) ...saved};
}

class ExamSeatingScreen extends StatefulWidget {
  const ExamSeatingScreen({
    super.key,
    this.initialExams,
    this.focusCourse,
    this.initialSelectedCourses = const [],
    this.initialStudentId,
  });

  /// Optional local data for previews and deterministic widget tests.
  final String? focusCourse;
  final List<ExamSeating>? initialExams;
  final List<ExamSeating> initialSelectedCourses;
  final String? initialStudentId;

  @override
  State<ExamSeatingScreen> createState() => _ExamSeatingScreenState();
}

class _ExamSeatingScreenState extends State<ExamSeatingScreen> with WatchStudentFeatures {
  ExamSeatingService? _examSeatingService;
  TimetableService? _timetableService;

  ExamSeatingService get _examService =>
      _examSeatingService ??= ExamSeatingService();
  TimetableService get _timetables => _timetableService ??= TimetableService();
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _idController = TextEditingController();

  List<ExamSeating> _allExams = [];
  final List<ExamSeating> _selectedCourses = [];
  Map<String, ExamRoom?> _searchResults = {};

  /// The ID [_searchResults] were looked up for. Rooms belong to that ID only.
  String? _searchedId;
  bool _editingLookup = false;
  final _compactScroll = ScrollController();
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _isSaving = false;
  bool _idListenerAttached = false;
  List<String> _savedCodes = const [];

  /// The timetable the plan came from.
  String? _planFrom;

  /// The campus [_allExams] is for.
  Campus? _loadedCampus;
  bool _seatingOn = StudentFeature.seating.enabled;
  int _roomRequest = 0;

  @override
  void featuresChanged() {
    super.featuresChanged();
    if (_seatingOn == StudentFeature.seating.enabled) return;
    _seatingOn = StudentFeature.seating.enabled;
    _roomRequest++;
    if (!_seatingOn) {
      _searchResults.clear();
      _allExams = [];
      _examService.forgetAccount();
    } else {
      _reloadExamData();
    }
  }

  /// [TimetableService.listStamp] when the plan was filled in.
  String? _filledStamp;

  @override
  void initState() {
    super.initState();
    if (widget.initialExams != null) {
      _allExams = widget.initialExams!;
      _selectedCourses.addAll(widget.initialSelectedCourses);
      _idController.text = widget.initialStudentId ?? '';
      _isLoading = false;
      _attachIdListener();
    } else {
      _loadExamData();
    }
    CommandPaletteActions.register(
      DrawerScreen.examSeating,
      () => !StudentFeature.seating.enabled ? [] : [
        CommandPaletteEntry(
          label: 'Import from timetable',
          subtitle: 'Add courses from one of your timetables',
          icon: Icons.file_download,
          category: CommandCategory.context,
          onSelect: _importCoursesFromTimetable,
        ),
        CommandPaletteEntry(
          label: 'Search room',
          subtitle: 'Find your seat by ID number',
          icon: Icons.search,
          category: CommandCategory.context,
          onSelect: _searchForRoom,
        ),
      ],
    );
  }

  @override
  void dispose() {
    CommandPaletteActions.unregister(DrawerScreen.examSeating);
    PageLeaveWarningService().clear('examSeating');
    _compactScroll.dispose();
    _searchController.dispose();
    _idController.dispose();
    super.dispose();
  }

  /// The selection and ID are only saved by the Save button, so warn before
  /// leaving.
  void _markDirty() {
    _edits++;
    PageLeaveWarningService().setUnsaved('examSeating', true);
  }

  /// Counts [_markDirty] calls, so a save can tell whether the selection or
  /// ID changed while it was in flight and leave the leave prompt up if so.
  int _edits = 0;

  void _onIdChanged() {
    _markDirty();
    // Editing the ID used to leave the previous ID's rooms on screen, under
    // the new ID: on a shared phone, someone else's seats. Clear them.
    if (_searchResults.isNotEmpty &&
        _idController.text.trim() != _searchedId) {
      setState(() => _searchResults = {});
    }
  }

  void _attachIdListener() {
    if (_idListenerAttached) return;
    _idController.addListener(_onIdChanged);
    _idListenerAttached = true;
  }

  /// Reload Data / pull-to-refresh. Without dropping the service's caches this
  /// just handed back the same in-memory list, so a fixed upload never showed.
  Future<void> _reloadExamData() async {
    await _examService.invalidateCache();
    if (mounted) await _loadExamData();
  }

  Future<void> _loadExamData() async {
    _seatingOn = StudentFeature.seating.enabled;
    final request = ++_roomRequest;
    if (!_seatingOn) {
      _loadedCampus = CampusService.currentCampus;
      return;
    }
    // Saved state is restored once; on a reload it would re-add courses the
    // user removed and overwrite an ID they're still typing.
    final firstLoad = !_idListenerAttached;
    final campus = CampusService.currentCampus;
    final newCampus = _loadedCampus != null && _loadedCampus != campus;
    _loadedCampus = campus;
    setState(() {
      _isLoading = true;
      _loadFailed = false;
    });
    final List<ExamSeating> exams;
    final ExamSeatingUserData? savedData;
    try {
      exams = await _examService.fetchAllExamSeating();
      savedData = firstLoad ? await _examService.loadUserData() : null;
    } catch (_) {
      if (!mounted || request != _roomRequest || _loadedCampus != campus) return;
      setState(() {
        _isLoading = false;
        _loadFailed = true;
      });
      return;
    }
    // Titles resolve from the catalogue on read; make sure it's there.
    await CoursesMasterService().loadForCampus().catchError((_) {});

    final profile = await ProfileService().load();

    // A newer load, for the campus they have switched to since, will finish.
    if (!mounted || request != _roomRequest || _loadedCampus != campus) return;
    setState(() {
      _allExams = exams;
      _isLoading = false;

      // Swap already-selected courses for their freshly loaded rooms.
      for (var i = 0; i < _selectedCourses.length; i++) {
        final code = _selectedCourses[i].courseCode;
        final fresh = exams.where((e) => e.courseCode == code).firstOrNull;
        _selectedCourses[i] = fresh ?? ExamSeating(courseCode: code, examDate: '', rooms: []);
      }
      if (_searchResults.isNotEmpty) _findRooms();

      if (savedData != null) {
        _idController.text = savedData.studentId;
        _savedCodes = savedData.selectedCourseCodes;
      }

      // Fall back to the profile's default ID when nothing was saved.
      if (_idController.text.trim().isEmpty && profile.studentId.isNotEmpty) {
        _idController.text = profile.studentId;
      }
    });

    // Attach only after restoring saved state so the initial fill doesn't
    // register as an unsaved edit.
    _attachIdListener();
    if (firstLoad || newCampus) await _fillFromTimetable();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the shell turns tickers off behind it.
    final shown = TickerMode.valuesOf(context).enabled;
    if (shown &&
        _loadedCampus != null &&
        _loadedCampus != CampusService.currentCampus) {
      _loadExamData();
    } else if (shown &&
        _edits == 0 &&
        _filledStamp != null &&
        _filledStamp != TimetableService.listStamp) {
      _fillFromTimetable();
    }
  }

  /// Fills the plan from the default timetable and finds the rooms, unless the
  /// student has started changing it.
  Future<void> _fillFromTimetable() async {
    _filledStamp = TimetableService.listStamp;
    Timetable? timetable;
    try {
      timetable = await startingTimetable(await _timetables.getAllTimetables());
    } catch (e) {
      SecureLogger.warning('EXAM_SEATING', 'No timetable to fill from', {
        'error': e.toString(),
      });
    }
    // Rooms are only published for this semester and the current campus.
    if (timetable != null &&
        (timetable.campus != CampusService.currentCampus ||
            ConfigService().isPastTerm(timetable.term))) {
      timetable = null;
    }
    if (!mounted || _edits > 0) return;
    final focus = widget.focusCourse;
    final codes = examPlanCodes({
      ...?timetable?.selectedSections.map((s) => s.courseCode),
    }, _savedCodes);
    if (focus != null) {
      codes.add(focus);
      if (!_allExams.any((e) => e.rooms.isNotEmpty && examCoversCourse(e.courseCode, focus))) {
        ToastService.showInfo('No published seating found for $focus. Check the official notice.');
      }
    }
    setState(() {
      _selectedCourses
        ..clear()
        ..addAll(
          _allExams.where(
            (e) =>
                e.rooms.isNotEmpty &&
                codes.any((c) => examCoversCourse(e.courseCode, c)),
          ),
        );
      _planFrom = timetable?.name;
      if (_idController.text.trim().isNotEmpty) _findRooms();
    });
  }

  void _findRooms() {
    final studentId = _idController.text.trim();
    _searchResults = {
      for (final c in _selectedCourses)
        c.courseCode: c.findRoomForStudent(studentId),
    };
    _searchedId = studentId;
    _editingLookup = false;
  }

  Future<void> _importCoursesFromTimetable() async {
    try {
      final allTimetables = await _timetables.getAllTimetables();

      if (allTimetables.isEmpty) {
        ToastService.showError(
          'You have no timetables yet. Make one first.',
        );
        return;
      }

      if (!mounted) return;

      final selectedCourses = await AppDialog.open<List<String>>(
        context: context,
        builder:
            (context) => _TimetableCourseSelectionDialog(
              timetables: allTimetables,
              allExams: _allExams,
            ),
      );

      if (selectedCourses == null || selectedCourses.isEmpty) {
        return;
      }

      final coursesToAdd = <ExamSeating>[];
      for (final courseCode in selectedCourses) {
        final exam = _allExams.firstWhere(
          (e) => examCoversCourse(e.courseCode, courseCode),
          orElse:
              () => ExamSeating(
                courseCode: courseCode,
                courseTitle: '',
                examDate: '',
                rooms: [],
              ),
        );
        if (exam.rooms.isNotEmpty &&
            !_selectedCourses.any((c) => c.courseCode == exam.courseCode)) {
          coursesToAdd.add(exam);
        }
      }

      if (coursesToAdd.isEmpty) {
        ToastService.showInfo(
          'No seating has been published for these courses yet.',
        );
        return;
      }

      setState(() {
        _selectedCourses.addAll(coursesToAdd);
      });
      _markDirty();

      ToastService.showSuccess(
        'Added ${coursesToAdd.length} course${coursesToAdd.length != 1 ? 's' : ''}',
      );
    } catch (e) {
      SecureLogger.error('UI', 'Error importing courses', e);
      ToastService.showError(
        'Couldn\'t import those courses. Check your connection and try again.',
      );
    }
  }

  void _addCourse(ExamSeating exam) {
    if (_selectedCourses.any((c) => c.courseCode == exam.courseCode)) {
      ToastService.showInfo('Course already added');
      return;
    }

    setState(() {
      _selectedCourses.add(exam);
      _searchController.clear();
    });
    _markDirty();
  }

  void _removeCourse(ExamSeating exam) {
    setState(() {
      _selectedCourses.removeWhere((c) => c.courseCode == exam.courseCode);
      _searchResults.remove(exam.courseCode);
    });
    _markDirty();
  }

  void _searchForRoom() {
    final studentId = _idController.text.trim();
    if (studentId.isEmpty) {
      ToastService.showError('Please enter your ID number');
      return;
    }

    if (_selectedCourses.isEmpty) {
      ToastService.showError('Add at least one course first.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(_findRooms);
    if (_compactScroll.hasClients) _compactScroll.jumpTo(0);
  }

  Future<void> _saveUserData() async {
    if (_selectedCourses.isEmpty && _idController.text.trim().isEmpty) {
      ToastService.showInfo('Nothing to save');
      return;
    }

    final edits = _edits;
    setState(() => _isSaving = true);

    final success = await _examService.saveUserData(
      selectedCourseCodes: _selectedCourses.map((c) => c.courseCode).toList(),
      studentId: _idController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (success) {
      _savedCodes = [for (final c in _selectedCourses) c.courseCode];
      if (edits == _edits) PageLeaveWarningService().clear('examSeating');
      ToastService.showSuccess('Saved');
    } else {
      ToastService.showError(
        isSignedIn()
            ? 'Could not save your exams. Check your connection and try again.'
            : 'Sign in to save your exams.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!StudentFeature.seating.enabled) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Exam Seating'),
        body: EmptyStateWidget(icon: Icons.event_seat_outlined,
          title: 'Room assignments are paused for ${CampusService.currentCampusDisplayName}',
          subtitle: 'Check the official seating notice. Exam dates are still on your calendar.'),
      );
    }
    if (_isLoading) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Exam Seating'),
        body: const CourseListSkeleton(),
      );
    }
    if (_loadFailed) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Exam Seating'),
        body: EmptyStateWidget(
          icon: Icons.cloud_off_outlined,
          title: "Couldn't load the exam rooms",
          subtitle: 'Check your connection, then try again.',
          actionLabel: 'Try again',
          actionIcon: Icons.refresh_rounded,
          onAction: _loadExamData,
        ),
      );
    }

    final isMobile = ResponsiveService.isMobile(context);
    final saveButton = IconButton(
      icon:
          _isSaving
              ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
              : const Icon(Icons.save_outlined),
      tooltip: 'Save',
      onPressed: _isSaving ? null : _saveUserData,
    );

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Exam Seating',
        // On mobile keep Save visible and tuck the rest into a ⋮ menu so the
        // bar isn't four icons wide next to the title.
        actions:
            isMobile
                ? [
                  saveButton,
                  PopupMenuButton<String>(
                    clipBehavior: Clip.antiAlias,
                    icon: const Icon(Icons.more_vert),
                    tooltip: 'More',
                    onSelected: (value) {
                      switch (value) {
                        case 'import':
                          _importCoursesFromTimetable();
                          break;
                        case 'reload':
                          _reloadExamData();
                          break;
                        case 'info':
                          PageInfoHelper.show(
                            context,
                            PageInfoHelper.examSeating,
                          );
                          break;
                      }
                    },
                    itemBuilder:
                        (_) => const [
                          PopupMenuItem(
                            value: 'import',
                            child: ListTile(
                              leading: Icon(Icons.file_download_outlined),
                              title: Text('Import from timetable'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'reload',
                            child: ListTile(
                              leading: Icon(Icons.refresh),
                              title: Text('Reload data'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                          PopupMenuItem(
                            value: 'info',
                            child: ListTile(
                              leading: Icon(Icons.info_outline),
                              title: Text('About this page'),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                        ],
                  ),
                ]
                : [
                  PageInfoHelper.infoButton(
                    context,
                    PageInfoHelper.examSeating,
                    key: TutorialKeys.infoExamSeating,
                  ),
                  IconButton(
                    icon: const Icon(Icons.file_download_outlined),
                    tooltip: 'Import courses from timetable',
                    onPressed: _importCoursesFromTimetable,
                  ),
                  saveButton,
                  IconButton(
                    icon: const Icon(Icons.refresh),
                    tooltip: 'Reload data',
                    onPressed: _reloadExamData,
                  ),
                ],
      ),
      body: _buildDashboard(),
    );
  }

  Widget _buildDashboard() {
    return DecoratedBox(
      decoration: BoxDecoration(color: Theme.of(context).scaffoldBackgroundColor),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 980) {
            return Center(
              child: ConstrainedBox(
                constraints: AppDesign.boardBounds,
                child: Padding(
                  padding: const EdgeInsets.all(AppDesign.pageGutter),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 390,
                        child: SingleChildScrollView(
                          child: Column(
                            children: [
                              _buildSearchSection(),
                              const SizedBox(height: 14),
                              _buildOverview(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(child: _buildSelectedCourses()),
                    ],
                  ),
                ),
              ),
            );
          }

          return _buildCompactDashboard();
        },
      ),
    );
  }

  Widget _buildCompactDashboard() {
    final sortedCourses = List<ExamSeating>.from(_selectedCourses)
      ..sort((a, b) => _compareExamDates(a.examDate, b.examDate));
    final next = _nextWithRoom(sortedCourses);

    final found = _searchResults.values.whereType<ExamRoom>().length;
    final compact =
        !_editingLookup &&
        found > 0 &&
        sortedCourses.every((exam) => _searchResults.containsKey(exam.courseCode));
    // Past exams should not push the next unresolved room below a later ticket.
    if (compact) {
      final today = DateTime.now();
      bool upcoming(ExamSeating e) => daysToExam(e.examDate, today) != null;
      final past = sortedCourses.where((e) => !upcoming(e)).toList();
      sortedCourses
        ..removeWhere((e) => !upcoming(e))
        ..addAll(past);
    }
    return RefreshIndicator(
      onRefresh: _reloadExamData,
      child: CustomScrollView(
        controller: _compactScroll,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (compact) ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(child: _examCard(sortedCourses.first, next)),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('$found of ${sortedCourses.length} rooms found'),
                    TextButton.icon(
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit courses or ID'),
                      onPressed: () {
                        setState(() => _editingLookup = true);
                        _compactScroll.jumpTo(0);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ] else ...[
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(child: _buildSearchSection()),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              sliver: SliverToBoxAdapter(child: _buildOverview()),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(child: _sectionHeader()),
            ),
          ],
          if (sortedCourses.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: _emptyExamPlan(),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) => _examCard(sortedCourses[index + (compact ? 1 : 0)], next),
                  childCount: sortedCourses.length - (compact ? 1 : 0),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String get _lookupHint {
    final count = _selectedCourses.length;
    if (count == 0) return 'Add your courses to see all your rooms.';
    final courses = count == 1 ? '1 course' : '$count courses';
    if (_searchResults.length == count &&
        _searchResults.values.every((room) => room == null)) {
      return 'No room found for $_searchedId across $courses. Check your ID and the seating list.';
    }
    return '$courses selected. Add another course or update your ID.';
  }

  Widget _buildSearchSection() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      key: const ValueKey('exam-lookup-panel'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: AppDesign.innerBorderRadius(context),
                  ),
                  child: Icon(
                    Icons.event_seat_rounded,
                    color: scheme.onPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find your seat',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _lookupHint,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TypeAheadField<ExamSeating>(
              controller: _searchController,
              suggestionsCallback: (pattern) async {
                if (pattern.isEmpty) return [];
                return _allExams
                    .where(
                      (exam) =>
                          exam.courseCode.toUpperCase().contains(
                            pattern.toUpperCase(),
                          ) ||
                          exam.courseTitle.toUpperCase().contains(
                            pattern.toUpperCase(),
                          ),
                    )
                    .take(10)
                    .toList();
              },
              builder:
                  (context, controller, focusNode) => Semantics(
                    label: 'Search Exam Seating',
                    textField: true,
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      style: AppDesign.fieldText(context, size: 14),
                      decoration: AppDesign.inputDecoration(
                        context,
                        label: 'Course',
                        hint: 'Search code or title',
                        prefixIcon: const Icon(Icons.search_rounded),
                      ),
                    ),
                  ),
              itemBuilder:
                  (context, exam) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    title: Text(
                      displayExamCode(exam.courseCode),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      exam.courseTitle.isNotEmpty
                          ? exam.courseTitle
                          : 'No title available',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing:
                        exam.examDate.isNotEmpty
                            ? Text(
                              examDayLabel(exam.examDate) ?? exam.examDate,
                              style: TextStyle(
                                color: scheme.primary,
                                fontSize: 12,
                              ),
                            )
                            : null,
                  ),
              onSelected: _addCourse,
              emptyBuilder:
                  (context) => const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No courses found'),
                  ),
            ),
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 430;
                final idField = TextField(
                  controller: _idController,
                  style: AppDesign.fieldText(context, size: 14),
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Student ID',
                    hint: '2022A7PS0001H',
                    prefixIcon: const Icon(Icons.badge_outlined),
                  ),
                  textCapitalization: TextCapitalization.characters,
                  onSubmitted: (_) => _searchForRoom(),
                );
                final button = Semantics(
                  label: 'Find room',
                  button: true,
                  child: FilledButton.icon(
                    onPressed: _searchForRoom,
                    icon: const Icon(Icons.arrow_forward_rounded),
                    label: const Text('Find rooms'),
                  ),
                );
                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [idField, const SizedBox(height: 10), button],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: idField),
                    const SizedBox(width: 12),
                    button,
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverview() {
    final found = _searchResults.values.whereType<ExamRoom>().length;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        children: [
          _metric('${_selectedCourses.length}', 'Courses'),
          _metric('$found', 'Rooms found'),
          _metric(_nextExamLabel(), 'Next exam'),
        ],
      ),
    );
  }

  Widget _metric(String value, String label) => Expanded(
    child: Column(
      children: [
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    ),
  );

  String _nextExamLabel() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final upcoming =
        _selectedCourses
            .map((course) => parseExamDate(course.examDate))
            .whereType<DateTime>()
            .where(
              (date) =>
                  !DateTime(date.year, date.month, date.day).isBefore(today),
            )
            .toList()
          ..sort();
    if (upcoming.isEmpty) return '-';
    final next = upcoming.first;
    return formatDayMonth(next);
  }

  /// Compare two exam date strings for sorting
  /// Expected format: "DD/MM/YYYY AN/FN" or similar
  int _compareExamDates(String dateA, String dateB) {
    if (dateA.isEmpty && dateB.isEmpty) return 0;
    if (dateA.isEmpty) return 1; // Empty dates go to end
    if (dateB.isEmpty) return -1;

    try {
      // Parse date and time from strings like "03/12/2024 AN" or "03/12/2024 FN"
      final parsedA = parseExamDate(dateA);
      final parsedB = parseExamDate(dateB);

      if (parsedA == null && parsedB == null) return dateA.compareTo(dateB);
      if (parsedA == null) return 1;
      if (parsedB == null) return -1;

      return parsedA.compareTo(parsedB);
    } catch (e) {
      // Fallback to string comparison
      return dateA.compareTo(dateB);
    }
  }

  Widget _buildSelectedCourses({EdgeInsets padding = EdgeInsets.zero}) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reduceMotion ? Duration.zero : AppDesign.animDurationNormal;
    final sortedCourses = List<ExamSeating>.from(_selectedCourses)
      ..sort((a, b) => _compareExamDates(a.examDate, b.examDate));
    final next = _nextWithRoom(sortedCourses);

    return AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: RefreshIndicator(
        key: ValueKey(sortedCourses.isEmpty ? 'empty-exams' : 'exam-plan'),
        onRefresh: _reloadExamData,
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          scrollCacheExtent: ScrollCacheExtent.pixels(800),
          padding: padding,
          itemCount: sortedCourses.isEmpty ? 2 : sortedCourses.length + 1,
          itemBuilder: (context, index) {
            if (index == 0) return _sectionHeader();
            if (sortedCourses.isEmpty) return _emptyExamPlan();
            return _examCard(sortedCourses[index - 1], next);
          },
        ),
      ),
    );
  }

  Widget _sectionHeader() {
    final scheme = Theme.of(context).colorScheme;
    return SectionHeader.page(
      'Your exam plan',
      subtitle: _selectedCourses.isEmpty
          ? 'Add the exams you have this time.'
          : _planFrom == null
          ? 'Earliest first. Pull down to check for new seating.'
          : 'From "$_planFrom", earliest first.',
      trailing: _selectedCourses.isEmpty ? null : Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: AppDesign.pillBorderRadius,
        ),
        child: Text(
          '${_selectedCourses.length} course${_selectedCourses.length == 1 ? '' : 's'}',
          style: TextStyle(
            color: scheme.onPrimaryContainer,
            fontWeight: FontWeight.w600,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _emptyExamPlan() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 260),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: scheme.primaryContainer.withValues(alpha: 0.7),
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.calendar_month_outlined,
              size: 34,
              color: scheme.primary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Your exam plan is empty',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            'Courses from your default timetable appear here once their seating is published. You can also search above.',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          OutlinedButton.icon(
            onPressed: _importCoursesFromTimetable,
            icon: const Icon(Icons.file_download_outlined),
            label: const Text('Import from timetable'),
          ),
        ],
      ),
    );
  }

  /// The next exam, when its room is known: shown as the slip.
  String? _nextWithRoom(List<ExamSeating> sorted) =>
      sorted
          .where(
            (e) =>
                _searchResults[e.courseCode] != null &&
                daysToExam(e.examDate, DateTime.now()) != null,
          )
          .firstOrNull
          ?.courseCode;

  Widget _examCard(ExamSeating course, String? next) {
    // One paper can be shared by several course codes.
    final codes = examCourseCodes(course.courseCode).toList();
    return ExamSeatCard(
      key: ValueKey(course.courseCode),
      exam: course,
      title: displayExamCode(course.courseCode),
      room: _searchResults[course.courseCode],
      searched: _searchResults.containsKey(course.courseCode),
      slip: course.courseCode == next,
      onRemove: () => _removeCourse(course),
      actions: [
        if (AppDestinations.of(DrawerScreen.acadDrives).isVisible)
          TextButton.icon(
            onPressed: () => AppShell.openAcadDrives(codes.first),
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('Past papers & notes'),
          ),
        for (final code in codes)
          TextButton.icon(
            onPressed: () => CourseScreen.open(context, code),
            icon: const Icon(Icons.info_outline_rounded, size: 18),
            label: Text(codes.length == 1 ? 'Course details' : '$code details'),
          ),
      ],
    );
  }
}

class _TimetableCourseSelectionDialog extends StatefulWidget {
  final List<Timetable> timetables;
  final List<ExamSeating> allExams;

  const _TimetableCourseSelectionDialog({
    required this.timetables,
    required this.allExams,
  });

  @override
  State<_TimetableCourseSelectionDialog> createState() =>
      _TimetableCourseSelectionDialogState();
}

class _TimetableCourseSelectionDialogState
    extends State<_TimetableCourseSelectionDialog> {
  Timetable? _selectedTimetable;
  final Set<String> _selectedCourses = {};

  @override
  void initState() {
    super.initState();
    _selectedTimetable = defaultTimetable(widget.timetables);
  }

  List<String> get _availableCourses {
    if (_selectedTimetable == null) return [];

    // Get unique course codes from selectedSections (courses actually in the timetable)
    final courseCodes = <String>{};
    for (final selectedSection in _selectedTimetable!.selectedSections) {
      courseCodes.add(selectedSection.courseCode);
    }

    return courseCodes.where((code) {
      return widget.allExams.any(
        (exam) => examCoversCourse(exam.courseCode, code),
      );
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final courses = _availableCourses;
    return AppDialogFrame(
      title: 'Add from a timetable',
      subtitle: 'Only courses with a room listed can be added',
      icon: Icons.playlist_add_rounded,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDropdown<Timetable>(
            isExpanded: true,
            value: _selectedTimetable,
            decoration: AppDesign.inputDecoration(context, label: 'Timetable'),
            items: [
              for (final t in widget.timetables)
                DropdownMenuItem(value: t, child: Text(t.name)),
            ],
            onChanged:
                (value) => setState(() {
                  _selectedTimetable = value;
                  _selectedCourses.clear();
                }),
          ),
          const SizedBox(height: 16),
          if (courses.isEmpty)
            const Text('No rooms are listed yet for the courses in this one.')
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final code in courses)
                  FilterChip(
                    label: Text(code),
                    selected: _selectedCourses.contains(code),
                    onSelected:
                        (on) => setState(
                          () =>
                              on
                                  ? _selectedCourses.add(code)
                                  : _selectedCourses.remove(code),
                        ),
                  ),
              ],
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
          label: 'Add',
          onTap:
              _selectedCourses.isEmpty
                  ? null
                  : () => Navigator.pop(context, _selectedCourses.toList()),
        ),
      ],
    );
  }
}

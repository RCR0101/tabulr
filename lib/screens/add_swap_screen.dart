import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/data/course_data_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/search_filter_widget.dart';
import '../services/data/campus_service.dart';
import '../services/core/clash_detector.dart';
import '../utils/datetime_utils.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../utils/page_info_helper.dart';

class AddSwapScreen extends StatefulWidget {
  final List<SelectedSection> currentSelectedSections;
  final List<Course> availableCourses;
  final String currentCampus;
  final Function(List<SelectedSection>)? onTimetableUpdated;

  const AddSwapScreen({
    super.key,
    required this.currentSelectedSections,
    required this.availableCourses,
    required this.currentCampus,
    this.onTimetableUpdated,
  });

  @override
  State<AddSwapScreen> createState() => _AddSwapScreenState();
}

class _AddSwapScreenState extends State<AddSwapScreen> {
  final CourseDataService _courseDataService = CourseDataService();

  List<Course> _availableCourses = [];
  List<Course> _filteredCourses = [];
  final Map<String, Map<SectionType, String>> _selectedSections =
      {}; // courseCode -> {type -> sectionId}
  List<ValidationResult> _validationResults = [];
  List<SafeCourseResult> _safeCourseResults = [];
  List<SafeCourseResult> _filteredSafeCourseResults = [];
  List<SelectedSection> _currentTimetableSections = [];
  bool _isLoading = true;
  bool _isValidating = false;
  bool _isCheckingAll = false;
  String _searchQuery = '';
  String _safeCourseSearchQuery = '';

  @override
  void initState() {
    super.initState();
    _currentTimetableSections = List.from(widget.currentSelectedSections);
    _loadCourses();
  }

  /// The timetable's own catalog wins over a fresh fetch.
  ///
  /// The caller already hands us the list the timetable was built against, and
  /// a timetable from a past term carries a different one — browsing the live
  /// catalogue there offers courses that timetable cannot accept, and the
  /// section ids would not match. Only fetch when nothing was passed.
  Future<void> _loadCourses() async {
    if (widget.availableCourses.isNotEmpty) {
      setState(() {
        _availableCourses = widget.availableCourses;
        _filteredCourses = CourseUtils.filterOutSectionless(
          widget.availableCourses,
        );
        _isLoading = false;
      });
      return;
    }
    try {
      final courses = await _courseDataService.fetchCourses();
      setState(() {
        _availableCourses = courses;
        _filteredCourses = CourseUtils.filterOutSectionless(courses);
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _isLoading = false;
      });
      if (mounted) {
        ToastService.showError('Error loading courses: $e');
      }
    }
  }

  /// Set from the advanced filters; see CourseUtils.filterOutSectionless.
  bool _includeSectionless = false;

  void _filterCourses() {
    setState(() {
      _filteredCourses =
          _availableCourses.where((course) {
            if (!_includeSectionless &&
                course.sections.isEmpty &&
                !course.isProject) {
              return false;
            }
            return _searchQuery.isEmpty ||
                course.courseCode.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                ) ||
                course.courseTitle.toLowerCase().contains(
                  _searchQuery.toLowerCase(),
                );
          }).toList();
    });
  }

  Future<void> _validateSelection() async {
    if (_selectedSections.isEmpty) {
      ToastService.showWarning('Please select at least one course section');
      return;
    }

    // Check for incomplete course selections
    final incompleteSelections = <String>[];
    for (final entry in _selectedSections.entries) {
      final courseCode = entry.key;
      final selectedSectionTypes = entry.value.keys.toSet();

      // Find all available section types for this course
      final course = _availableCourses.firstWhere(
        (c) => c.courseCode == courseCode,
      );
      final availableSectionTypes = course.sections.map((s) => s.type).toSet();

      // Check if user has selected from all available types
      final missingSectionTypes = availableSectionTypes.difference(
        selectedSectionTypes,
      );
      if (missingSectionTypes.isNotEmpty) {
        final missingTypeNames = missingSectionTypes
            .map((t) => ClashDetector.getSectionTypeName(t))
            .join(', ');
        incompleteSelections.add('$courseCode: Missing $missingTypeNames');
      }
    }

    if (incompleteSelections.isNotEmpty) {
      AppDialog.adaptive(
        context: context,
        title: 'Incomplete Course Selection',
        icon: Icons.warning,
        iconColor: Theme.of(context).colorScheme.error,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Please select sections from all available types for the following courses:',
            ),
            const SizedBox(height: 12),
            ...incompleteSelections.map(
              (incomplete) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.warning,
                      color: Theme.of(context).colorScheme.error,
                      size: 16,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        incomplete,
                        style: const TextStyle(fontSize: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          AppButton(label: 'OK', onTap: () => Navigator.of(context).pop()),
        ],
      );
      return;
    }

    setState(() {
      _isValidating = true;
      _validationResults = [];
    });

    try {
      final List<ValidationResult> results = [];
      final courseIndex = {
        for (final c in _availableCourses) c.courseCode: c,
      };

      // Create a list of all newly selected sections for cross-checking
      final List<SelectedSection> newlySelectedSections = [];
      for (final entry in _selectedSections.entries) {
        final courseCode = entry.key;
        final sectionsByType = entry.value;
        final course = courseIndex[courseCode];
        if (course == null) continue;
        final sectionIndex = {
          for (final s in course.sections) s.sectionId: s,
        };

        for (final typeEntry in sectionsByType.entries) {
          final sectionId = typeEntry.value;
          final section = sectionIndex[sectionId];
          if (section == null) continue;

          newlySelectedSections.add(
            SelectedSection(
              courseCode: courseCode,
              sectionId: sectionId,
              section: section,
            ),
          );
        }
      }

      for (final entry in _selectedSections.entries) {
        final courseCode = entry.key;
        final sectionsByType = entry.value;

        final course = courseIndex[courseCode];
        if (course == null) continue;
        final sectionIndex = {
          for (final s in course.sections) s.sectionId: s,
        };

        for (final typeEntry in sectionsByType.entries) {
          final sectionType = typeEntry.key;
          final sectionId = typeEntry.value;

          final section = sectionIndex[sectionId];
          if (section == null) continue;

          final conflicts = ClashDetector.checkScheduleConflicts(
            section,
            _currentTimetableSections,
          );
          final examConflicts = ClashDetector.checkExamConflicts(
            course,
            _currentTimetableSections,
            _availableCourses,
          );
          final newSelectionConflicts =
              ClashDetector.checkNewSelectionConflicts(
                section,
                course,
                courseCode,
                sectionId,
                newlySelectedSections,
                _availableCourses,
              );
          final allConflicts = [
            ...conflicts,
            ...examConflicts,
            ...newSelectionConflicts,
          ];

          results.add(
            ValidationResult(
              courseCode: courseCode,
              sectionId: sectionId,
              sectionType: sectionType,
              courseTitle: course.courseTitle,
              canBeAdded: allConflicts.isEmpty,
              conflicts: allConflicts,
            ),
          );
        }
      }

      setState(() {
        _validationResults = results;
        _isValidating = false;
      });
    } catch (e) {
      setState(() {
        _isValidating = false;
      });
      if (mounted) {
        ToastService.showError('Error validating courses: $e');
      }
    }
  }

  void _clearSelection() {
    setState(() {
      _selectedSections.clear();
      _validationResults.clear();
      _safeCourseResults.clear();
      _filteredSafeCourseResults.clear();
      _safeCourseSearchQuery = '';
    });
  }

  void _filterSafeCourseResults() {
    setState(() {
      _filteredSafeCourseResults =
          _safeCourseResults.where((result) {
            return _safeCourseSearchQuery.isEmpty ||
                result.courseCode.toLowerCase().contains(
                  _safeCourseSearchQuery.toLowerCase(),
                ) ||
                result.courseTitle.toLowerCase().contains(
                  _safeCourseSearchQuery.toLowerCase(),
                ) ||
                result.instructors.any(
                  (instructor) => instructor.toLowerCase().contains(
                    _safeCourseSearchQuery.toLowerCase(),
                  ),
                );
          }).toList();
    });
  }

  Future<void> _checkAllCourses() async {
    setState(() {
      _isCheckingAll = true;
      _safeCourseResults.clear();
      _validationResults.clear();
    });

    try {
      final List<SafeCourseResult> safeCourses = [];
      final courseIndex = {for (final c in _availableCourses) c.courseCode: c};

      var sinceYield = 0;
      for (final course in _availableCourses) {
        if (++sinceYield >= 64) {
          sinceYield = 0;
          await Future<void>.delayed(Duration.zero);
          if (!mounted) return;
        }
        final safeCombination = ClashDetector.findSafeCombination(
          course,
          _currentTimetableSections,
          _availableCourses,
          courseIndex,
        );
        if (safeCombination != null) {
          // Get additional info for display
          final List<String> instructors = [];
          final List<String> rooms = [];
          final List<String> scheduleEntries = [];

          for (final entry in safeCombination.entries) {
            final sectionType = entry.key;
            final sectionId = entry.value;
            final section = course.sections.firstWhere(
              (s) => s.sectionId == sectionId,
            );

            if (section.instructor.isNotEmpty &&
                !instructors.contains(section.instructor)) {
              instructors.add(section.instructor);
            }
            if (section.room.isNotEmpty && !rooms.contains(section.room)) {
              rooms.add(section.room);
            }

            for (final scheduleEntry in section.schedule) {
              final days = scheduleEntry.days.map(_getDayName).join('/');
              final hours = scheduleEntry.hours
                  .map((h) => TimeSlotInfo.getHourSlotName(h))
                  .join(', ');
              scheduleEntries.add(
                '${ClashDetector.getSectionTypeName(sectionType)}: $days: $hours',
              );
            }
          }

          safeCourses.add(
            SafeCourseResult(
              courseCode: course.courseCode,
              courseTitle: course.courseTitle,
              safeCombination: safeCombination,
              instructors: instructors,
              rooms: rooms,
              scheduleDescription: scheduleEntries.join(' | '),
              course: course,
            ),
          );
        }
      }

      setState(() {
        _safeCourseResults = safeCourses;
        _filteredSafeCourseResults = safeCourses;
        _isCheckingAll = false;
      });

      if (safeCourses.isEmpty) {
        if (mounted) {
          ToastService.showInfo(
            'No courses found that can be safely added without conflicts',
          );
        }
      }
    } catch (e) {
      setState(() {
        _isCheckingAll = false;
      });
      if (mounted) {
        ToastService.showError('Error checking courses: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.swap_horiz_rounded,
          title: 'Add/Swap Courses',
          subtitle: 'Search & validate sections',
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.addSwap)],
      ),
      body:
          _isLoading
              ? const CourseListSkeleton()
              : isMobile
              ? _buildMobileLayout()
              : _buildDesktopLayout(),
    );
  }

  Widget _buildMobileLayout() {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          TabBar(
            tabs: [
              Tab(
                icon: Icon(
                  Icons.schedule,
                  size: ResponsiveService.getAdaptiveIconSize(context, 20),
                ),
                text: 'Current',
              ),
              Tab(
                icon: Icon(
                  Icons.add_circle_outline,
                  size: ResponsiveService.getAdaptiveIconSize(context, 20),
                ),
                text: 'Add/Swap',
              ),
            ],
            labelColor: Theme.of(context).colorScheme.primary,
            unselectedLabelColor:
                Theme.of(context).colorScheme.onSurfaceVariant,
            indicatorColor: Theme.of(context).colorScheme.primary,
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildCurrentCoursesSection(),
                _buildNewCoursesSection(),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout() {
    return Row(
      children: [
        // Current courses section
        Expanded(flex: 1, child: _buildCurrentCoursesSection()),
        const VerticalDivider(width: 1),
        // New courses selection section
        Expanded(flex: 1, child: _buildNewCoursesSection()),
      ],
    );
  }

  /// The column label on desktop, where the two panes sit side by side and
  /// neither has a tab naming it.
  Widget _sectionHeader(IconData icon, String title) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    color: Theme.of(
      context,
    ).colorScheme.surfaceContainerHighest.withValues(alpha: 0.5),
    child: Row(
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
        ),
      ],
    ),
  );

  Widget _buildCurrentCoursesSection() {
    // Group selected sections by course code
    final currentCourses = <String, List<SelectedSection>>{};
    for (final selectedSection in _currentTimetableSections) {
      currentCourses
          .putIfAbsent(selectedSection.courseCode, () => [])
          .add(selectedSection);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Desktop only. The two columns need labelling; on a phone the tab is
        // already called "Current" and the app bar already says Add/Swap
        // Courses, so this banner said the same thing a third time and cost a
        // whole course card of height doing it.
        if (!ResponsiveService.isMobile(context))
          _sectionHeader(Icons.schedule, 'Current Timetable'),
        Expanded(
          child:
              currentCourses.isEmpty
                  ? const EmptyStateWidget(
                    icon: Icons.library_books_outlined,
                    title: 'No courses in current timetable',
                    subtitle: 'Add courses to your timetable first',
                  )
                  : Builder(
                    builder: (context) {
                      final courseByCode = {
                        for (final c in widget.availableCourses)
                          c.courseCode: c,
                      };
                      return ListView.builder(
                        padding: EdgeInsets.fromLTRB(
                          16,
                          16,
                          16,
                          ResponsiveService.isMobile(context) ? 100 : 16,
                        ),
                        itemCount: currentCourses.length,
                        itemBuilder: (context, index) {
                          final courseCode = currentCourses.keys.elementAt(
                            index,
                          );
                          final selectedSections = currentCourses[courseCode]!;

                          // Find course title from available courses
                          final course =
                              courseByCode[courseCode] ??
                              Course(
                                courseCode: courseCode,
                                courseTitle: 'Unknown Course',
                                lectureCredits: 0,
                                practicalCredits: 0,
                                totalCredits: 0,
                                sections: [],
                              );

                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                courseCode,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              Text(
                                course.courseTitle,
                                style: const TextStyle(fontSize: 14),
                              ),
                              const SizedBox(height: 8),
                              // Show all selected sections for this course
                              ...selectedSections.map((selectedSection) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _getSectionTypeColor(
                                            context,
                                            selectedSection.section.type,
                                          ),
                                          borderRadius:
                                              AppDesign.chipBorderRadius(
                                                context,
                                              ),
                                        ),
                                        child: Text(
                                          selectedSection.section.type.name,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color:
                                                Theme.of(
                                                  context,
                                                ).colorScheme.onPrimary,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        // No "Section" prefix: the badge to the
                                        // left already says which component this
                                        // is, and the word repeated down every
                                        // row pushed the instructor off the edge.
                                        child: Text(
                                          '${selectedSection.sectionId}${selectedSection.section.instructor.isNotEmpty ? ' · ${selectedSection.section.instructor}' : ''}',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color:
                                                Theme.of(
                                                  context,
                                                ).colorScheme.onSurfaceVariant,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                              // Show exam information if available
                              // A bordered, filled box inside a bordered card,
                              // captioned "Exams" above two rows that already
                              // say MS and CE. The rows carry their own labels,
                              // so a hairline is enough to separate them.
                              if (course.midSemExam != null ||
                                  course.endSemExam != null) ...[
                                const SizedBox(height: 8),
                                Divider(
                                  height: 1,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.outline.withValues(alpha: 0.2),
                                ),
                                const SizedBox(height: 8),
                                if (course.midSemExam != null) ...[
                                  _buildCompactExamInfo(
                                    'Mid-Sem',
                                    course.midSemExam!,
                                  ),
                                  if (course.endSemExam != null)
                                    const SizedBox(height: 4),
                                ],
                                if (course.endSemExam != null)
                                  _buildCompactExamInfo(
                                    'Comprehensive',
                                    course.endSemExam!,
                                  ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
        ),
      ],
    );
  }

  Color _getSectionTypeColor(BuildContext context, SectionType type) {
    final scheme = Theme.of(context).colorScheme;
    switch (type) {
      case SectionType.L:
        return scheme.primary;
      case SectionType.P:
        return AppDesign.warning(context);
      case SectionType.T:
        return AppDesign.success(context);
    }
  }

  Widget _buildNewCoursesSection() {
    final isMobile = ResponsiveService.isMobile(context);
    return Column(
      children: [
        if (!isMobile)
          _sectionHeader(Icons.add_circle_outline, 'Add/Swap Courses'),
        // Search and filters
        Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            isMobile ? 8 : 16,
            16,
            isMobile ? 8 : 16,
          ),
          child: Column(
            children: [
              SearchFilterWidget(
                onSearchChanged: (query, filters) {
                  _searchQuery = query;
                  _includeSectionless = filters['includeSectionless'] == true;
                  _filterCourses();
                },
              ),
              const SizedBox(height: 12),
              // One compact row on a phone. These three were stacked
              // full-width, which put ~340 logical pixels of chrome above the
              // first course — the list is what the screen is for, and it
              // started below the fold.
              if (isMobile)
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed:
                            _isCheckingAll
                                ? null
                                : () {
                                  ResponsiveService.triggerMediumFeedback(
                                    context,
                                  );
                                  _checkAllCourses();
                                },
                        icon:
                            _isCheckingAll
                                ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.checklist, size: 16),
                        label: Text(
                          _isCheckingAll ? 'Checking…' : 'Check all',
                          style: const TextStyle(fontSize: 13),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Only worth a slot once there is a selection to clear;
                    // a permanently greyed button is just a smaller list.
                    if (_selectedSections.isNotEmpty) ...[
                      IconButton(
                        onPressed: () {
                          ResponsiveService.triggerSelectionFeedback(context);
                          _clearSelection();
                        },
                        icon: const Icon(Icons.clear, size: 18),
                        tooltip: 'Clear selection',
                        visualDensity: VisualDensity.compact,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Expanded(
                      child: FilledButton.icon(
                        onPressed:
                            _isValidating
                                ? null
                                : () {
                                  ResponsiveService.triggerMediumFeedback(
                                    context,
                                  );
                                  _validateSelection();
                                },
                        icon:
                            _isValidating
                                ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                                : const Icon(Icons.verified_user, size: 16),
                        label: Text(
                          _isValidating ? 'Checking…' : 'Validate',
                          style: const TextStyle(fontSize: 13),
                        ),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                // Check All button
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed:
                        _isCheckingAll
                            ? null
                            : () {
                              ResponsiveService.triggerMediumFeedback(context);
                              _checkAllCourses();
                            },
                    icon:
                        _isCheckingAll
                            ? SizedBox(
                              width: ResponsiveService.getAdaptiveIconSize(
                                context,
                                16,
                              ),
                              height: ResponsiveService.getAdaptiveIconSize(
                                context,
                                16,
                              ),
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                            : Icon(
                              Icons.checklist,
                              size: ResponsiveService.getAdaptiveIconSize(
                                context,
                                18,
                              ),
                            ),
                    label: Text(
                      _isCheckingAll ? 'Checking All Courses...' : 'Check All',
                    ),
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.secondary,
                      foregroundColor:
                          Theme.of(context).colorScheme.onSecondary,
                      minimumSize: Size(
                        double.infinity,
                        ResponsiveService.getTouchTargetSize(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                // Action buttons - responsive layout
                ResponsiveService.buildResponsive(
                  context,
                  mobile: const SizedBox.shrink(),
                  tablet: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              _selectedSections.isEmpty
                                  ? null
                                  : () {
                                    ResponsiveService.triggerSelectionFeedback(
                                      context,
                                    );
                                    _clearSelection();
                                  },
                          icon: Icon(
                            Icons.clear,
                            size: ResponsiveService.getAdaptiveIconSize(
                              context,
                              18,
                            ),
                          ),
                          label: const Text('Clear Selection'),
                          style: OutlinedButton.styleFrom(
                            minimumSize: Size(
                              0,
                              ResponsiveService.getTouchTargetSize(context),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: ResponsiveService.getAdaptiveSpacing(
                          context,
                          12,
                        ),
                      ),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed:
                              _isValidating
                                  ? null
                                  : () {
                                    ResponsiveService.triggerMediumFeedback(
                                      context,
                                    );
                                    _validateSelection();
                                  },
                          icon:
                              _isValidating
                                  ? SizedBox(
                                    width:
                                        ResponsiveService.getAdaptiveIconSize(
                                          context,
                                          16,
                                        ),
                                    height:
                                        ResponsiveService.getAdaptiveIconSize(
                                          context,
                                          16,
                                        ),
                                    child: const CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : Icon(
                                    Icons.verified_user,
                                    size: ResponsiveService.getAdaptiveIconSize(
                                      context,
                                      18,
                                    ),
                                  ),
                          label: Text(
                            _isValidating
                                ? 'Validating...'
                                : 'Validate Selection',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.primary,
                            foregroundColor:
                                Theme.of(context).colorScheme.onPrimary,
                            minimumSize: Size(
                              0,
                              ResponsiveService.getTouchTargetSize(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  desktop: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed:
                              _selectedSections.isEmpty
                                  ? null
                                  : _clearSelection,
                          icon: const Icon(Icons.clear),
                          label: const Text('Clear Selection'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _isValidating ? null : _validateSelection,
                          icon:
                              _isValidating
                                  ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                  : const Icon(Icons.verified_user),
                          label: Text(
                            _isValidating
                                ? 'Validating...'
                                : 'Validate Selection',
                          ),
                          style: FilledButton.styleFrom(
                            backgroundColor:
                                Theme.of(context).colorScheme.primary,
                            foregroundColor:
                                Theme.of(context).colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        // Course selection, validation results, or safe course results
        Expanded(
          child:
              _safeCourseResults.isNotEmpty
                  ? _buildSafeCourseResults()
                  : _validationResults.isNotEmpty
                  ? _buildValidationResults()
                  : _buildCourseSelection(),
        ),
      ],
    );
  }

  Widget _buildCourseSelection() {
    return ListView.builder(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        ResponsiveService.isMobile(context) ? 100 : 16,
      ),
      itemCount: _filteredCourses.length,
      itemBuilder: (context, index) {
        final course = _filteredCourses[index];
        final courseSelections = _selectedSections[course.courseCode] ?? {};
        final hasSelections = courseSelections.isNotEmpty;

        // Group sections by type
        final Map<SectionType, List<Section>> sectionsByType = {};
        for (final section in course.sections) {
          sectionsByType.putIfAbsent(section.type, () => []).add(section);
        }

        // Check completion status
        final availableSectionTypes = sectionsByType.keys.toSet();
        final selectedSectionTypes = courseSelections.keys.toSet();
        final isCompleteSelection = availableSectionTypes.every(
          (type) => selectedSectionTypes.contains(type),
        );
        final missingSectionTypes = availableSectionTypes.difference(
          selectedSectionTypes,
        );

        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: TabulrSurface(
            level:
                hasSelections
                    ? TabulrSurfaceLevel.raised
                    : TabulrSurfaceLevel.panel,
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              title: Text(
                course.courseCode,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(course.courseTitle),
                  if (hasSelections) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Selected: ${courseSelections.entries.map((e) => '${e.key.name}:${e.value}').join(', ')}',
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            isCompleteSelection
                                ? AppDesign.success(context)
                                : Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (missingSectionTypes.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Still needed: ${missingSectionTypes.map((t) => ClashDetector.getSectionTypeName(t)).join(', ')}',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppDesign.warning(context),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
              trailing:
                  isCompleteSelection
                      ? Icon(
                        Icons.check_circle,
                        color: AppDesign.success(context),
                      )
                      : hasSelections
                      ? Icon(Icons.warning, color: AppDesign.warning(context))
                      : const Icon(Icons.radio_button_unchecked),
              children: [
                // Show exam information first
                if (course.midSemExam != null || course.endSemExam != null)
                  Container(
                    margin: const EdgeInsets.all(16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest
                          .withValues(alpha: 0.3),
                      borderRadius: AppDesign.cardBorderRadius(context),
                      border: Border.all(
                        color: Theme.of(
                          context,
                        ).colorScheme.outline.withValues(alpha: 0.2),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.schedule_outlined,
                              size: 16,
                              color:
                                  Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Exam Schedule',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13,
                                color:
                                    Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (course.midSemExam != null) ...[
                          _buildExamInfo('Mid-Sem', course.midSemExam!),
                          if (course.endSemExam != null)
                            const SizedBox(height: 4),
                        ],
                        if (course.endSemExam != null)
                          _buildExamInfo('Comprehensive', course.endSemExam!),
                      ],
                    ),
                  ),
                // Then show sections
                ...sectionsByType.entries.map((typeEntry) {
                  final sectionType = typeEntry.key;
                  final sections = typeEntry.value;
                  final selectedSectionId = courseSelections[sectionType];

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        child: Row(
                          children: [
                            Text(
                              '${ClashDetector.getSectionTypeName(sectionType)} Sections',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (selectedSectionId != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  borderRadius: AppDesign.chipBorderRadius(
                                    context,
                                  ),
                                ),
                                child: Text(
                                  'Selected: $selectedSectionId',
                                  style: TextStyle(
                                    color:
                                        Theme.of(context).colorScheme.onPrimary,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ] else ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.outline.withValues(alpha: 0.2),
                                  borderRadius: AppDesign.chipBorderRadius(
                                    context,
                                  ),
                                  border: Border.all(
                                    color: Theme.of(context).colorScheme.outline
                                        .withValues(alpha: 0.5),
                                  ),
                                ),
                                child: Text(
                                  'Choose one',
                                  style: TextStyle(
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      ...sections.map((section) {
                        final isSelected =
                            selectedSectionId == section.sectionId;

                        return ListTile(
                          title: Text('Section ${section.sectionId}'),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (section.instructor.isNotEmpty)
                                Text('Instructor: ${section.instructor}'),
                              Text(
                                'Schedule: ${_formatSchedule(section.schedule)}',
                              ),
                            ],
                          ),
                          leading: Radio<String>(
                            value: section.sectionId,
                            // ignore: deprecated_member_use
                            groupValue: selectedSectionId,
                            // ignore: deprecated_member_use
                            onChanged: (value) {
                              setState(() {
                                if (value != null) {
                                  _selectedSections.putIfAbsent(
                                        course.courseCode,
                                        () => {},
                                      )[sectionType] =
                                      value;
                                } else {
                                  _selectedSections[course.courseCode]?.remove(
                                    sectionType,
                                  );
                                  if (_selectedSections[course.courseCode]
                                          ?.isEmpty ==
                                      true) {
                                    _selectedSections.remove(course.courseCode);
                                  }
                                }
                                _validationResults
                                    .clear(); // Clear previous validation
                              });
                            },
                          ),
                          onTap: () {
                            setState(() {
                              if (isSelected) {
                                _selectedSections[course.courseCode]?.remove(
                                  sectionType,
                                );
                                if (_selectedSections[course.courseCode]
                                        ?.isEmpty ==
                                    true) {
                                  _selectedSections.remove(course.courseCode);
                                }
                              } else {
                                _selectedSections.putIfAbsent(
                                      course.courseCode,
                                      () => {},
                                    )[sectionType] =
                                    section.sectionId;
                              }
                              _validationResults
                                  .clear(); // Clear previous validation
                            });
                          },
                        );
                      }),
                      const Divider(height: 1),
                    ],
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildExamInfo(String examType, ExamSchedule exam) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: examType == 'Mid-Sem' ? scheme.tertiary : scheme.error,
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          child: Text(
            examType,
            style: TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: scheme.onTertiary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${_formatDate(exam.date)} - ${TimeSlotInfo.getTimeSlotName(exam.timeSlot, campus: CampusService.campusId)}',
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildCompactExamInfo(String examType, ExamSchedule exam) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
          decoration: BoxDecoration(
            color: examType == 'Mid-Sem' ? scheme.tertiary : scheme.error,
            borderRadius: AppDesign.chipBorderRadius(context),
          ),
          child: Text(
            examType == 'Mid-Sem' ? 'MS' : 'CE',
            style: TextStyle(
              fontSize: ResponsiveService.clampedFontSize(context, 8),
              fontWeight: FontWeight.bold,
              color: scheme.onTertiary,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            '${_formatDate(exam.date)} - ${TimeSlotInfo.getTimeSlotName(exam.timeSlot, campus: CampusService.campusId)}',
            style: const TextStyle(fontSize: 10),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  String _formatDate(DateTime date) => formatDayMonthYear(date);

  Widget _buildSafeCourseResults() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            children: [
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: () {
                    setState(() {
                      _safeCourseResults.clear();
                    });
                  },
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('Back to Course Selection'),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: AppDesign.cardBorderRadius(context),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.check_circle,
                      color: Theme.of(context).colorScheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Found ${_safeCourseResults.length} courses that can be safely added',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color:
                              Theme.of(context).colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                onChanged: (query) {
                  _safeCourseSearchQuery = query;
                  _filterSafeCourseResults();
                },
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  context,
                  hint: 'Search safe courses...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon:
                      _safeCourseSearchQuery.isNotEmpty
                          ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              setState(() {
                                _safeCourseSearchQuery = '';
                                _filteredSafeCourseResults = _safeCourseResults;
                              });
                            },
                          )
                          : null,
                ),
              ),
              if (_filteredSafeCourseResults.length !=
                  _safeCourseResults.length) ...[
                const SizedBox(height: 8),
                Text(
                  'Showing ${_filteredSafeCourseResults.length} of ${_safeCourseResults.length} safe courses',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        const Divider(),
        // Safe course results
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              ResponsiveService.isMobile(context) ? 100 : 16,
            ),
            itemCount: _filteredSafeCourseResults.length,
            itemBuilder: (context, index) {
              final result = _filteredSafeCourseResults[index];

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Course header
                      Row(
                        children: [
                          Icon(
                            Icons.school,
                            color: Theme.of(context).colorScheme.primary,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  result.courseCode,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                  ),
                                ),
                                Text(
                                  result.courseTitle,
                                  style: const TextStyle(fontSize: 14),
                                ),
                              ],
                            ),
                          ),
                          // Action button to add this combination
                          FilledButton.icon(
                            onPressed: () => _addSafeCombination(result),
                            icon: const Icon(Icons.add, size: 16),
                            label: const Text('Add'),
                            style: FilledButton.styleFrom(
                              backgroundColor:
                                  Theme.of(context).colorScheme.primary,
                              foregroundColor:
                                  Theme.of(context).colorScheme.onPrimary,
                              minimumSize: const Size(0, 32),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Safe combination details
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppDesign.success(
                            context,
                          ).withValues(alpha: 0.1),
                          borderRadius: AppDesign.cardBorderRadius(context),
                          border: Border.all(
                            color: AppDesign.success(
                              context,
                            ).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.check_circle,
                                  size: 16,
                                  color: AppDesign.success(context),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Safe Combination:',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppDesign.success(context),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Show sections in the combination
                            ...result.safeCombination.entries.map((entry) {
                              final sectionType = entry.key;
                              final sectionId = entry.value;
                              final section = result.course.sections.firstWhere(
                                (s) => s.sectionId == sectionId,
                              );

                              return Padding(
                                padding: const EdgeInsets.only(bottom: 6),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _getSectionTypeColor(
                                          context,
                                          sectionType,
                                        ),
                                        borderRadius:
                                            AppDesign.chipBorderRadius(context),
                                      ),
                                      child: Text(
                                        sectionType.name,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color:
                                              Theme.of(
                                                context,
                                              ).colorScheme.onPrimary,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Section $sectionId',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w500,
                                              fontSize: 13,
                                            ),
                                          ),
                                          if (section.instructor.isNotEmpty)
                                            Text(
                                              'Instructor: ${section.instructor}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color:
                                                    Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                              ),
                                            ),
                                          if (section.room.isNotEmpty)
                                            Text(
                                              'Room: ${section.room}',
                                              style: TextStyle(
                                                fontSize: 11,
                                                color:
                                                    Theme.of(context)
                                                        .colorScheme
                                                        .onSurfaceVariant,
                                              ),
                                            ),
                                          Text(
                                            'Schedule: ${_formatSchedule(section.schedule)}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color:
                                                  Theme.of(context)
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),

                      // Show exam information if available
                      if (result.course.midSemExam != null ||
                          result.course.endSemExam != null) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .surfaceContainerHighest
                                .withValues(alpha: 0.3),
                            borderRadius: AppDesign.cardBorderRadius(context),
                            border: Border.all(
                              color: Theme.of(
                                context,
                              ).colorScheme.outline.withValues(alpha: 0.2),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    Icons.schedule_outlined,
                                    size: 14,
                                    color:
                                        Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Exams',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 11,
                                      color:
                                          Theme.of(
                                            context,
                                          ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              if (result.course.midSemExam != null) ...[
                                _buildCompactExamInfo(
                                  'Mid-Sem',
                                  result.course.midSemExam!,
                                ),
                                if (result.course.endSemExam != null)
                                  const SizedBox(height: 3),
                              ],
                              if (result.course.endSemExam != null)
                                _buildCompactExamInfo(
                                  'Comprehensive',
                                  result.course.endSemExam!,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _addSafeCombination(SafeCourseResult result) {
    // Create SelectedSection objects from the safe combination
    final List<SelectedSection> newSections = [];
    for (final entry in result.safeCombination.entries) {
      final sectionId = entry.value;
      final section = result.course.sections.firstWhere(
        (s) => s.sectionId == sectionId,
      );

      newSections.add(
        SelectedSection(
          courseCode: result.courseCode,
          sectionId: sectionId,
          section: section,
        ),
      );
    }

    // Add to current timetable
    setState(() {
      _currentTimetableSections.addAll(newSections);
      _selectedSections[result.courseCode] = Map.from(result.safeCombination);
      _safeCourseResults.clear();
      _filteredSafeCourseResults.clear();
      _safeCourseSearchQuery = '';
    });

    // Notify parent widget about the timetable update
    if (widget.onTimetableUpdated != null) {
      widget.onTimetableUpdated!(_currentTimetableSections);
    }

    ToastService.showSuccess('${result.courseCode} added to your timetable!');
  }

  Widget _buildValidationResults() {
    return Column(
      children: [
        // Back to selection button
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: () {
                setState(() {
                  _validationResults.clear();
                });
              },
              icon: const Icon(Icons.arrow_back),
              label: const Text('Back to Course Selection'),
            ),
          ),
        ),
        const Divider(),
        // Validation results
        Expanded(
          child: ListView.builder(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              ResponsiveService.isMobile(context) ? 100 : 16,
            ),
            itemCount: _validationResults.length,
            itemBuilder: (context, index) {
              final result = _validationResults[index];

              return Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            result.canBeAdded
                                ? Icons.check_circle
                                : Icons.error,
                            color:
                                result.canBeAdded
                                    ? AppDesign.success(context)
                                    : AppDesign.danger(context),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${result.courseCode} - ${ClashDetector.getSectionTypeName(result.sectionType)} (${result.sectionId})',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 16,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        result.courseTitle,
                        style: const TextStyle(fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: (result.canBeAdded
                                  ? AppDesign.success(context)
                                  : AppDesign.danger(context))
                              .withValues(alpha: 0.1),
                          borderRadius: AppDesign.cardBorderRadius(context),
                          border: Border.all(
                            color: (result.canBeAdded
                                    ? AppDesign.success(context)
                                    : AppDesign.danger(context))
                                .withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              result.canBeAdded
                                  ? Icons.thumb_up
                                  : Icons.warning,
                              size: 16,
                              color:
                                  result.canBeAdded
                                      ? AppDesign.success(context)
                                      : AppDesign.danger(context),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                result.canBeAdded
                                    ? 'Can be safely added to timetable'
                                    : 'Has conflicts with existing courses',
                                style: TextStyle(
                                  color:
                                      result.canBeAdded
                                          ? AppDesign.success(context)
                                          : AppDesign.danger(context),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (result.conflicts.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text(
                          'Conflicts:',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        ...result.conflicts.map(
                          (conflict) => Padding(
                            padding: const EdgeInsets.only(left: 16, top: 4),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.schedule,
                                  size: 16,
                                  color: AppDesign.danger(context),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${_getDayName(conflict.day)} at ${conflict.time} - conflicts with ${conflict.conflictingCourse} (${conflict.conflictingSectionId})',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _formatSchedule(List<ScheduleEntry> schedule) {
    return schedule
        .map((entry) {
          final days = entry.days.map(_getDayName).join('/');
          final hours = entry.hours
              .map((h) => TimeSlotInfo.getHourSlotName(h))
              .join(', ');
          return '$days: $hours';
        })
        .join(' | ');
  }

  String _getDayName(DayOfWeek day) => getDayName(day, abbreviated: true);
}

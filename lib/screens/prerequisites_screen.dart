import 'package:flutter/material.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/tabulr_surface.dart';
import '../models/academic_record.dart';
import '../models/prerequisite.dart';
import '../models/prerequisite_status.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/debouncer.dart';
import '../utils/design_constants.dart';
import '../utils/course_code.dart';
import '../widgets/prerequisite_chain.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/command_palette.dart';
import '../utils/page_info_helper.dart';

class PrerequisitesScreen extends StatefulWidget {
  const PrerequisitesScreen({super.key});

  @override
  State<PrerequisitesScreen> createState() => _PrerequisitesScreenState();
}

class _PrerequisitesScreenState extends State<PrerequisitesScreen> {
  final PrerequisitesRepository _repository = PrerequisitesRepository();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Debouncer _searchDebounce = Debouncer(
    duration: const Duration(milliseconds: 220),
  );

  List<CoursePrerequisites> _initialCourses = [];
  List<CoursePrerequisites> _searchResults = [];
  bool _isSearching = false;
  bool _hasSearched = false;
  bool _isLoadingInitial = true;

  /// The course on screen, with the ones opened on the way to it underneath.
  final List<CoursePrerequisites> _trail = [];
  CoursePrerequisites? get _selectedCourse => _trail.lastOrNull;

  /// The whole catalogue, for following a chain past the course on screen.
  Map<String, CoursePrerequisites> _byCode = const {};

  /// Loaded alongside the catalogue rather than gating it — with no CGPA record
  /// the screen simply behaves as it always did.
  AcademicRecord _record = AcademicRecord.empty;

  @override
  void initState() {
    super.initState();
    _loadChains();
    final pending = CommandPaletteActions.takePendingCourseQuery();
    if (pending != null && pending.trim().isNotEmpty) {
      _searchController.text = pending.trim();
      _loadRecord();
      _performSearch(pending.trim());
      return;
    }
    _loadInitialCourses();
    _loadRecord();
  }

  Future<void> _loadRecord() async {
    final record = await AcademicRecordService().load();
    if (mounted) setState(() => _record = record);
  }

  Future<void> _loadChains() async {
    try {
      final all = await _repository.getAllCourses(limit: 1 << 30);
      if (!mounted) return;
      setState(() {
        _byCode = {for (final c in all) normalizeCourseCode(c.courseCode): c};
      });
    } catch (_) {
      // The list load reports the same failure; without this a course still
      // shows its own requirements.
    }
  }

  void _openCode(String code) => _selectCourse(
    _byCode[normalizeCourseCode(code)] ??
        CoursePrerequisites(
          courseCode: code,
          groups: const [],
          hasPrerequisites: false,
        ),
  );

  @override
  void dispose() {
    _searchDebounce.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  /// Bumped by every list load. The initial list and each keystroke's search
  /// write the same results; before the catalogue is cached they race, and an
  /// older one landing last showed results for text no longer in the box.
  int _loadSeq = 0;

  Future<void> _loadInitialCourses() async {
    final seq = ++_loadSeq;
    setState(() {
      _isLoadingInitial = true;
    });

    try {
      final courses = await _repository.getAllCourses(limit: 200);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _initialCourses = courses;
        _searchResults = courses;
        _isLoadingInitial = false;
        _isSearching = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _isLoadingInitial = false;
        _isSearching = false;
      });
      if (mounted) {
        ToastService.showError('Error loading courses: $e');
      }
    }
  }

  Future<void> _performSearch(String query) async {
    if (query.isEmpty) {
      if (_initialCourses.isNotEmpty) {
        setState(() {
          _searchResults = _initialCourses;
          _isSearching = false;
          _hasSearched = false;
          _trail.clear();
        });
      } else {
        _loadInitialCourses();
        setState(() {
          _hasSearched = false;
          _trail.clear();
        });
      }
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      _isSearching = true;
      _hasSearched = true;
    });

    try {
      final results = await _repository.searchCourses(query);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _searchResults = results;
        _isSearching = false;
        _isLoadingInitial = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _isSearching = false;
        _isLoadingInitial = false;
      });
      if (mounted) {
        ToastService.showError('Error searching: $e');
      }
    }
  }

  void _clearSearch() {
    _searchDebounce.cancel();
    _searchController.clear();
    if (_initialCourses.isNotEmpty) {
      setState(() {
        _searchResults = _initialCourses;
        _isSearching = false;
        _hasSearched = false;
        _trail.clear();
      });
    } else {
      _loadInitialCourses();
      setState(() {
        _hasSearched = false;
        _trail.clear();
      });
    }
    _searchFocusNode.unfocus();
  }

  void _selectCourse(CoursePrerequisites course) {
    setState(() {
      _trail.add(course);
    });
    _searchFocusNode.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.account_tree_rounded,
          title: 'Course Prerequisites',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.prerequisites),
        ],
      ),
      body: Column(
        children: [
          if (_selectedCourse == null) _buildSearchBar(theme, colorScheme),
          Expanded(child: _buildContent(theme, colorScheme)),
        ],
      ),
    );
  }

  Widget _buildSearchBar(ThemeData theme, ColorScheme colorScheme) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colorScheme.surface,
        border: Border(
          bottom: BorderSide(color: colorScheme.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Search for a Course',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          AppSearchField(
            controller: _searchController,
            focusNode: _searchFocusNode,
            hint:
                'Search by course code, name, or department (e.g., CS F111, CS, Biology)',
            onChanged: (value) {
              if (value.isNotEmpty) {
                _searchDebounce.run(() {
                  if (mounted) _performSearch(value);
                });
              } else {
                _clearSearch();
              }
            },
            onSubmitted: (value) {
              _searchDebounce.cancel();
              _performSearch(value);
            },
            onClear: _clearSearch,
          ),
          if (_isSearching)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Searching...',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildContent(ThemeData theme, ColorScheme colorScheme) {
    if (_selectedCourse != null) {
      return _buildCourseDetails(theme, colorScheme, _selectedCourse!);
    }

    if (_isLoadingInitial) {
      return const PrerequisitesSkeleton();
    }

    if (_isSearching) {
      return const PrerequisitesSkeleton(count: 3);
    }

    if (_searchResults.isEmpty && _hasSearched) {
      return _buildNoResults(theme, colorScheme);
    }

    return _buildSearchResults(theme, colorScheme);
  }

  Widget _buildNoResults(ThemeData theme, ColorScheme colorScheme) {
    return EmptyStateWidget(
      icon: Icons.search_off,
      title: 'No courses found',
      subtitle:
          'Try searching by course code (e.g., CS F111), department (CS, BIO), or course name.',
      actionLabel: 'Clear search',
      actionIcon: Icons.clear,
      onAction: _clearSearch,
    );
  }

  Widget _buildSearchResults(ThemeData theme, ColorScheme colorScheme) {
    return RefreshIndicator(
      onRefresh: _loadInitialCourses,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _searchResults.length,
        itemBuilder: (context, index) {
          final course = _searchResults[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: TabulrSurface(
              level: TabulrSurfaceLevel.panel,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                borderRadius: AppDesign.buttonBorderRadius(context),
                onTap: () => _selectCourse(course),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color:
                              course.hasPrerequisites
                                  ? colorScheme.primaryContainer
                                  : colorScheme.surfaceContainerHighest,
                          borderRadius: AppDesign.innerBorderRadius(context),
                        ),
                        child: Icon(
                          course.hasPrerequisites
                              ? Icons.link
                              : Icons.check_circle_outline,
                          color:
                              course.hasPrerequisites
                                  ? colorScheme.onPrimaryContainer
                                  : colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              course.courseCode,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              CoursesMasterService().getTitle(
                                course.courseCode,
                              ),
                              style: theme.textTheme.bodyMedium,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  course.hasPrerequisites
                                      ? Icons.check_circle
                                      : Icons.cancel,
                                  size: 14,
                                  color:
                                      course.hasPrerequisites
                                          ? AppDesign.success(context)
                                          : AppDesign.muted(context),
                                ),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    '${course.hasPrerequisites ? '${course.groups.length} prerequisite(s)' : 'No prerequisites'}'
                                    '${course.erpVariant != null ? ' · ERP lists different ones' : ''}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        Icons.chevron_right,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildCourseDetails(
    ThemeData theme,
    ColorScheme colorScheme,
    CoursePrerequisites course,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextButton.icon(
            onPressed: () => setState(() => _trail.removeLast()),
            icon: const Icon(Icons.arrow_back),
            label: Text(
              _trail.length > 1
                  ? 'Back to ${_trail[_trail.length - 2].courseCode}'
                  : 'Back to all courses',
            ),
          ),
          const SizedBox(height: 8),
          Text(course.courseCode, style: theme.textTheme.headlineSmall),
          Text(
            CoursesMasterService().getTitle(course.courseCode),
            style: theme.textTheme.titleMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          Text('What it needs', style: theme.textTheme.titleMedium),
          const SizedBox(height: 12),
          ..._buildSources(theme, colorScheme, course),
          ..._buildUnlocks(theme, course),
        ],
      ),
    );
  }

  /// Courses that name this one among their requirements.
  List<Widget> _buildUnlocks(ThemeData theme, CoursePrerequisites course) {
    final code = normalizeCourseCode(course.courseCode);
    final unlocks = [
      for (final c in _byCode.values)
        if (c.groups.any(
          (g) =>
              g.options.any((o) => normalizeCourseCode(o.courseCode) == code),
        ))
          c,
    ]..sort((a, b) => a.courseCode.compareTo(b.courseCode));
    if (unlocks.isEmpty) return const [];
    return [
      const SizedBox(height: 28),
      Text('What it opens up', style: theme.textTheme.titleMedium),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final c in unlocks)
            ActionChip(
              label: Text(
                '${c.courseCode} · ${CoursesMasterService().getTitle(c.courseCode)}',
              ),
              onPressed: () => _selectCourse(c),
            ),
        ],
      ),
    ];
  }

  /// The requirements, or both versions of them when the published list and the
  /// ERP disagree: side by side where there is room, stacked on a phone.
  List<Widget> _buildSources(
    ThemeData theme,
    ColorScheme colorScheme,
    CoursePrerequisites course,
  ) {
    final erp = course.erpVariant;
    if (erp == null) return _buildRequirements(theme, colorScheme, course);

    final published = _buildSource(
      theme,
      colorScheme,
      Icons.description_outlined,
      'Published list',
      'The prerequisite list BITS puts out',
      course,
    );
    final inErp = _buildSource(
      theme,
      colorScheme,
      Icons.dns_outlined,
      'ERP',
      'What the registration system has',
      erp,
    );

    return [
      _buildSourcesDifferNotice(theme, colorScheme),
      const SizedBox(height: 16),
      LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 720) {
            return Column(
              children: [published, const SizedBox(height: 16), inErp],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: published),
              const SizedBox(width: 24),
              Expanded(child: inErp),
            ],
          );
        },
      ),
    ];
  }

  Widget _buildSourcesDifferNotice(ThemeData theme, ColorScheme colorScheme) {
    final color = AppDesign.warning(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.compare_arrows, size: 20, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'BITS lists two different sets of prerequisites',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  "The published list and the ERP don't match for this course. "
                  'Check with the academic office (AUGSD) before you register.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSource(
    ThemeData theme,
    ColorScheme colorScheme,
    IconData icon,
    String name,
    String explanation,
    CoursePrerequisites course,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: colorScheme.primary),
            const SizedBox(width: 8),
            Text(
              name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          explanation,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 12),
        ..._buildRequirements(theme, colorScheme, course),
      ],
    );
  }

  List<Widget> _buildRequirements(
    ThemeData theme,
    ColorScheme colorScheme,
    CoursePrerequisites course,
  ) {
    return [
      _buildEligibilityBanner(theme, colorScheme, course),
      if (course.hasPrerequisites) ...[
        Text(
          course.courseCode,
          style: theme.textTheme.titleSmall?.copyWith(
            color: colorScheme.primary,
          ),
        ),
        const SizedBox(height: 2),
        PrerequisiteChain(
          // A new course starts with its branches closed.
          key: ValueKey(course.courseCode),
          course: course,
          lookup: (code) => _byCode[normalizeCourseCode(code)],
          record: _record,
          onOpen: _openCode,
        ),
      ] else
        Text(
          'No prerequisites listed.',
          style: theme.textTheme.bodyLarge,
        ),
    ];
  }

  /// One-line verdict against the student's own record. Absent entirely when
  /// there's nothing to say — no record, or no prerequisites to check — so the
  /// screen doesn't grow a permanent empty strip.
  Widget _buildEligibilityBanner(
    ThemeData theme,
    ColorScheme colorScheme,
    CoursePrerequisites course,
  ) {
    final status = PrerequisiteStatus.of(course, _record);
    final met = status.isMet;
    if (met == null) return const SizedBox.shrink();

    final missing = status.outstanding.map((g) => g.label).join(', ');
    final color = met ? AppDesign.success(context) : colorScheme.error;

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                met ? Icons.task_alt : Icons.pending_outlined,
                size: 20,
                color: color,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  met
                      ? "You've met the prerequisites for this course."
                      : 'You still need $missing.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          if (status.concurrent.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Can be taken alongside: '
              '${status.concurrent.map((g) => g.label).join(', ')}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (status.unclear.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              'Check for yourself: the requirement type is unrecorded for '
              '${status.unclear.map((g) => g.label).join(', ')}.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Based on the grades in your CGPA calculator.',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

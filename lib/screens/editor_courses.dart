// ignore_for_file: invalid_use_of_protected_member
part of 'home_screen.dart';

/// The course browser beside the week, and its filters.
extension _EditorCourses on HomeScreenState {
  /// Loads the pools in the background, again when the profile's degree
  /// changes. On failure they stay as they are, which filters nothing.
  Future<void> loadElectivePools() async {
    final profile = await ProfileService().load();
    final branches = [
      // A second degree alone says nothing about the first one's courses.
      if ((profile.primaryBranch ?? '').isNotEmpty) ...[profile.primaryBranch, profile.secondaryBranch],
    ];
    final degree = branches.join('|');
    if (!mounted || degree == _poolsFor) return;
    _poolsFor = degree;
    try {
      final pools = await BranchStructureService().electivePoolsFor(branches);
      if (!mounted || degree != _poolsFor) return;
      setState(() {
        _electivePools = pools;
        // There is no such thing without a branch.
        if (branches.isEmpty) _lastFilters = _lastFilters.copyWith(electivePools: const {});
        _applyFilters();
      });
    } catch (e) {
      _poolsFor = null;
      SecureLogger.warning(
        'EDITOR',
        'Could not resolve elective pools (filter stays open)',
        {'error': e.toString()},
      );
    }
  }

  void _applyFilters() {
    final tt = currentTimetable;
    if (tt == null) return;
    filteredCourses = _lastFilters.apply(tt.availableCourses, _lastSearch, _electivePools);
  }

  /// Whether [course] can join the week as it is now. One on it already does.
  bool _fitsWeek(Course course) {
    final tt = currentTimetable!;
    final now = [tt.id, for (final s in tt.selectedSections) '${s.courseCode} ${s.sectionId}'].join('|');
    if (now != _fitFor) {
      _fitFor = now;
      _fitting.clear();
      _fit = ElectiveFit(core: const [], selected: tt.selectedSections, catalog: tt.availableCourses);
    }
    return _fitting[course.courseCode] ??=
        _fit!.isOnTimetable(course) || _fit!.blockedBy(course) == null;
  }

  Widget _buildFilters(VoidCallback? onPanelChanged) {
    final tt = currentTimetable!;
    final palette = CoursePalette.forSections(context, tt.selectedSections);
    final branch = ProfileService().cached.primaryBranch ?? '';
    return CourseFiltersPanel(
      filters: _lastFilters,
      count: coursesInBasis.length,
      touch: !ResponsiveService.isDesktop(context),
      amounts: {
        for (final c in tt.availableCourses)
          if (c.offersBasis(creditBasis) && CourseFilters.amountOf(c) > 0) CourseFilters.amountOf(c),
      }.toList()..sort(),
      amountLabel: creditBasis == CreditBasis.hours ? 'Credit hours' : 'Units',
      hasBranch: branch.isNotEmpty,
      onAddBranch: AppTools.of(AppTool.profile).isReachable ? () => openTool(AppTool.profile) : null,
      busy: {
        for (final s in tt.selectedSections)
          for (final slot in WeekShape.slotsOf(s.section)) slot: palette.colorFor(s.courseCode),
      },
      onChanged: (filters) {
        onSearchChanged(_lastSearch, filters);
        onPanelChanged?.call();
      },
      onDone: () {
        _filtersOpen = false;
        _coursePanel.value++;
        onPanelChanged?.call();
      },
    );
  }

  /// The credit-vs-credit-hours notice for this timetable. Same widget the
  /// generator shows, so the two places the choice is made explain it once.
  Widget _buildCreditBasisNotice() {
    final tt = currentTimetable!;
    return CreditBasisNotice(
      noticeId: tt.id,
      courses: tt.availableCourses,
      toggleHint:
          ResponsiveService.isDesktop(context)
              ? 'Set it with the Units / Credit hours toggle above the timetable'
              : 'Set it under Rules in the editor menu',
    );
  }

  Widget buildCoursesPanel({VoidCallback? onPanelChanged}) => ValueListenableBuilder(
    valueListenable: _coursePanel,
    builder: (_, _, _) => _courses(onPanelChanged),
  );

  Widget _courses(VoidCallback? onPanelChanged) {
    if (!_filtersOpen) _coveredCourses = null;
    final tt = currentTimetable!;
    Widget list() => ValueListenableBuilder(
              valueListenable: editor.avoidHours,
              builder: (context, avoid, _) => CoursesTabWidget(
              avoid: avoid,
              courses: coursesInBasis,
              whenEmpty: _whyNoCourses(onPanelChanged),
              query: _lastSearch,
              isHidden: _filtersOpen,
              allCourses: tt.availableCourses,
              selectedSections: tt.selectedSections,
              record: _academicRecord,
              projectCount: tt.projectCount,
              allowSectionClash: allowSectionClash,
              creditBasis: creditBasis,
              onRemoveBasis: (basis) {
                removeAllInBasis(basis);
                onPanelChanged?.call();
              },
              // A computer has it above the week.
              onClear: ResponsiveService.isDesktop(context) ? null : () {
                clearTimetable();
                onPanelChanged?.call();
              },
              onTrimToFit:
                  AppTools.of(AppTool.trimTimetable).isReachable
                      ? () => openTool(AppTool.trimTimetable)
                      : null,
              onProjectCountChanged: (count) {
                tt.projectCount = count;
                markUnsaved(true);
                onPanelChanged?.call();
              },
              onSectionToggle: (courseCode, sectionId, isSelected) {
                if (isSelected) {
                  removeSection(courseCode, sectionId);
                } else {
                  addSection(courseCode, sectionId);
                }
                onPanelChanged?.call();
              },
            ));
    final scheme = Theme.of(context).colorScheme;
    return PageStorage(bucket: _courseScroll, child: KeyedSubtree(
      key: PageStorageKey('course-panel-${tt.campus.code}-${tt.id}'),
      child: Material(
      color: scheme.surface,
      child: LayoutBuilder(builder: (context, panel) => Column(
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: panel.maxHeight * 0.5),
            child: ScrollCue(
              storageKey: const PageStorageKey('course-filters'),
              child: Column(children: [
                if (!_filtersOpen) _buildCreditBasisNotice(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                  child: KeyedSubtree(key: TutorialKeys.courseSearch, child: SearchFilterWidget(
                    searchFocus: _searchFocus,
                    initialQuery: _lastSearch,
                    filters: _lastFilters,
                    filtersOpen: _filtersOpen,
                    onToggleFilters: () {
                      _filtersOpen = !_filtersOpen;
                      _coursePanel.value++;
                      onPanelChanged?.call();
                    },
                    onSearchChanged: (query, filters) {
                      onSearchChanged(query, filters);
                      onPanelChanged?.call();
                    },
                  )),
                ),
              ]),
            ),
          ),
          Expanded(
            child: Stack(fit: StackFit.expand, children: [
            // Kept while hidden: made again, its page and its tab disagreed.
            Visibility(
              visible: !_filtersOpen,
              maintainState: true,
              child: _filtersOpen ? _coveredCourses ??= list() : list()),
            if (_filtersOpen) _buildFilters(onPanelChanged),
            ]),
          ),
          if (!_filtersOpen && ResponsiveService.isDesktop(context)) BuildActionsBar(onAddSwap: openAddSwap, onGenerate: openGenerator),
        ],
      )),
    )));
  }
}

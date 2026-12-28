part of 'acad_drives_screen.dart';

extension _DriveBrowser on _AcadDrivesScreenState {
  Widget _courseRow(AcadCourse course, {bool compact = false}) {
    final code = course.code;
    final starredCodes = UserSettingsService().starredCourses;
    return CourseRow(
      course: course,
      compact: compact,
      selected: code == _selectedCourse,
      starred: starredCodes.contains(code),
      onTap: () => _loadCourseFiles(code),
      onToggleStar:
          compact || code == unsortedCourseCode
              ? null
              : () => _toggleCourseStar(code),
    );
  }

  Widget _buildCoursesView() {
    final mobile = ResponsiveService.isMobile(context);
    if (_isLoading) return AcadDrivesSkeleton(grid: !mobile);
    if (_coursesFailed) {
      return DriveMessage(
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
      return DriveMessage(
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
    // A search covers every course, whichever department is open.
    final department = searching ? null : _department;
    final home = !searching && department == null;
    final enrolled =
        home ? courses.where(_isEnrolledCourse).toList() : const <AcadCourse>[];
    final starred =
        home
            ? courses
                .where((c) => !_isEnrolledCourse(c) && starredCodes.contains(c.code))
                .toList()
            : const <AcadCourse>[];
    final rest =
        searching
            ? courses
            : department != null
            ? courses.where((c) => departmentsOf(c).contains(department)).toList()
            : courses
                .where((c) => !_isEnrolledCourse(c) && !starredCodes.contains(c.code))
                .toList();
    // Over a thousand courses in one list is no way to find anything.
    final byDepartment = home && rest.length > 40;
    bool unsorted(AcadCourse c) => c.code == unsortedCourseCode;

    Widget section(List<AcadCourse> items) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver:
          mobile
              ? SliverList.separated(
                itemCount: items.length,
                itemBuilder: (_, i) => _courseRow(items[i]),
                separatorBuilder: (_, __) => const SizedBox(height: 6),
              )
              : SliverLayoutBuilder(
                builder: (context, box) {
                  // Rows as tall as their tallest course: a fixed height cut
                  // long names off.
                  final columns = (box.crossAxisExtent / 440).ceil();
                  return SliverList.separated(
                    itemCount: (items.length / columns).ceil(),
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder:
                        (_, row) => IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 8,
                            children: [
                              for (var c = 0; c < columns; c++)
                                Expanded(
                                  child:
                                      items.elementAtOrNull(row * columns + c) == null
                                          ? const SizedBox()
                                          : _courseRow(items[row * columns + c]),
                                ),
                            ],
                          ),
                        ),
                  );
                },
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
    final sortButton = AppSortButton(
      title: 'Sort courses',
      value: _courseSortOption,
      labels: driveCourseSortLabels,
      onChanged: _sortCourses,
    );
    final grouped = enrolled.isNotEmpty || starred.isNotEmpty;

    return RefreshIndicator(
      onRefresh: _refreshCourses,
      child: CustomScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (home)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Past papers, slides and notes shared by seniors, sorted by course.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          if (home && upcoming.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionHeader.group('Exams coming up'),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverList.separated(
                itemCount: upcoming.length,
                separatorBuilder: (_, __) => const SizedBox(height: 6),
                itemBuilder: (_, i) {
                  final (:code, :exam, :date, :today) = upcoming[i];
                  return ExamPapersRow(
                    code: code,
                    exam: exam,
                    date: date,
                    today: today,
                    papers: pyqLabel(_courseEntryFor(code)?.pastPapers),
                    onOpen: () => _loadCourseFiles(code, papers: true),
                    onSave: () => _saveExamPack(code, exam),
                  );
                },
              ),
            ),
          ],
          if (enrolled.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionHeader.group(
                'Your courses',
                key: TutorialKeys.acadDrivesYourCourses,
                trailing: sortButton,
              ),
            ),
            section(enrolled),
          ],
          if (starred.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: SectionHeader.group('Starred', trailing: sortButton),
            ),
            section(starred),
          ],
          if (byDepartment) ...[
            SliverToBoxAdapter(
              child: SectionHeader.group(
                'By department',
                caption: plural(rest.length, 'course'),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: DepartmentGrid(
                  // Yours are counted too: opening one shows them all.
                  departments: departmentCounts(
                    courses.where((c) => !unsorted(c)),
                  ),
                  onOpen: _openDepartment,
                ),
              ),
            ),
            const SliverPadding(padding: EdgeInsets.only(top: 8)),
            section(rest.where(unsorted).toList()),
          ] else ...[
            SliverToBoxAdapter(
              child: SectionHeader.group(
                searching
                    ? 'Matching courses'
                    : department != null
                    ? departmentName(department)
                    : grouped
                    ? 'All courses'
                    : 'Courses',
                caption: plural(rest.length, 'course'),
                trailing: sortButton,
              ),
            ),
            section(rest),
          ],
          const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
        ],
      ),
    );
  }

  Widget _buildCourseNavigator() {
    final department = _department;
    final courses =
        department == null
            ? _sortedCourses
            : [
              for (final c in _sortedCourses)
                if (departmentsOf(c).contains(department)) c,
            ];
    return Container(
      width: 280,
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

  Widget _buildBookmarksView() {
    if (_isLoadingFiles) {
      return const GenericListSkeleton(count: 8, itemHeight: 56);
    }
    if (_bookmarkedFiles.isEmpty) {
      return DriveMessage(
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
      return DriveMessage(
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
                    afterToggle: () => _removeBookmarkRow(file),
                  );
                },
              ),
            ),
          ),
        const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
      ],
    );
  }
}

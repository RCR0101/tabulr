part of 'command_palette.dart';

extension _PaletteSearch on _CommandPaletteState {
  void _tryQuery(String text) {
    _scope = PaletteScope.all;
    _controller.value = TextEditingValue(
      text: text, selection: TextSelection.collapsed(offset: text.length),
    );
    _filter(text);
    _focusNode.requestFocus();
  }

  List<CommandPaletteEntry> _examples() {
    final plan = widget.activePlan ?? CommandPaletteActions.savedTimetables
        .map((item) => item.timetable).whereType<Timetable>().firstOrNull;
    final code = plan?.selectedSections.firstOrNull?.courseCode;
    final examples = [
      if (plan != null) ...[
        ('classes today', 'See today’s weekly classes and rooms', Icons.calendar_today_outlined),
        ('free thu', 'Find free blocks on Thursday', Icons.event_available_outlined),
        if (code != null) ('room $code', 'Look up a classroom by course', Icons.place_outlined),
        ('exams', 'List your midsems and compres by date', Icons.event_note_outlined),
        if (code != null) ('instructor $code', 'Check who teaches your section', Icons.person_outline_rounded),
      ],
      ('prereqs ${code ?? "CS F211"}', 'Check course prerequisites', Icons.account_tree_outlined),
      if (AppDestinations.of(DrawerScreen.acadDrives).isVisible) ...[
        ('notes ${code ?? "CS F211"}', 'Find study material in Acad Drives', Icons.folder_open_outlined),
        ('pyq ${code ?? "CS F211"}', 'Find past papers', Icons.history_edu_outlined),
      ],
      if (AppTools.of(AppTool.electives).isReachable)
        ('huel fits', 'Find humanities electives that fit', Icons.school_outlined),
      ('? electives', 'Search guides and FAQs', Icons.help_outline_rounded),
    ];
    return [
      for (final (text, hint, icon) in examples)
        CommandPaletteEntry(
          label: text, subtitle: hint, icon: icon, category: CommandCategory.example,
          onSelect: () => _tryQuery(text),
        ),
    ];
  }

  Set<String> _profileDepartments() {
    const prefixes = {'A1':'CHE', 'A2':'CE', 'A3':'EEE', 'A4':'ME', 'A5':'PHA',
      'A7':'CS', 'A8':'INSTR', 'AA':'ECE', 'AB':'MF', 'AD':'MNC',
      'B1':'BIO', 'B2':'CHEM', 'B3':'ECON', 'B4':'MATH', 'B5':'PHY'};
    try {
      final profile = ProfileService().cached;
      return {for (final branch in [profile.primaryBranch, profile.secondaryBranch])
        if (prefixes[branch] case final department?) department};
    } catch (_) {
      return const {};
    }
  }

  bool _matchesScope(CommandPaletteEntry entry, PaletteScope scope) =>
      switch (scope) {
        PaletteScope.all => true,
        PaletteScope.actions =>
          entry.category == CommandCategory.action ||
              entry.category == CommandCategory.context,
        PaletteScope.guides => entry.category == CommandCategory.guide,
        PaletteScope.plansAndCourses =>
          entry.category == CommandCategory.plan ||
              entry.category == CommandCategory.course ||
              entry.category == CommandCategory.professor ||
              entry.category == CommandCategory.minor,
      };

  List<CommandPaletteEntry> _matchingCourseEntries(
    String query,
    PaletteScope scope,
  ) {
    if (scope != PaletteScope.all && scope != PaletteScope.plansAndCourses) {
      return const [];
    }
    final master = CoursesMasterService();
    if (!master.isLoaded) return const [];
    final raw = query.trim().toLowerCase();
    final papers = RegExp(r'\b(?:past\s+papers?|papers?|pyqs?)\b');
    final prereqs = RegExp(r'\bprereq(?:uisite)?s?\b');
    final notes = RegExp(r'\bnotes\b|^drives?\s+');
    final wantsNotes = notes.hasMatch(raw);
    final wantsPapers = papers.hasMatch(raw);
    final wantsPrereqs = prereqs.hasMatch(raw);
    final q = raw
        .replaceAll(papers, '')
        .replaceAll(notes, '')
        .replaceAll(prereqs, '')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
    if (raw.isNotEmpty && q.isEmpty) return const [];
    // Show cached courses lazily once the user types 2+ characters (or opens '@').
    if (q.length < 2 && scope != PaletteScope.plansAndCourses) {
      return const [];
    }
    final nav = Navigator.of(context);
    final offered = CourseDataService().cachedOfferingCodes;
    final departments = _profileDepartments();
    final matches = master.searchIndex.search(q, departments: departments, offered: offered);
    String? disambiguate(CourseMasterEntry course) {
      if (!matches.any((m) => m.code != course.courseCode &&
          master.get(m.code)?.title.toLowerCase() == course.title.toLowerCase())) { return null; }
      final dept = course.courseCode.split(' ').first;
      return [
        'Check department · $dept', CampusService.currentCampusDisplayName,
        if (departments.contains(dept)) 'Your branch',
        if (offered.contains(course.courseCode)) 'In timetable catalogue',
      ].join(' · ');
    }
    final canReadPapers = AppDestinations.of(DrawerScreen.acadDrives).isVisible;
    return [
      for (final hit in matches)
        if (master.get(hit.code) case final c?) ...[
          if ((!wantsPapers && !wantsNotes) || !canReadPapers)
            CommandPaletteEntry(
              id:
                  'course/${c.courseCode}/${wantsPrereqs ? "requirements" : "overview"}',
              score: hit.score + (wantsPrereqs ? 20 : 0),
              label:
                  wantsPrereqs
                      ? 'Prerequisites: ${c.courseCode}'
                      : '${c.courseCode} · ${c.title}',
              subtitle: disambiguate(c) ?? (
                  hit.approximate
                      ? (wantsPrereqs
                          ? 'Similar title · ${c.title}'
                          : 'Similar title · Open course')
                      : wantsPrereqs
                      ? c.title
                      : 'Sections, prerequisites, past semesters and papers'),
              icon: Icons.menu_book_outlined,
              category: CommandCategory.course,
              onSelect:
                  () => nav.push(
                    CourseScreen.route(
                      c.courseCode,
                      showRequirements: wantsPrereqs,
                    ),
                  ),
            ),
          if (canReadPapers && wantsNotes)
            CommandPaletteEntry(
              id: 'course/${c.courseCode}/notes',
              score: hit.score + 20,
              label: 'Notes and resources · ${c.courseCode}',
              subtitle: disambiguate(c) ?? c.title,
              icon: Icons.folder_open_outlined,
              category: CommandCategory.course,
              onSelect: () {
                AppShell.requestAcadCourse(c.courseCode);
                widget.onNavigate(DrawerScreen.acadDrives);
              },
            ),
          if (canReadPapers && !wantsNotes &&
              (wantsPapers || (!wantsPrereqs && hit.score >= 90)))
            CommandPaletteEntry(
              id: 'course/${c.courseCode}/papers',
              score: hit.score + (wantsPapers ? 20 : -10),
              label: 'Past papers: ${c.courseCode}',
              subtitle:
                  disambiguate(c) ?? (hit.approximate ? 'Similar title · ${c.title}' : c.title),
              icon: Icons.folder_outlined,
              category: CommandCategory.course,
              onSelect: () {
                AppShell.requestAcadCourse(c.courseCode, papers: true);
                widget.onNavigate(DrawerScreen.acadDrives);
              },
            ),
        ],
    ];
  }

  double _fuzzyScore(CommandPaletteEntry entry, String query) {
    if (entry.category == CommandCategory.professor) {
      query = query.replaceFirst(RegExp(r'^(prof|faculty|chamber) +'), '');
    }
    final label = entry.label.toLowerCase();
    final compactLabel = label.replaceAll(' ', '');
    final compactQuery = query.replaceAll(' ', '');
    final subtitle = (entry.subtitle ?? '').toLowerCase();
    final keywords = entry.keywords.map((k) => k.toLowerCase()).toList();
    final combined = '$label $subtitle ${keywords.join(' ')}';

    // Exact match
    if (label == query) return 100;

    // Prefix match
    if (label.startsWith(query) ||
        (compactQuery.length >= 3 && compactLabel.startsWith(compactQuery))) {
      return 90;
    }

    // Word-start match (e.g. "gen" matches "TT Generator")
    final words = label.split(RegExp(r'[\s/]+'));
    if (words.any((w) => w.startsWith(query))) return 80;

    // Acronym match (e.g. "ttg" matches "TT Generator", "fsl" matches "Free Slot Finder")
    if (words.length >= 2) {
      final acronym = words.map((w) => w.isNotEmpty ? w[0] : '').join();
      if (acronym.startsWith(query)) return 75;
    }

    // Exact or prefix match in guide/plan keywords
    if (keywords.any((k) => k == query)) return 72;

    if (label.contains(query)) return 65;

    if (keywords.any((k) => k.startsWith(query))) return 62;

    // Multi-word: all query words appear across label, subtitle, and keywords
    final queryWords = query.split(RegExp(r'\s+'));
    if (queryWords.length > 1 &&
        queryWords.every((qw) => combined.contains(qw))) {
      return 60;
    }

    // Subtitle & keyword contains
    if (subtitle.startsWith(query)) return 50;
    if (keywords.any((k) => k.contains(query))) return 45;
    if (subtitle.contains(query)) return 40;
    if (queryWords.length > 1 &&
        queryWords.every((qw) => subtitle.contains(qw))) {
      return 35;
    }

    // Don't match scattered letters across a whole help article.
    if (query.length >= 4 && queryWords.length == 1 && entry.category != CommandCategory.guide) {
      var qi = 0;
      for (var i = 0; i < label.length && qi < query.length; i++) {
        if (label[i] == query[qi]) qi++;
      }
      if (qi == query.length) return 20;
    }

    return 0;
  }
}

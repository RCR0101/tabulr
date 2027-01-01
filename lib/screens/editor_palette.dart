part of 'home_screen.dart';

extension _EditorPalette on HomeScreenState {
  void _preserveColours(List<SelectedSection> before, List<SelectedSection> after) {
    if (!mounted) return;
    final shared = context.getInheritedWidgetOfExactType<WeekStyle>();
    final picks = shared?.scope == editor.journal.store.scope
        ? shared?.colors : weekTools.currentState?.colors;
    CoursePalette.preserveOnEdit(context, before, after, choices: picks);
    // Registration does its own locking, and says so itself.
    if (!_registering) weekTools.currentState?.tellLocks(before, after);
  }

  /// Goes on to what the page was opened for, if not just the week. True when
  /// that is a repair or an hour, which the tour and old drafts shouldn't cover.
  bool _openWhatWasAsked() {
    final HomeScreen(:initialRepair, :initialHour, :openRegistration) = widget;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (openRegistration && currentTimetable!.selectedSections.isNotEmpty) _register();
      if (initialRepair != null) openAddSwap(replacing: true, repair: initialRepair);
      if (initialHour case (final day, final hour)) weekTools.currentState?.slot(day, hour);
    });
    return initialRepair != null || initialHour != null;
  }

  Future<void> _pickMissing(List<MissingPart> parts) async {
    final tt = currentTimetable!;
    final revision = editor.selectionRevision.value;
    final picked = await pickMissingParts(context, chosen: tt.selectedSections, parts: parts);
    if (picked == null || !mounted || tt != currentTimetable ||
        revision != editor.selectionRevision.value) {
      return;
    }
    editor.sectionShuffle(
      [...tt.selectedSections, ...picked],
      done: 'Added ${countParts([
        for (final p in parts)
          if (picked.any((s) => s.courseCode == p.course.courseCode && s.section.type == p.type)) p,
      ])}',
    );
  }

  Future<void> shareTimetable() async {
    if (!StudentFeature.sharing.enabled) {
      ToastService.showInfo('New shares are paused. Manage existing links from My timetables.');
      return;
    }
    final tt = currentTimetable;
    if (tt == null) return;
    if (!authService.isAuthenticated) {
      ToastService.showInfo('Sign in with Google to share timetables.');
      return;
    }
    if (tt.selectedSections.isEmpty) {
      ToastService.showWarning('Add some courses before sharing');
      return;
    }

    if (await chooseShare(context, tt) != true || !mounted || !StudentFeature.sharing.enabled) return;
    // The link shows what is saved. Saving here first also keeps this from
    // racing a save that is still under way.
    if ((hasUnsavedChanges || isSaving) && !await saveTimetable()) return;
    if (!mounted || currentTimetable != tt) return;
    // Assign a persistent shareId if this timetable doesn't have one yet
    if (tt.shareId == null) {
      try {
        await _setShareId(tt, TimetableSharingService().generateShareId());
      } catch (_) {
        ToastService.showError('Could not save the link. Review your timetable and try again.');
        return;
      }
    }

    final current = currentTimetable;
    if (!mounted || current == null || current.id != tt.id || current.shareId == null) return;
    await ShareTimetableDialog.show(
      context,
      current,
      onNewCode: (code) => _setShareId(
          currentTimetable?.id == current.id ? currentTimetable! : current, code),
    );
  }

  Future<void> _setShareId(Timetable tt, String id) async {
    final updated = tt.copyWith(shareId: () => id);
    await timetableService.saveTimetable(updated);
    if (mounted && currentTimetable == tt) editor.currentTimetable = updated;
  }

  void _history() {
    if (currentTimetable == null) return;
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) =>
        PlanHistoryScreen(editor:editor, repair:(target) => openAddSwap(replacing:true, repair:target))));
  }

  Widget _registrationAction() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
    child: FilledButton.tonalIcon(
      onPressed: _register,
      icon: const Icon(Icons.fact_check_outlined, size: 18),
      label: const Text('Registration'),
      style: AppButtonStyles.barAction,
    ),
  );

  void _register() {
    if (currentTimetable == null) return;
    // A cold deep link can arrive before the first config snapshot. The
    // route itself waits for access before creating a checklist.
    if (!_canRegister && !RegistrationAccess.instance.loading) return;
    _registering = true;
    Navigator.push(context, MaterialPageRoute<void>(
      builder: (_) => RegistrationScreen(editor:editor),
      settings: RouteSettings(name: AppRoutes.registrationPath(currentTimetable!.id)),
    ))
        .then((_) {
          _registering = false;
          weekTools.currentState?.reload();
        });
  }

  Future<void> _offerRecovery() async {
    final week = currentTimetable;
    if (week == null) return;
    final draft = (await editor.journal.entries('draft')).where(
        (d) => PlanJournal.snapshot(d.week) != PlanJournal.snapshot(week)).firstOrNull;
    if (draft == null || !await editor.journal.tellsOfDrafts()) return;
    if (!mounted || currentTimetable?.id != week.id || hasUnsavedChanges ||
        PlanJournal.snapshot(draft.week) == PlanJournal.snapshot(week)) { return; }
    ToastService.showWarning(
      'This timetable has changes that weren’t saved, from ${formatWhen(draft.at)}.',
      actionLabel: 'Review',
      onAction: () {
        if (mounted) _history();
      },
      // Versions & changes turns it back on.
      onNever: () => editor.journal.tellOfDrafts(false),
    );
  }

  void _showCommandPalette({String initialQuery = ''}) {
    CommandPalette.show(
      context,
      initialQuery: initialQuery,
      currentScreen: DrawerScreen.timetables,
      contextEntries: [
        CommandPaletteEntry(label:'Week preferences',subtitle:'Paint hours to avoid and pick course colours',
          icon:Icons.grid_on,category:CommandCategory.context,onSelect:()=>weekTools.currentState?.customize()),
        CommandPaletteEntry(label:'Keyboard shortcuts',subtitle:'Move between classes, remove one or change the view',
          icon:Icons.keyboard_outlined,category:CommandCategory.context,shortcut:'?',onSelect:_showShortcuts),
        if (_canRegister)
          CommandPaletteEntry(label:'Registration mode',subtitle:'Mark what you got on ERP or what is full, and test backups',
            icon:Icons.fact_check_outlined,category:CommandCategory.context,onSelect:_register),
        CommandPaletteEntry(label:'Versions & changes',subtitle:'Recover a draft, checkpoint or review changes',
          icon:Icons.history,category:CommandCategory.context,onSelect:_history),
        CommandPaletteEntry(
          label: 'Timetable Generator',
          subtitle: 'Auto-generate optimal timetables',
          icon: Icons.auto_awesome_mosaic,
          category: CommandCategory.context,
          onSelect: openGenerator,
        ),
        CommandPaletteEntry(
          label: 'Add courses',
          subtitle: 'Search every course and see it on your week',
          icon: Icons.swap_horiz,
          category: CommandCategory.context,
          onSelect: openAddSwap,
        ),
        CommandPaletteEntry(
          label: 'Add compulsory courses',
          subtitle: 'Your branch\'s core courses (CDCs)',
          icon: Icons.school,
          category: CommandCategory.context,
          onSelect: autoLoadCDCs,
        ),
        if ((currentTimetable?.selectedSections.isNotEmpty ?? false)) ...[
          CommandPaletteEntry(
            label: 'Replace a course',
            subtitle: 'A section is full, or a course has to go',
            icon: Icons.find_replace,
            category: CommandCategory.context,
            onSelect: () => openAddSwap(replacing: true),
          ),
          CommandPaletteEntry(
            label: 'Clear timetable',
            subtitle: 'Remove all courses from this timetable',
            icon: Icons.delete_sweep,
            category: CommandCategory.context,
            onSelect: clearTimetable,
          ),
        ],
        if (hasUnsavedChanges && !isSaving)
          CommandPaletteEntry(
            label: 'Save timetable',
            subtitle: 'Save current changes',
            icon: Icons.save,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.save(context),
            onSelect: saveTimetable,
          ),
        if (undoRedoService.canUndo)
          CommandPaletteEntry(
            label: 'Undo',
            subtitle: undoRedoService.undoDescription ?? 'Undo last change',
            icon: Icons.undo,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.undo(context),
            onSelect: undo,
          ),
        if (undoRedoService.canRedo)
          CommandPaletteEntry(
            label: 'Redo',
            subtitle: undoRedoService.redoDescription ?? 'Redo last change',
            icon: Icons.redo,
            category: CommandCategory.context,
            shortcut: PlatformShortcuts.redo(context),
            onSelect: redo,
          ),
        if (StudentFeature.sharing.enabled) CommandPaletteEntry(
          label: 'Share timetable',
          subtitle: 'Share via code',
          icon: Icons.share,
          category: CommandCategory.context,
          onSelect: shareTimetable,
        ),
        CommandPaletteEntry(
          label: 'Export as image',
          subtitle: 'Save timetable as PNG',
          icon: Icons.image,
          category: CommandCategory.context,
          onSelect:
              () => exportTimetableToPng(
                context,
                currentTimetable,
                timetableService,
              ),
        ),
        CommandPaletteEntry(
          label: 'Export to Calendar',
          subtitle: 'Save as .ics file',
          icon: Icons.calendar_today,
          category: CommandCategory.context,
          onSelect: () => exportTimetableToIcs(context, currentTimetable),
        ),
        CommandPaletteEntry(
          label: 'Sync to my calendar',
          subtitle: 'Subscribe so your calendar updates itself',
          icon: Icons.event_repeat_rounded,
          category: CommandCategory.context,
          onSelect: () => showLiveCalendarLink(context, currentTimetable),
        ),
        CommandPaletteEntry(
          label: 'Export timetable file',
          subtitle: 'Save as .tt file',
          icon: Icons.file_upload,
          category: CommandCategory.context,
          onSelect: () => exportTimetableToFile(context, currentTimetable),
        ),
        CommandPaletteEntry(
          label: 'Import timetable file',
          subtitle: 'Load from .tt file',
          icon: Icons.file_download,
          category: CommandCategory.context,
          onSelect: importFromTT,
        ),
      ],
      activePlan: currentTimetable,
      onRepair:
          (target, query) =>
              openAddSwap(replacing: true, repair: target, query: query),
      onFreeHour: (at) => weekTools.currentState?.slot(at.$1, at.$2),
      onNavigate: navigateToShellScreen,
      selectionLink: selectionLink,
      onToggleTheme: () => ThemeSelectorDialog.show(context),
      onReplayTour:
          () => TutorialService().showEditorTutorial(context, force: true),
      onSignOut: logout,
    );
  }
}

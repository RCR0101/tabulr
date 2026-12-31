part of 'home_screen.dart';

extension _EditorToolbar on HomeScreenState {
  Widget buildEditorTitle({required bool standalone}) {
    if (standalone) return AppDesign.appLogo(context, height: 32);

    final scheme = Theme.of(context).colorScheme;
    final compact = !ResponsiveService.isDesktop(context);
    // The Save button already says these three.
    final status = const {'Saving', 'Unsaved', 'Saved'}
            .contains(editor.saveStatus)
        ? null
        : editor.saveStatus;

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: currentTimetable!.name),
          if (!compact && status != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: Padding(
                padding: const EdgeInsets.only(left: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: scheme.error,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      status,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  /// A stray tap on a class's cross is easy on a phone, so it says what went.
  void _removeWithUndo(String courseCode, String sectionId) {
    removeSection(courseCode, sectionId);
    final revision = editor.selectionRevision.value;
    ToastService.showInfo(
      'Removed $courseCode $sectionId',
      actionLabel: 'Undo',
      onAction: () {
        // Something else has changed since: Undo would take that back instead.
        if (mounted && editor.selectionRevision.value == revision) undo();
      },
    );
  }

  List<PopupMenuEntry<String>> _exportEntries() {
    final files = [
      _menuRow('import_tt', Icons.file_download_outlined, 'Import .tt file'),
      _menuRow('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
    ];
    return [
      _menuRow('export_ics', Icons.calendar_today_outlined,
          'Export calendar (.ics)'),
      if (authService.isAuthenticated && !ConfigService().calendarFeedsOff)
        _menuRow('calendar_feed', Icons.event_repeat_rounded, 'Sync to my calendar'),
      _menuRow('export_png', Icons.image_outlined,
          'Export image (.png)'),
      const PopupMenuDivider(),
      ...files,
    ];
  }

  /// Everything about this timetable on a phone, in one sheet and in groups.
  Future<void> _showPhoneMenu() async {
    final tt = currentTimetable;
    if (tt == null) return;
    final chosen = await AppDialog.sheet<String>(
      context: context,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .88,
      ),
      builder: (sheet) {
        final theme = Theme.of(sheet);
        Widget heading(String text) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
          child: Text(
            text,
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        );
        Widget row(String value, IconData icon, String title, {Color? color}) =>
            ListTile(
              dense: true,
              minTileHeight: 46,
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(icon, size: 21, color: color),
              title: Text(title, style: TextStyle(fontSize: 15, color: color)),
              onTap: () => Navigator.pop(sheet, value),
            );
        final filled = tt.selectedSections.isNotEmpty;
        return StatefulBuilder(
          builder: (sheet, update) {
            Widget allow(TimetableBypass bypass, String title, bool on) =>
                SwitchListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                  title: Text(title, style: const TextStyle(fontSize: 15)),
                  value: on,
                  // Refused: it stays put, and the editor says why.
                  onChanged: (v) {
                    if (setBypassAllowed(bypass, v)) update(() {});
                  },
                );
            return SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (authService.isGuest)
                    row('sign_in', Icons.login_rounded, 'Sign in to keep this timetable'),
                  heading('This timetable'),
                  row('compulsory', Icons.school_outlined, 'Add compulsory courses'),
                  if (filled)
                    row('stats', Icons.insights_outlined, 'Timetable stats'),
                  row('preferences', Icons.grid_on_outlined, 'Week preferences'),
                  row('versions', Icons.history, 'Versions & changes'),
                  ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                    title: const Text('Rules'),
                    subtitle: Text('${[allowSectionClash, allowExamClash, allowCreditBypass].where((on) => on).length} overrides active'),
                    children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 6),
                    child: SegmentedButton<CreditBasis>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: CreditBasis.units,
                          label: Text('Units'),
                          tooltip: 'Units: 2025 batch and earlier',
                        ),
                        ButtonSegment(
                          value: CreditBasis.hours,
                          label: Text('Credit hours'),
                          tooltip: 'Credit hours: 2026 batch onwards',
                        ),
                      ],
                      selected: {creditBasis},
                      onSelectionChanged: (picked) {
                        setCreditBasis(picked.first);
                        update(() {});
                      },
                    ),
                  ),
                  allow(TimetableBypass.sectionClash, 'Allow section clashes', allowSectionClash),
                  allow(TimetableBypass.examClash, 'Allow exam clashes', allowExamClash),
                  allow(TimetableBypass.creditLimit, 'Allow going over the unit limit', allowCreditBypass),
                    ],
                  ),
                  heading('Share and export'),
                  if (authService.isAuthenticated &&
                      !ConfigService().calendarFeedsOff)
                    row('calendar_feed', Icons.event_repeat_rounded, 'Sync to my calendar'),
                  if (StudentFeature.sharing.enabled) row('share', Icons.ios_share_rounded, 'Share timetable'),
                  row('export_png', Icons.image_outlined, 'Export image'),
                  row('export_ics', Icons.calendar_today_outlined, 'Export calendar'),
                  row('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
                  heading('Import'),
                  row('import_tt', Icons.file_download_outlined, 'Import .tt file'),
                  heading('More'),
                  for (final info in AppTools.editorMenu)
                    row(info.tool.name, info.icon, info.label),
                  row('page_info', Icons.info_outline_rounded, 'About this editor'),
                  // Everyone else has these one page back, under More.
                  if (authService.isGuest) ...[
                    row('appearance', Icons.palette_outlined, 'Appearance'),
                  ],
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                    child: CampusSelectorWidget(
                      key: TutorialKeys.campusSelector,
                      confirmSwitch: () => confirmCampusSwitch(),
                      onCampusChanged: (campus) {
                        Navigator.pop(sheet);
                        onCampusChanged(campus);
                      },
                    ),
                  ),
                  if (filled)
                    row('clear', Icons.clear_all_rounded, 'Clear timetable',
                        color: theme.colorScheme.error),
                  const SizedBox(height: 12),
                ],
              ),
            );
          },
        );
      },
    );
    if (chosen != null && mounted) _handleEditorMenu(chosen);
  }

  void _handleEditorMenu(String value) {
    final tool = AppTools.byName(value);
    if (tool != null) {
      openTool(tool);
      return;
    }
    switch (value) {
      case 'preferences': weekTools.currentState?.customize(); break;
      case 'versions': _history(); break;
      case 'compulsory': autoLoadCDCs(); break;
      case 'stats': _showStatsSheet(context); break;
      case 'clear': clearTimetable(); break;
      case 'share':
        shareTimetable();
        break;
      case 'page_info':
        PageInfoHelper.show(context, PageInfoHelper.timetableCreator);
        break;
      case 'appearance':
        ThemeSelectorDialog.show(context);
        break;
      case 'import_tt':
        importFromTT();
        break;
      case 'export_tt':
        exportTimetableToFile(context, currentTimetable);
        break;
      case 'export_ics':
        exportTimetableToIcs(context, currentTimetable);
        break;
      case 'calendar_feed':
        showLiveCalendarLink(context, currentTimetable);
        break;
      case 'export_png':
        exportTimetableToPng(context, currentTimetable, timetableService);
        break;
      case 'sign_in':
        logout();
        break;
    }
  }

  List<Widget> buildCommonActions() {
    final isCompactLayout = !ResponsiveService.isDesktop(context);
    return [
      IconButton(
        key: TutorialKeys.commandPalette,
        icon: const Icon(Icons.search_rounded),
        onPressed: _showCommandPalette,
        tooltip: isCompactLayout
            ? 'Search actions'
            : 'Search actions  ·  ${PlatformShortcuts.commandPalette(context)}',
      ),
      if (!isCompactLayout) ...[
        IconButton(
          onPressed: undoRedoService.canUndo ? undo : null,
          icon: const Icon(Icons.undo_rounded),
          tooltip: 'Undo${undoRedoService.undoDescription == null ? '' : ': ${undoRedoService.undoDescription}'} '
              '(${PlatformShortcuts.undo(context)})',
        ),
        IconButton(
          onPressed: undoRedoService.canRedo ? redo : null,
          icon: const Icon(Icons.redo_rounded),
          tooltip: 'Redo${undoRedoService.redoDescription == null ? '' : ': ${undoRedoService.redoDescription}'} '
              '(${PlatformShortcuts.redo(context)})',
        ),
      ],
      if (_canRegister && !isCompactLayout && currentTimetable?.selectedSections.isNotEmpty == true)
        _registrationAction(),
      if (!isCompactLayout)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: FilledButton.icon(
            key: const ValueKey('editor-save'),
            onPressed: hasUnsavedChanges && !isSaving ? saveTimetable : null,
            icon:
                isSaving
                    ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                    : Icon(
                      hasUnsavedChanges ? Icons.save_outlined : Icons.check,
                      size: 17,
                    ),
            label: Text(
              isSaving
                  ? 'Saving'
                  : hasUnsavedChanges
                  ? 'Save'
                  : 'Saved',
            ),
            style: AppButtonStyles.barAction,
          ),
        ),
      if (!isCompactLayout) ...[
        CampusSelectorWidget(
          key: TutorialKeys.campusSelector,
          confirmSwitch: () => confirmCampusSwitch(),
          onCampusChanged: onCampusChanged,
        ),
        PopupMenuButton<String>(clipBehavior: Clip.antiAlias,
          icon: const Icon(Icons.download_rounded),
          tooltip: 'Export & calendar sync',
          onSelected: _handleEditorMenu,
          itemBuilder: (_) => _exportEntries(),
        ),
        if (StudentFeature.sharing.enabled) IconButton(
          key: TutorialKeys.shareButton,
          icon: const Icon(Icons.ios_share_rounded),
          onPressed: shareTimetable,
          tooltip: 'Share timetable',
        ),
      ],
      if (isCompactLayout)
        IconButton(
          key: TutorialKeys.toolsMenu,
          tooltip: 'Editor menu',
          icon: Badge(
            isLabelVisible:
                allowExamClash || allowSectionClash || allowCreditBypass,
            smallSize: 8,
            backgroundColor: Theme.of(context).colorScheme.error,
            child: const Icon(Icons.more_horiz_rounded),
          ),
          onPressed: _showPhoneMenu,
        )
      else PopupMenuButton<String>(clipBehavior: Clip.antiAlias,
        key: TutorialKeys.toolsMenu,
        icon: const Icon(Icons.more_horiz_rounded),
        tooltip: 'Editor menu',
        onSelected: _handleEditorMenu,
        itemBuilder:
            (context) => [
              _menuRow('preferences',Icons.grid_on_outlined,'Week preferences'),
              _menuRow('versions', Icons.history, 'Versions & changes'),
              _menuRow('page_info', Icons.info_outline_rounded, 'About this editor'),
              for (final info in AppTools.editorMenu)
                PopupMenuItem(
                  value: info.tool.name,
                  child: ListTile(
                    leading: Icon(info.icon),
                    title: Text(info.label),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              // Everyone else has these one page back, in the sidebar.
              if (authService.isGuest) ...[
                const PopupMenuDivider(),
                _menuRow('appearance', Icons.palette_outlined, 'Appearance'),
                _menuRow('sign_in', Icons.login_rounded, 'Sign in'),
              ],
              if (currentTimetable?.selectedSections.isNotEmpty ?? false) ...[
                const PopupMenuDivider(),
                _menuRow('clear', Icons.clear_all_rounded, 'Clear timetable',
                    color: Theme.of(context).colorScheme.error),
              ],
            ],
      ),
      const SizedBox(width: 6),
    ];
  }
}

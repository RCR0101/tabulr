part of 'home_screen.dart';

extension _EditorToolbar on HomeScreenState {
  Widget buildEditorTitle({required bool standalone}) {
    if (standalone) return AppDesign.appLogo(context, height: 32);

    final scheme = Theme.of(context).colorScheme;
    final compact = !ResponsiveService.isDesktop(context);
    final status = editor.saveStatus;
    final statusColor =
        isSaving || hasUnsavedChanges
            ? scheme.primary
            : AppDesign.success(context);

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: currentTimetable!.name),
          if (!compact)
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
                        color: statusColor,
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
          tooltip: undoRedoService.undoDescription ??
              'Undo (${PlatformShortcuts.undo(context)})',
        ),
        IconButton(
          onPressed: undoRedoService.canRedo ? redo : null,
          icon: const Icon(Icons.redo_rounded),
          tooltip: undoRedoService.redoDescription ??
              'Redo (${PlatformShortcuts.redo(context)})',
        ),
      ],
      if (!isCompactLayout && currentTimetable?.selectedSections.isNotEmpty == true)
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
          onSelected: (value) {
            switch (value) {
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
            }
          },
          itemBuilder:
              (context) => [
                _menuRow('export_ics', Icons.calendar_today_outlined, 'Export calendar (.ics)'),
                if (authService.isAuthenticated && !ConfigService().calendarFeedsOff)
                  _menuRow('calendar_feed', Icons.event_repeat_rounded, 'Live calendar link'),
                _menuRow('export_png', Icons.image_outlined, 'Export image (.png)'),
                const PopupMenuDivider(),
                _menuRow('import_tt', Icons.file_download_outlined, 'Import .tt file'),
                _menuRow('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
              ],
        ),
        IconButton(
          key: TutorialKeys.shareButton,
          icon: const Icon(Icons.ios_share_rounded),
          onPressed: shareTimetable,
          tooltip: 'Share timetable',
        ),
      ],
      PopupMenuButton<String>(clipBehavior: Clip.antiAlias,
        key: TutorialKeys.toolsMenu,
        icon: const Icon(Icons.more_horiz_rounded),
        tooltip: 'Editor menu',
        onSelected: (value) {
          final tool = AppTools.byName(value);
          if (tool != null) {
            openTool(tool);
            return;
          }
          switch (value) {
            case 'preferences': weekTools.currentState?.customize(); break;
            case 'register': _register(); break;
            case 'versions': _history(); break;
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
            case 'logout':
              logout();
              break;
            case 'github':
              openGitHub();
              break;
          }
        },
        itemBuilder:
            (context) => [
              if (isCompactLayout) ...[
                CampusSelectorWidget.menuEntry<String>(
                  context,
                  confirmSwitch: () => confirmCampusSwitch(),
                  onCampusChanged: onCampusChanged,
                ),
                _menuRow('share', Icons.ios_share_rounded, 'Share timetable'),
              ],
              _menuRow('preferences',Icons.grid_on_outlined,'Week preferences'),
              _menuRow('register', Icons.fact_check_outlined, 'Registration mode'),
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
              if (isCompactLayout) ...[
                const PopupMenuDivider(),
                _menuRow('import_tt', Icons.file_download_outlined, 'Import .tt file'),
                _menuRow('export_tt', Icons.file_upload_outlined, 'Export .tt file'),
                _menuRow('export_ics', Icons.calendar_today_outlined, 'Export calendar'),
                if (authService.isAuthenticated && !ConfigService().calendarFeedsOff)
                  _menuRow('calendar_feed', Icons.event_repeat_rounded, 'Live calendar link'),
                _menuRow('export_png', Icons.image_outlined, 'Export image'),
              ],
              const PopupMenuDivider(),
              _menuRow('appearance', Icons.palette_outlined, 'Appearance'),
              // Guests sign in the same way: leaving guest mode opens the
              // sign-in page.
              if (authService.isAuthenticated || authService.isGuest)
                PopupMenuItem(
                  value: 'logout',
                  child: ListTile(
                    leading: Icon(
                      authService.isGuest
                          ? Icons.login_rounded
                          : Icons.logout_rounded,
                    ),
                    title: Text(authService.isGuest ? 'Sign in' : 'Sign out'),
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              _menuRow('github', Icons.star_border_rounded, 'Star on GitHub'),
            ],
      ),
      const SizedBox(width: 6),
    ];
  }
}

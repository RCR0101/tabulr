part of 'home_screen.dart';

bool get _typing =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>() !=
    null;

/// Ctrl/Cmd+Z, left alone while a text box has focus: it has its own undo.
class _UndoKeys extends SingleActivator {
  const _UndoKeys({super.control, super.meta, super.shift})
    : super(LogicalKeyboardKey.keyZ);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      !_typing && super.accepts(event, state);
}

/// A plain character, wherever the student's keyboard has it. Not while typing.
class _Character extends CharacterActivator {
  const _Character(super.character) : super(includeRepeats: false);

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      !_typing && super.accepts(event, state);
}

/// An arrow pressed while nothing is focused but the editor itself. On a class
/// the week moves by itself, and anywhere else the arrows still scroll.
class _FirstArrow extends SingleActivator {
  const _FirstArrow(this.editor, super.trigger);

  final FocusNode editor;

  @override
  bool accepts(KeyEvent event, HardwareKeyboard state) =>
      editor.hasPrimaryFocus && super.accepts(event, state);
}

extension _EditorKeys on HomeScreenState {
  Widget _withShortcuts(Widget child) {
    void save() {
      if (hasUnsavedChanges && !isSaving) saveTimetable();
    }

    final layouts = TimetableWidget.layoutsFor(context);
    return CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const _UndoKeys(control: true): undo,
        const _UndoKeys(meta: true): undo,
        const _UndoKeys(control: true, shift: true): redo,
        const _UndoKeys(meta: true, shift: true): redo,
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): save,
        const SingleActivator(LogicalKeyboardKey.keyS, meta: true): save,
        // Cmd/Ctrl+K is in _handleGlobalCommandPaletteKey.
        for (final (i, layout) in layouts.indexed)
          _Character('${i + 1}'): () => _setLayout(layout),
        const _Character('?'): _showShortcuts,
        if (ResponsiveService.isDesktop(context))
          const _Character('/'): _searchCourses,
        const SingleActivator(LogicalKeyboardKey.escape):
            () => _weekKeys.send(WeekKey.dismiss),
        for (final arrow in const [
          LogicalKeyboardKey.arrowUp,
          LogicalKeyboardKey.arrowDown,
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.arrowRight,
        ])
          _FirstArrow(_editorFocus, arrow): () => _weekKeys.send(WeekKey.enter),
      },
      child: Focus(autofocus: true, focusNode: _editorFocus, child: child),
    );
  }

  Future<void> _searchCourses() async {
    if (_coursesCollapsed) {
      _expandCourses();
      await WidgetsBinding.instance.endOfFrame;
    }
    _searchFocus.requestFocus();
  }

  void _setLayout(TimetableLayout layout) {
    final phone = ResponsiveService.isMobile(context);
    userSettingsService.updateTimetableSettings(
      currentTimetable!.id,
      null,
      phone ? null : layout,
      phoneLayout: phone ? layout : null,
    );
  }

  void _showShortcuts() {
    final apple = PlatformShortcuts.isApple(context);
    final layouts = TimetableWidget.layoutsFor(context);
    final rows = <(String, String)>[
      ('← ↑ ↓ →', 'Move between classes'),
      (PlatformShortcuts.enter, 'Details of the class'),
      ('O', 'Show its other sections on the week'),
      (apple ? '⌫' : 'Delete', 'Remove the class'),
      (PlatformShortcuts.escape, 'Close details or other sections'),
      for (final (i, layout) in layouts.indexed)
        ('${i + 1}', '${layout.label} view'),
      if (ResponsiveService.isDesktop(context)) ('/', 'Search courses'),
      (PlatformShortcuts.save(context), 'Save'),
      (PlatformShortcuts.undo(context), 'Undo'),
      (PlatformShortcuts.redo(context), 'Redo'),
      (PlatformShortcuts.commandPalette(context), 'Find anything'),
      ('?', 'This list'),
    ];
    final scheme = Theme.of(context).colorScheme;
    AppDialog.adaptive<void>(
      context: context,
      title: 'Keyboard shortcuts',
      icon: Icons.keyboard_outlined,
      maxWidth: 420,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (keys, does) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox(
                    width: 116,
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHighest,
                          borderRadius: AppDesign.innerBorderRadius(context),
                        ),
                        child: Text(
                          keys,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: Text(does)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

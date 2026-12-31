import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/timetable_selection_link.dart';
import '../screens/course_screen.dart';
import '../screens/person_screen.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';

/// A course or a person shown beside the list it was picked from. Following a
/// link inside stays in the panel, with a way back. Give it a key per pick.
class DetailsPanel extends StatefulWidget {
  const DetailsPanel.course(
    String this.code, {
    super.key,
    required this.onClose,
  }) : person = null,
       selectionLink = null,
       root = null;

  const DetailsPanel.person(
    String this.person, {
    super.key,
    required this.onClose,
    this.selectionLink,
  }) : code = null,
       root = null;

  /// Something else to start from, whose courses open over it.
  const DetailsPanel.root(
    Widget Function(ValueChanged<String> onOpenCourse) this.root, {
    super.key,
    required this.onClose,
  }) : code = null,
       person = null,
       selectionLink = null;

  final Widget Function(ValueChanged<String> onOpenCourse)? root;
  final String? code;
  final String? person;
  final VoidCallback onClose;
  final TimetableSelectionLink? selectionLink;

  /// Whether there is room beside the list around [context], which must be
  /// inside [beside]. If not, open a page.
  static bool fits(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_Room>()?.fits ?? false;

  /// [list] with [panel] to its right, when there is one and it fits.
  static Widget beside(Widget list, Widget? panel) => LayoutBuilder(
    builder: (context, box) {
      // Two columns as wide as a phone: a tablet held upright, not a phone on
      // its side, where both would be too short to read.
      final fits = box.maxWidth >= 690 && !ResponsiveService.isMobile(context);
      return _Room(
        fits: fits,
        child: Row(
          children: [
            Expanded(child: list),
            if (panel != null && fits) ...[
              const VerticalDivider(width: 1),
              SizedBox(
                width: (box.maxWidth * 0.42).clamp(350.0, 560.0),
                child: panel,
              ),
            ],
          ],
        ),
      );
    },
  );

  /// The page around [body], or just a header row when it is in a panel.
  static Widget frame(
    BuildContext context, {
    required String title,
    required Widget body,
    Widget? info,
    Color? accent,
    VoidCallback? onClose,
    VoidCallback? onBack,
  }) {
    if (onClose == null) {
      return Scaffold(
        appBar: AppDesign.appBar(
          context,
          titleWidget: Text(title, style: TextStyle(color: accent)),
          actions: [if (info != null) info],
        ),
        body: body,
      );
    }
    return Material(
      color: Theme.of(context).scaffoldBackgroundColor,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                if (onBack != null)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    tooltip: 'Back',
                    onPressed: onBack,
                  ),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (info != null) info,
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                  onPressed: onClose,
                ),
              ],
            ),
          ),
          Expanded(child: body),
        ],
      ),
    );
  }

  @override
  State<DetailsPanel> createState() => _DetailsPanelState();
}

class _Room extends InheritedWidget {
  const _Room({required this.fits, required super.child});

  final bool fits;

  @override
  bool updateShouldNotify(_Room oldWidget) => false; // only read when pressed
}

class _DetailsPanelState extends State<DetailsPanel> {
  late List<({String? code, String? person})> _stack = [
    (code: widget.code, person: widget.person),
  ];

  void _open({String? code, String? person}) =>
      setState(() => _stack = [..._stack, (code: code, person: person)]);

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addLateKeyEventHandler(_onKey);
  }

  @override
  void dispose() {
    FocusManager.instance.removeLateKeyEventHandler(_onKey);
    super.dispose();
  }

  /// Esc closes the panel wherever the focus is, unless something nearer used
  /// it first or the panel is behind a pop-up or on another tab.
  KeyEventResult _onKey(KeyEvent event) {
    if (event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.escape ||
        !(ModalRoute.of(context)?.isCurrent ?? true) ||
        !TickerMode.valuesOf(context).enabled) {
      return KeyEventResult.ignored;
    }
    widget.onClose();
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final top = _stack.last;
    final key = ValueKey((_stack.length, top));
    final onBack =
        _stack.length < 2
            ? null
            : () => setState(
              () => _stack = _stack.sublist(0, _stack.length - 1),
            );
    if (top.code == null && top.person == null) {
      return widget.root!((code) => _open(code: code));
    }
    if (top.person case final person?) {
      return PersonScreen(
        key: key,
        name: person,
        selectionLink: widget.selectionLink,
        onClose: widget.onClose,
        onBack: onBack,
        onOpenCourse: (code) => _open(code: code),
      );
    }
    return CourseScreen(
      key: key,
      code: top.code!,
      onClose: widget.onClose,
      onBack: onBack,
      onOpenCourse: (code) => _open(code: code),
      onOpenPerson: (name) => _open(person: name),
    );
  }
}

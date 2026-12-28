import 'package:flutter/material.dart';

import '../models/timetable_selection_link.dart';
import '../screens/course_screen.dart';
import '../screens/person_screen.dart';
import '../utils/design_constants.dart';

/// A course or a person shown beside the list it was picked from. Following a
/// link inside stays in the panel, with a way back. Give it a key per pick.
class DetailsPanel extends StatefulWidget {
  const DetailsPanel.course(
    String this.code, {
    super.key,
    required this.onClose,
  }) : person = null,
       selectionLink = null;

  const DetailsPanel.person(
    String this.person, {
    super.key,
    required this.onClose,
    this.selectionLink,
  }) : code = null;

  final String? code;
  final String? person;
  final VoidCallback onClose;
  final TimetableSelectionLink? selectionLink;

  /// Narrower than this there is no room beside the list, so open a page.
  static bool fits(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 1100;

  /// [list] with [panel] to its right, when there is one and it fits.
  static Widget beside(Widget list, Widget? panel) => LayoutBuilder(
    builder:
        (context, box) => Row(
          children: [
            Expanded(child: list),
            if (panel != null && box.maxWidth >= 800) ...[
              const VerticalDivider(width: 1),
              SizedBox(
                width: (box.maxWidth * 0.42).clamp(380.0, 560.0),
                child: panel,
              ),
            ],
          ],
        ),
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

class _DetailsPanelState extends State<DetailsPanel> {
  late List<({String? code, String? person})> _stack = [
    (code: widget.code, person: widget.person),
  ];

  void _open({String? code, String? person}) =>
      setState(() => _stack = [..._stack, (code: code, person: person)]);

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

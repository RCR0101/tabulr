import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/timetable_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'timetable_widget.dart';

/// A section being considered: drawn on the week, not added to it.
@immutable
class SectionPreview {
  const SectionPreview(this.course, this.section);

  final Course course;
  final Section section;

  @override
  bool operator ==(Object other) =>
      other is SectionPreview &&
      other.course.courseCode == course.courseCode &&
      other.section.sectionId == section.sectionId;

  @override
  int get hashCode => Object.hash(course.courseCode, section.sectionId);
}

/// Joins a course list to the week shown beside it: pointing at a section in
/// the list draws it on the grid.
///
/// Only wrapped around layouts showing both at once. Without one, a tap on the
/// section opens the week instead ([showSectionPreview]).
class SectionPreviewScope extends StatefulWidget {
  const SectionPreviewScope({super.key, required this.child, this.initial});

  final Widget child;
  final SectionPreview? initial;

  static ValueNotifier<SectionPreview?>? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<_SectionPreviewInherited>()
          ?.preview;

  @override
  State<SectionPreviewScope> createState() => _SectionPreviewScopeState();
}

class _SectionPreviewScopeState extends State<SectionPreviewScope> {
  late final _preview = ValueNotifier<SectionPreview?>(widget.initial);

  @override
  void dispose() {
    _preview.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _SectionPreviewInherited(preview: _preview, child: widget.child);
}

class _SectionPreviewInherited extends InheritedWidget {
  const _SectionPreviewInherited({required this.preview, required super.child});

  final ValueNotifier<SectionPreview?> preview;

  @override
  bool updateShouldNotify(_SectionPreviewInherited old) =>
      preview != old.preview;
}

/// A section's row in the course list, as the thing that previews it.
///
/// Mouse: pointing at it. Keyboard: reaching its button. Finger: a tap, and
/// another to put it away.
class SectionPreviewTarget extends StatefulWidget {
  const SectionPreviewTarget({
    super.key,
    required this.preview,
    required this.onOpen,
    required this.child,
  });

  /// Null when there is nothing to draw, such as a section with no set hours.
  final SectionPreview? preview;

  /// Shows the week when none is on screen. Null when there is no timetable.
  final VoidCallback? onOpen;
  final Widget child;

  @override
  State<SectionPreviewTarget> createState() => _SectionPreviewTargetState();
}

class _SectionPreviewTargetState extends State<SectionPreviewTarget> {
  ValueNotifier<SectionPreview?>? _scope;

  /// Kept because [dispose] may not look it up any more.
  BuildContext? _scopeContext;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scope = SectionPreviewScope.maybeOf(context);
    _scopeContext =
        context
            .getElementForInheritedWidgetOfExactType<_SectionPreviewInherited>();
  }

  @override
  void didUpdateWidget(SectionPreviewTarget old) {
    super.didUpdateWidget(old);
    if (widget.preview != old.preview) _clearLater(old.preview);
  }

  /// A row scrolled or filtered away under the pointer gets no exit event.
  @override
  void dispose() {
    _clearLater(widget.preview);
    super.dispose();
  }

  void _clearLater(SectionPreview? mine) {
    final scope = _scope;
    if (mine == null || scope == null || scope.value != mine) return;
    // The grid cannot be told to rebuild in the middle of this frame. By the
    // next one the whole screen may be gone, and the scope with it.
    final scopeContext = _scopeContext;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      if ((scopeContext?.mounted ?? false) && scope.value == mine) {
        scope.value = null;
      }
    });
  }

  void _show() => _scope!.value = widget.preview;

  void _hide() {
    if (_scope!.value == widget.preview) _scope!.value = null;
  }

  @override
  Widget build(BuildContext context) {
    final preview = widget.preview;
    if (preview == null) return widget.child;
    if (_scope == null) {
      return widget.onOpen == null
          ? widget.child
          : Semantics(
            onTapHint: 'See it on your week',
            child: InkWell(onTap: widget.onOpen, child: widget.child),
          );
    }
    return MouseRegion(
      onEnter: (_) => _show(),
      onExit: (_) => _hide(),
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (focused) => focused ? _show() : _hide(),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          supportedDevices: const {
            PointerDeviceKind.touch,
            PointerDeviceKind.stylus,
          },
          onTap: () => _scope!.value == preview ? _hide() : _show(),
          child: widget.child,
        ),
      ),
    );
  }
}

/// The student's week with [preview] drawn on it, for screens with no week of
/// their own. True when they chose to take it.
Future<bool> showSectionPreview(
  BuildContext context, {
  required SectionPreview preview,
  required List<SelectedSection> selectedSections,
  required List<Course> courses,
  required String status,
  required bool clashes,
  required String action,
  required bool canTake,
}) async {
  final taken = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (context) {
      final theme = Theme.of(context);
      final color =
          clashes ? theme.colorScheme.error : AppDesign.success(context);
      return FractionallySizedBox(
        heightFactor: 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${preview.course.courseCode} ${preview.section.sectionId} on your week',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    TimeSlotInfo.compactSchedule(
                      preview.section.schedule,
                      longDays: true,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        clashes
                            ? Icons.error_outline
                            : Icons.check_circle_outline,
                        size: 16,
                        color: color,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(status, style: TextStyle(color: color)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: SectionPreviewScope(
                initial: preview,
                child: TimetableWidget(
                  timetableSlots: TimetableService().generateTimetableSlots(
                    selectedSections,
                    courses,
                  ),
                  selectedSections: selectedSections,
                  availableCourses: courses,
                  size: TimetableSize.fit,
                  readOnly: true,
                ),
              ),
            ),
            if (canTake)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: AppButton(
                    label: action,
                    expand: true,
                    onTap: () => Navigator.pop(context, true),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
  return taken ?? false;
}

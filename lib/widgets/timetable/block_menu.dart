import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../screens/course_screen.dart';
import '../../utils/design_constants.dart';
import '../app_destinations.dart';
import '../common/section_actions.dart';
import '../course_exam_actions.dart';
import 'timetable_blocks.dart';

/// What can be done with a class, where it was right-clicked.
Future<void> showBlockMenu(
  BuildContext context,
  Offset at, {
  required CourseBlock block,
  required VoidCallback onDetails,
  Course? course,
  String? campus,
  VoidCallback? onOthers,
  VoidCallback? onRemove,
}) async {
  final slot = block.slot;
  final danger = AppDesign.danger(context);
  final pins = SectionPins.current;
  final pinned = pins.has(slot.courseCode, slot.sectionId);
  PopupMenuItem<VoidCallback> item(
    IconData icon,
    String label,
    VoidCallback run, {
    Color? color,
  }) => PopupMenuItem(
    value: run,
    height: 40,
    child: Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color)),
      ],
    ),
  );

  final screen = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final run = await showMenu<VoidCallback>(
    context: context,
    clipBehavior: Clip.antiAlias,
    position: RelativeRect.fromSize(
      screen.globalToLocal(at) & Size.zero,
      screen.size,
    ),
    items: [
      PopupMenuItem(
        enabled: false,
        height: 32,
        child: Text(
          '${slot.courseCode} ${slot.sectionId}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      ),
      item(Icons.info_outline_rounded, 'Details', onDetails),
      if (onOthers != null)
        item(Icons.swap_horiz_rounded, 'Other sections', onOthers),
      item(
        pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
        pinned ? 'Unpin section' : 'Pin section',
        () => pins.toggle(slot.courseCode, slot.sectionId),
      ),
      const PopupMenuDivider(),
      item(
        Icons.menu_book_outlined,
        'Course page',
        () => CourseScreen.open(context, slot.courseCode),
      ),
      if (AppDestinations.of(DrawerScreen.acadDrives).isVisible)
        item(
          Icons.article_outlined,
          'Past papers',
          () => openPapers(context, slot.courseCode),
        ),
      if (course != null && campus != null && canLookUpExamRoom(course, campus))
        item(
          Icons.event_seat_outlined,
          'Exam room',
          () => openExamRoom(context, course.courseCode, campus),
        ),
      if (onRemove != null) ...[
        const PopupMenuDivider(),
        item(
          Icons.remove_circle_outline,
          'Remove section',
          onRemove,
          color: danger,
        ),
      ],
    ],
  );
  if (context.mounted) run?.call();
}

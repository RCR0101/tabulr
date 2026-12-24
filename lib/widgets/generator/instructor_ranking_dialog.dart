import 'package:flutter/material.dart';

import '../../models/timetable_constraints.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// Puts each course's instructors in order of preference, first choice on top.
class InstructorRankingDialog extends StatefulWidget {
  const InstructorRankingDialog({
    super.key,
    required this.courseSectionInstructors,
    required this.currentRankings,
  });

  /// Course to `L`, `P` and `T` to names.
  final Map<String, Map<String, List<String>>> courseSectionInstructors;
  final Map<String, InstructorRankings> currentRankings;

  @override
  State<InstructorRankingDialog> createState() =>
      _InstructorRankingDialogState();
}

class _InstructorRankingDialogState extends State<InstructorRankingDialog> {
  static const _kinds = {'L': 'Lectures', 'P': 'Practicals', 'T': 'Tutorials'};

  late final List<String> _courses =
      widget.courseSectionInstructors.keys.toList()..sort();
  late final Map<String, InstructorRankings> _rankings = {
    for (final c in _courses) c: InstructorRankings(),
    ...widget.currentRankings,
  };
  late String? _course = _courses.firstOrNull;

  List<String> _ranked(String course, String kind) {
    final r = _rankings[course]!;
    final saved = switch (kind) {
      'L' => r.lectureInstructors,
      'P' => r.practicalInstructors,
      _ => r.tutorialInstructors,
    };
    // Anyone new since the order was saved goes last.
    return {
      ...saved,
      ...?widget.courseSectionInstructors[course]![kind],
    }.toList();
  }

  void _move(String course, String kind, int from, int to) {
    final names = _ranked(course, kind);
    names.insert(to, names.removeAt(from));
    final r = _rankings[course]!;
    setState(
      () =>
          _rankings[course] = switch (kind) {
            'L' => r.copyWith(lectureInstructors: names),
            'P' => r.copyWith(practicalInstructors: names),
            _ => r.copyWith(tutorialInstructors: names),
          },
    );
  }

  @override
  Widget build(BuildContext context) {
    final course = _course;
    return AppDialogFrame(
      title: 'Preferred instructors',
      subtitle: 'Drag your first choice to the top',
      icon: Icons.format_list_numbered_rounded,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_courses.length > 1)
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in _courses)
                  ChoiceChip(
                    label: Text(c),
                    selected: c == course,
                    showCheckmark: false,
                    onSelected: (_) => setState(() => _course = c),
                  ),
              ],
            ),
          if (course == null ||
              _kinds.keys.every((k) => _ranked(course, k).isEmpty))
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('No instructors are listed for this course yet.'),
            )
          else
            for (final MapEntry(key: kind, value: label) in _kinds.entries)
              if (_ranked(course, kind) case final names when names.isNotEmpty)
                _list(context, course, kind, label, names),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Save',
          onTap: () => Navigator.pop(context, _rankings),
        ),
      ],
    );
  }

  Widget _list(
    BuildContext context,
    String course,
    String kind,
    String label,
    List<String> names,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final radius = AppDesign.buttonBorderRadius(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: 8),
        ReorderableListView.builder(
          shrinkWrap: true,
          buildDefaultDragHandles: false,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: names.length,
          onReorderItem: (from, to) => _move(course, kind, from, to),
          itemBuilder:
              (context, i) => Padding(
                key: ValueKey('$course-$kind-${names[i]}'),
                padding: const EdgeInsets.only(bottom: 8),
                child: ReorderableDragStartListener(
                  index: i,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: radius,
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 28,
                            child: Text(
                              '${i + 1}',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color:
                                    i == 0
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Expanded(child: Text(names[i])),
                          IconButton(
                            tooltip: 'Move to the top',
                            icon: const Icon(
                              Icons.vertical_align_top_rounded,
                              size: 20,
                            ),
                            onPressed:
                                i == 0 ? null : () => _move(course, kind, i, 0),
                          ),
                          Icon(
                            Icons.drag_indicator_rounded,
                            size: 20,
                            color: scheme.onSurfaceVariant,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
        ),
      ],
    );
  }
}

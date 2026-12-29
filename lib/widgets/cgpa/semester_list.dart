import 'package:flutter/material.dart';

import '../../models/cgpa_data.dart';
import '../../utils/course_utils.dart';
import '../../utils/design_constants.dart';
import 'grade_tiles.dart';

/// The semesters down the side of the CGPA page on wide screens.
class SemesterList extends StatefulWidget {
  const SemesterList({
    super.key,
    required this.semesters,
    required this.data,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> semesters;
  final CGPAData data;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;

  /// Null for the only semester left: a record always has one.
  final ValueChanged<String>? onRemove;

  @override
  State<SemesterList> createState() => _SemesterListState();
}

class _SemesterListState extends State<SemesterList> {
  final _selectedKey = GlobalKey();

  /// The page opens on the latest semester, which may be below the fold.
  void _showSelected() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final tile = _selectedKey.currentContext;
    if (tile != null) {
      Scrollable.ensureVisible(
        tile,
        alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      );
    }
  });

  @override
  void initState() {
    super.initState();
    _showSelected();
  }

  @override
  void didUpdateWidget(SemesterList old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected) _showSelected();
  }

  @override
  Widget build(BuildContext context) {
    final SemesterList(:semesters, :data, :selected, :onSelect, :onAdd, :onRemove) = widget;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: AppDesign.buttonBorderRadius(context),
    );
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 8, 12),
        child: Column(
        children: [
          Expanded(child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Text(
              'Semesters',
              style: theme.textTheme.titleSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final (i, name) in semesters.indexed)
            Padding(
              key: i == selected ? _selectedKey : null,
              padding: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                shape: shape,
                contentPadding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
                minTileHeight: 52,
                selected: i == selected,
                selectedTileColor: scheme.primaryContainer,
                selectedColor: scheme.onPrimaryContainer,
                title: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: i == selected ? FontWeight.w700 : FontWeight.w500,
                    color: i == selected ? scheme.onPrimaryContainer : null,
                  ),
                ),
                subtitle: switch (data.semesters[name]) {
                  final s? when s.courses.isNotEmpty => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('SGPA ${gradeAverage(s.sgpa)}'),
                      const SizedBox(height: 5),
                      GradeTiles(courses: s.courses),
                    ],
                  ),
                  _ => const Text('No courses yet'),
                },
                subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                trailing:
                    i == selected && onRemove != null
                        ? IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          tooltip: 'Remove $name',
                          onPressed: () => onRemove(name),
                        )
                        : null,
                onTap: () => onSelect(i),
              ),
            ),
            ],
          ))),
          ListTile(
            shape: shape,
            contentPadding: const EdgeInsets.only(left: 12, right: 4),
            minTileHeight: 44,
            horizontalTitleGap: 8,
            leading: Icon(Icons.add_rounded, size: 20, color: scheme.primary),
            title: Text(
              'Add semester',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            onTap: onAdd,
          ),
        ],
        ),
      ),
    );
  }
}

/// The same semesters on a phone: all on screen together, summer terms too.
class SemesterPicker extends StatelessWidget {
  const SemesterPicker({
    super.key,
    required this.semesters,
    required this.data,
    required this.selected,
    required this.onSelect,
    required this.onAdd,
    required this.onRemove,
  });

  final List<String> semesters;
  final CGPAData data;
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onAdd;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (i, name) in semesters.indexed)
            ChoiceChip(
              showCheckmark: false,
              selected: i == selected,
              onSelected: (_) => onSelect(i),
              label: Text.rich(
                TextSpan(
                  text: name,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                  children: [
                    if (data.semesters[name] case final s?
                        when s.courses.isNotEmpty)
                      TextSpan(
                        text: '  ${gradeAverage(s.sgpa)}',
                        style: const TextStyle(fontWeight: FontWeight.w400),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        children: [
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add semester'),
          ),
          TextButton.icon(
            onPressed: onRemove,
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text('Remove ${semesters[selected]}'),
          ),
        ],
      ),
    ],
  );
}

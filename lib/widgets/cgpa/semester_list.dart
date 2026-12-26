import 'package:flutter/material.dart';

import '../../models/cgpa_data.dart';
import '../../utils/design_constants.dart';
import 'grade_tiles.dart';

/// The semesters down the side of the CGPA page on wide screens.
class SemesterList extends StatelessWidget {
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
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: AppDesign.buttonBorderRadius(context),
    );
    return Material(
      type: MaterialType.transparency,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 6, 8, 20),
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
                      Text('SGPA ${s.sgpa.toStringAsFixed(2)}'),
                      const SizedBox(height: 5),
                      GradeTiles(
                        courses: s.courses,
                        height: 7,
                        showGrades: false,
                      ),
                    ],
                  ),
                  _ => const Text('No courses yet'),
                },
                subtitleTextStyle: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
                trailing:
                    i == selected
                        ? IconButton(
                          icon: const Icon(Icons.delete_outline, size: 18),
                          tooltip: 'Remove $name',
                          onPressed: () => onRemove(name),
                        )
                        : null,
                onTap: () => onSelect(i),
              ),
            ),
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
    );
  }
}

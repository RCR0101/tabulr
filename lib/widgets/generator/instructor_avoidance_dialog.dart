import 'package:flutter/material.dart';

import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// Picks instructors to avoid, listed under the course and kind of class they
/// teach. Pops keys of the form `course-kind-name`.
class InstructorAvoidanceDialog extends StatefulWidget {
  const InstructorAvoidanceDialog({
    super.key,
    required this.courseSectionInstructors,
    required this.currentlyAvoided,
  });

  final Map<String, Map<String, List<String>>> courseSectionInstructors;
  final List<String> currentlyAvoided;

  @override
  State<InstructorAvoidanceDialog> createState() =>
      _InstructorAvoidanceDialogState();
}

class _InstructorAvoidanceDialogState extends State<InstructorAvoidanceDialog> {
  final List<String> _picked = [];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = widget.courseSectionInstructors;
    final n = _picked.length;
    return AppDialogFrame(
      title: 'Instructors to avoid',
      subtitle: 'Weeks with them are ranked lower or left out',
      icon: Icons.person_off_outlined,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (courses.isEmpty)
            const Text('Your courses have no instructors listed yet.'),
          for (final (i, course) in courses.entries.indexed) ...[
            if (i > 0) const Divider(height: 32),
            Text(course.key, style: theme.textTheme.titleMedium),
            for (final kind in course.value.entries) ...[
              const SizedBox(height: 12),
              Text(
                kind.key,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in kind.value)
                    _chip('${course.key}-${kind.key}-$name', name),
                ],
              ),
            ],
          ],
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: n == 0 ? 'Avoid' : 'Avoid $n',
          onTap: n == 0 ? null : () => Navigator.pop(context, _picked),
        ),
      ],
    );
  }

  Widget _chip(String key, String name) {
    final already = widget.currentlyAvoided.contains(name);
    if (MediaQuery.sizeOf(context).width < 420) {
      return CheckboxListTile(
        value: already || _picked.contains(key),
        onChanged: already ? null : (on) => setState(() {
          if (on == true) {
            _picked.add(key);
          } else {
            _picked.remove(key);
          }
        }),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: Text(name),
        subtitle: already ? const Text('Already avoided') : null,
      );
    }
    return FilterChip(
      label: Text(name),
      selected: already || _picked.contains(key),
      tooltip: already ? '$name · Already avoided' : name,
      onSelected:
          already
              ? null
              : (on) =>
                  setState(() => on ? _picked.add(key) : _picked.remove(key)),
    );
  }
}

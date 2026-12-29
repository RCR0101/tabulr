import 'package:flutter/material.dart';

import '../models/export_options.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// What a picture or calendar file of the timetable should show.
class ExportOptionsDialog extends StatefulWidget {
  const ExportOptionsDialog({super.key, this.image = true});

  /// Otherwise a calendar file, which has no background to choose.
  final bool image;

  static Future<ExportOptions?> show(
    BuildContext context, {
    bool image = true,
  }) => AppDialog.open<ExportOptions>(
    context: context,
    builder: (_) => ExportOptionsDialog(image: image),
  );

  @override
  State<ExportOptionsDialog> createState() => _ExportOptionsDialogState();
}

class _ExportOptionsDialogState extends State<ExportOptionsDialog> {
  ExportOptions _options = const ExportOptions();

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall;
    final o = _options;
    final named = o.showCourseCode || o.showCourseTitle;
    final details = <(String, bool, ExportOptions Function(bool))>[
      ('Course code', o.showCourseCode, (v) => o.copyWith(showCourseCode: v)),
      ('Course name', o.showCourseTitle, (v) => o.copyWith(showCourseTitle: v)),
      ('Section', o.showSectionId, (v) => o.copyWith(showSectionId: v)),
      ('Instructor', o.showInstructor, (v) => o.copyWith(showInstructor: v)),
      ('Room', o.showRoom, (v) => o.copyWith(showRoom: v)),
      ('Exam dates', o.showExamDates, (v) => o.copyWith(showExamDates: v)),
    ];
    return AppDialogFrame(
      title: widget.image ? 'Save as a picture' : 'Save as a calendar file',
      subtitle: 'Choose what it shows',
      icon: widget.image ? Icons.image_outlined : Icons.event_outlined,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('For each class', style: label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (name, on, change) in details)
                FilterChip(
                  label: Text(name),
                  selected: on,
                  onSelected: (v) => setState(() => _options = change(v)),
                ),
            ],
          ),
          if (!named) ...[
            const SizedBox(height: 12),
            Text(
              'Keep the code or the name, so you can tell classes apart.',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (widget.image) ...[
            const SizedBox(height: 20),
            Text('Background', style: label),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (name, dark) in const [
                  ('Dark', true),
                  ('Light', false),
                ])
                  ChoiceChip(
                    label: Text(name),
                    selected: o.darkBackground == dark,
                    onSelected:
                        (_) => setState(
                          () => _options = o.copyWith(darkBackground: dark),
                        ),
                  ),
              ],
            ),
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
          label: 'Save',
          icon: Icons.download_rounded,
          onTap: named ? () => Navigator.pop(context, _options) : null,
        ),
      ],
    );
  }
}

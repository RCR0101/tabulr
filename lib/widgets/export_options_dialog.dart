import '../models/timetable.dart';
import '../services/ui/theme_service.dart';
import '../utils/design_constants.dart';
import 'package:flutter/material.dart';

import '../models/export_options.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// What a picture or calendar file of the timetable should show.
class ExportOptionsDialog extends StatefulWidget {
  const ExportOptionsDialog({super.key, this.image = true, this.example});
  final TimetableSlot? example;

  /// Otherwise a calendar file, which has no background to choose.
  final bool image;

  static Future<ExportOptions?> show(
    BuildContext context, {
    bool image = true,
    TimetableSlot? example,
  }) => AppDialog.open<ExportOptions>(
    context: context,
    builder: (_) => ExportOptionsDialog(image: image, example: example),
  );

  @override
  State<ExportOptionsDialog> createState() => _ExportOptionsDialogState();
}

class _ExportOptionsDialogState extends State<ExportOptionsDialog> {
  ExportOptions _options = const ExportOptions();

  Widget _preview(BuildContext context, TimetableSlot slot) {
    final o = _options;
    final service = ThemeService();
    final theme = o.darkBackground
        ? service.getDarkThemeData(service.currentTheme)
        : service.getLightThemeData(service.currentTheme);
    final details = [
      if (o.showSectionId) slot.sectionId,
      if (o.showRoom && slot.room.isNotEmpty) slot.room,
      if (o.showInstructor && slot.instructor.isNotEmpty) slot.instructor,
    ];
    return Container(
      margin: const EdgeInsets.only(top: 16),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (o.showCourseCode) Text(slot.courseCode, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
        if (o.showCourseTitle) Text(slot.courseTitle, style: theme.textTheme.bodyMedium),
        if (details.isNotEmpty) Text(details.join(' · '), style: theme.textTheme.bodySmall),
        if (o.showExamDates) Text('Exam dates included below the week', style: theme.textTheme.labelSmall),
      ]),
    );
  }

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
            if (widget.example case final slot?) _preview(context, slot),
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
          label: widget.image ? 'Save image' : 'Save calendar',
          icon: Icons.download_rounded,
          onTap: named ? () => Navigator.pop(context, _options) : null,
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../models/acad_file.dart';
import '../models/acad_resource_type.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/course_picker_sheet.dart';
import 'common/app_dropdown.dart';

/// Edits a shared file's tags. [course] is the one it was opened under.
/// Resolves to the fields firestore.rules accepts for `acad_drives_overrides`,
/// or null if cancelled.
Future<Map<String, dynamic>?> showAcadTagEditor(
  BuildContext context,
  AcadFile file, {
  String? course,
}) {
  final isCode = RegExp(r'^[A-Z]+ [A-Z]\d{3}');
  final tags = <String, dynamic>{
    'resource_type': file.type.key,
    'exam': file.exam,
    'acad_year': file.acadYear,
    'semester': file.semester,
    'course_codes': [
      for (final c in file.courseCodes ?? [if (course != null) course])
        if (isCode.hasMatch(c)) c,
    ],
    'tags': [...file.tags],
  };
  return AppDialog.open<Map<String, dynamic>>(
    context: context,
    maxWidth: 560,
    builder: (_) => _TagEditor(name: file.name, tags: tags),
  );
}

class _TagEditor extends StatefulWidget {
  const _TagEditor({required this.name, required this.tags});

  final String name;
  final Map<String, dynamic> tags;

  @override
  State<_TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<_TagEditor> {
  late final Map<String, dynamic> _tags = widget.tags;
  final _newTag = TextEditingController();

  List<String> get _courses => _tags['course_codes'] as List<String>;
  List<String> get _free => _tags['tags'] as List<String>;

  @override
  void dispose() {
    _newTag.dispose();
    super.dispose();
  }

  void _addTag() {
    final tag = _newTag.text.trim();
    if (tag.isEmpty) return;
    setState(() {
      if (!_free.contains(tag) && _free.length < 10) _free.add(tag);
      _newTag.clear();
    });
  }

  Future<void> _addCourses() async {
    final picked = await showCoursePicker(context, alreadyChosen: _courses.toSet());
    if (picked == null || !mounted) return;
    setState(() => _courses.addAll(picked.map((c) => c.courseCode).take(10 - _courses.length)));
  }

  Widget _choice<T>(String label, String key, Map<T?, String> options) =>
      AppDropdown<T?>(
        value: _tags[key] as T?,
        isExpanded: true,
        decoration: AppDesign.inputDecoration(context, label: label, dense: true),
        items: [
          for (final e in {
            ...options,
            // A value this list doesn't know must still show as what it is.
            if (!options.containsKey(_tags[key])) _tags[key] as T?: '${_tags[key]}',
          }.entries)
            DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis)),
        ],
        onChanged: (v) => setState(() => _tags[key] = v),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final thisYear = DateTime.now().year;
    const gap = AppDesign.spacingSm + 4;
    Widget pair(Widget a, Widget b) => LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(360)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: [a, b],
          );
        }
        return Row(
          children: [
            Expanded(child: a),
            const SizedBox(width: gap),
            Expanded(child: b),
          ],
        );
      },
    );
    return AppDialogFrame(
      title: 'Edit tags',
      icon: Icons.sell_outlined,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(widget.name, style: text.titleSmall),
          const SizedBox(height: gap),
          pair(
            _choice<String>('Type', 'resource_type', {
              for (final t in AcadResourceType.values) t.key: t.label,
            }),
            _choice<String>('Exam', 'exam', {
              null: 'None',
              for (final e in const ['midsem', 'compre', 'quiz', 'test'])
                e: acadExamLabel(e)!,
            }),
          ),
          const SizedBox(height: gap),
          pair(
            _choice<int>('Year', 'acad_year', {
              null: 'Not known',
              for (var y = thisYear; y >= 2005; y--)
                y: '$y-${((y + 1) % 100).toString().padLeft(2, '0')}',
            }),
            _choice<Object>('Semester', 'semester', const {
              null: 'Not known',
              1: 'Sem 1',
              2: 'Sem 2',
              'summer': 'Summer term',
            }),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          Text('Courses', style: text.labelLarge),
          const SizedBox(height: AppDesign.spacingXs),
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingXs,
            children: [
              for (final c in _courses)
                InputChip(
                  label: Text(c),
                  onDeleted: () => setState(() => _courses.remove(c)),
                ),
              ActionChip(
                avatar: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Add course'),
                onPressed: _courses.length >= 10 ? null : _addCourses,
              ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingMd),
          Text('Other tags', style: text.labelLarge),
          const SizedBox(height: AppDesign.spacingXs),
          if (_free.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
              child: Wrap(
                spacing: AppDesign.spacingSm,
                runSpacing: AppDesign.spacingXs,
                children: [
                  for (final t in _free)
                    InputChip(
                      label: Text(t),
                      onDeleted: () => setState(() => _free.remove(t)),
                    ),
                ],
              ),
            ),
          TextField(
            controller: _newTag,
            maxLength: 40,
            style: AppDesign.fieldText(context),
            decoration: AppDesign.inputDecoration(
              context,
              hint: 'Add a tag, like Makeup or Open book',
              dense: true,
              suffixIcon: IconButton(
                tooltip: 'Add tag',
                icon: const Icon(Icons.add_rounded, size: 18),
                onPressed: _addTag,
              ),
            ).copyWith(counterText: ''),
            onSubmitted: (_) => _addTag(),
          ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Save tags',
          // A file has to belong somewhere, or no one can find it.
          onTap:
              _courses.isEmpty
                  ? null
                  : () {
                    _addTag(); // typed but not added yet
                    Navigator.pop(context, _tags);
                  },
        ),
      ],
    );
  }
}

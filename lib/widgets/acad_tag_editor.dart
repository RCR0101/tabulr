import 'package:flutter/material.dart';

import '../models/acad_resource_type.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/course_picker_sheet.dart';

/// Edits what one shared file is tagged as, starting from its current tags.
/// [course] is the course it was opened under, which the file leaves out when
/// that is its only one. Resolves to the fields firestore.rules accepts for
/// `acad_drives_overrides`, or null if cancelled.
Future<Map<String, dynamic>?> showAcadTagEditor(
  BuildContext context,
  Map<String, dynamic> file, {
  String? course,
}) {
  final isCode = RegExp(r'^[A-Z]+ [A-Z]\d{3}');
  final tags = <String, dynamic>{
    'resource_type': AcadResourceType.fromKey(file['resource_type'] as String?).key,
    'exam': file['exam'],
    'acad_year': switch (file['acad_year']) {
      final num n => n.toInt(),
      final Object? v => int.tryParse('${v ?? ''}'),
    },
    'semester': switch (file['semester']) {
      final num n => n.toInt(),
      final Object? v => v,
    },
    'course_codes': [
      for (final c in file['course_codes'] as List? ?? [course])
        if (c is String && isCode.hasMatch(c)) c,
    ],
    'tags': [for (final t in file['tags'] as List? ?? const []) '$t'],
  };
  return AppDialog.adaptive<Map<String, dynamic>>(
    context: context,
    title: 'Edit tags',
    icon: Icons.sell_outlined,
    maxWidth: 560,
    content: _TagEditor(name: (file['name'] ?? '').toString(), tags: tags),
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
      DropdownButtonFormField<T?>(
        initialValue: _tags[key] as T?,
        isExpanded: true,
        borderRadius: AppDesign.cardBorderRadius(context),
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
    Widget pair(Widget a, Widget b) => Row(
          children: [
            Expanded(child: a),
            const SizedBox(width: gap),
            Expanded(child: b),
          ],
        );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.name, style: text.titleSmall),
        const SizedBox(height: AppDesign.spacingMd),
        pair(
          _choice<String>('Type', 'resource_type', {
            for (final t in AcadResourceType.values) t.key: t.label,
          }),
          _choice<String>('Exam', 'exam', {
            null: 'None',
            for (final e in const ['midsem', 'compre', 'quiz', 'test']) e: acadExamLabel(e)!,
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
        const SizedBox(height: AppDesign.spacingMd),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            AppButton(
              label: 'Cancel',
              variant: AppButtonVariant.ghost,
              onTap: () => Navigator.pop(context),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            AppButton(
              label: 'Save tags',
              // A file has to belong somewhere, or no one can find it.
              onTap: _courses.isEmpty
                  ? null
                  : () {
                      _addTag(); // typed but not added yet
                      Navigator.pop(context, _tags);
                    },
            ),
          ],
        ),
      ],
    );
  }
}

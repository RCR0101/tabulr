import 'package:flutter/material.dart';

import '../../services/data/courses_master_service.dart';
import 'app_button.dart';
import 'app_dialog.dart';
import 'app_search_field.dart';

typedef CourseOption = ({String code, String title});

/// Asks for a course, searching as they type. Null when they back out.
/// [allowUnlisted] accepts a code that isn't in the catalog.
Future<String?> pickCourse(
  BuildContext context, {
  required String title,
  String? subtitle,
  required Iterable<CourseOption> Function(String query) search,
  bool allowUnlisted = false,
}) => AppDialog.open<String>(
  context: context,
  builder:
      (_) => _CoursePicker(
        title: title,
        subtitle: subtitle,
        search: search,
        allowUnlisted: allowUnlisted,
      ),
);

/// [search] for [pickCourse] over the whole catalog, by code or title.
Iterable<CourseOption> searchCatalog(
  Iterable<CourseMasterEntry> courses,
  String query,
) {
  final q = query.toUpperCase();
  return [
    for (final c in courses)
      if (c.courseCode.toUpperCase().contains(q) ||
          c.title.toUpperCase().contains(q))
        (code: c.courseCode, title: c.title),
  ];
}

class _CoursePicker extends StatefulWidget {
  const _CoursePicker({
    required this.title,
    required this.subtitle,
    required this.search,
    required this.allowUnlisted,
  });

  final String title;
  final String? subtitle;
  final Iterable<CourseOption> Function(String query) search;
  final bool allowUnlisted;

  @override
  State<_CoursePicker> createState() => _CoursePickerState();
}

class _CoursePickerState extends State<_CoursePicker> {
  static const _shown = 20;

  final _query = TextEditingController();
  List<CourseOption> _found = const [];

  @override
  void initState() {
    super.initState();
    _query.addListener(() {
      final q = _query.text.trim();
      setState(
        () => _found = q.isEmpty ? const [] : widget.search(q).take(_shown).toList(),
      );
    });
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final typed = _query.text.trim().toUpperCase();
    final unlisted =
        widget.allowUnlisted &&
        typed.isNotEmpty &&
        !_found.any((c) => c.code.toUpperCase() == typed);
    return AppDialogFrame(
      title: widget.title,
      subtitle: widget.subtitle,
      icon: Icons.add_rounded,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppSearchField(
            controller: _query,
            hint: 'Course code or name',
            autofocus: true,
            onClear: _query.clear,
          ),
          const SizedBox(height: 12),
          // A steady height, so the pop-up doesn't jump on every letter.
          SizedBox(
            height: 300,
            child:
                _found.isEmpty && !unlisted
                    ? Center(
                      child: Text(
                        typed.isEmpty
                            ? 'Type a code like CS F211, or part of a name.'
                            : 'No course matches that.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                    : ListView(
                      children: [
                        for (final c in _found)
                          AppDialogOption(
                            title: c.code,
                            subtitle: c.title,
                            onTap: () => Navigator.pop(context, c.code),
                          ),
                        if (unlisted)
                          AppDialogOption(
                            icon: Icons.add_rounded,
                            title: 'Add $typed',
                            subtitle: 'Not in the catalog',
                            onTap: () => Navigator.pop(context, typed),
                          ),
                      ],
                    ),
          ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

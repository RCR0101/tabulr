import 'app_dialog.dart';
import 'package:flutter/material.dart';
import '../../services/data/courses_master_service.dart';
import '../../utils/course_code.dart';
import '../../utils/course_search.dart';
import '../../utils/design_constants.dart';
import 'app_button.dart';
import 'app_search_field.dart';
import 'empty_state_widget.dart';
import 'shimmer_loading.dart';

/// Search the course catalogue. Resolves to the chosen
/// entries, or null if dismissed.
Future<List<CourseMasterEntry>?> showCoursePicker(
  BuildContext context, {
  /// Codes already in the list being edited. Shown greyed and unselectable so
  /// the same course can't be added twice.
  Set<String> alreadyChosen = const {},
  String title = 'Add courses',
  /// A single tap returns one course, without a multi-select confirmation.
  bool singleSelect = false,
}) {
  return AppDialog.sheet<List<CourseMasterEntry>>(
    context: context,
    builder: (context) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _CoursePickerSheet(
        alreadyChosen: {for (final c in alreadyChosen) normalizeCourseCode(c)},
        title: title,
        singleSelect: singleSelect,
      ),
    ),
  );
}

class _CoursePickerSheet extends StatefulWidget {
  const _CoursePickerSheet({
    required this.alreadyChosen,
    required this.title,
    required this.singleSelect,
  });

  final bool singleSelect;
  final Set<String> alreadyChosen;
  final String title;

  @override
  State<_CoursePickerSheet> createState() => _CoursePickerSheetState();
}

class _CoursePickerSheetState extends State<_CoursePickerSheet> {
  final _service = CoursesMasterService();
  final _search = TextEditingController();

  List<CourseMasterEntry> _all = const [];
  final Map<String, CourseMasterEntry> _picked = {};
  String _query = '';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await _service.loadForCampus();
    } catch (_) {
      // Falls through to the empty state; the catalogue is cached locally in
      // normal use, so this only bites when it has never been fetched.
    }
    if (!mounted) return;
    setState(() {
      _all = _service.allCourses
        ..sort((a, b) => a.courseCode.compareTo(b.courseCode));
      _loading = false;
    });
  }

  List<CourseMasterEntry> get _visible {
    if (_query.isEmpty) return _all;
    return _all
        .where((c) => courseMatches(c.courseCode, c.title, _query))
        .toList(growable: false);
  }

  void _toggle(CourseMasterEntry course) {
    final key = normalizeCourseCode(course.courseCode);
    setState(() {
      if (_picked.remove(key) == null) _picked[key] = course;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final visible = _visible;

    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDesign.spacingMd,
                0,
                AppDesign.spacingMd,
                AppDesign.spacingSm,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: AppDesign.spacingSm),
                  AppSearchField(
                    controller: _search,
                    hint: 'Search a code or title…',
                    onChanged: (v) => setState(() => _query = v.trim()),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _loading
                  ? const GenericListSkeleton(count: 5)
                  : visible.isEmpty
                      ? EmptyStateWidget(
                          icon: _all.isEmpty ? Icons.cloud_off_outlined : Icons.search_off,
                          title: _all.isEmpty
                              ? "Couldn't load the courses"
                              : 'No course matches "$_query"',
                          subtitle: _all.isEmpty
                              ? 'Check your connection, then try again.'
                              : 'Try a code like CS F320.',
                          actionLabel: _all.isEmpty ? 'Try again' : null,
                          actionIcon: Icons.refresh_rounded,
                          onAction: () {
                            setState(() => _loading = true);
                            _load();
                          },
                        )
                      : ListView.builder(
                          itemCount: visible.length,
                          itemBuilder: (context, i) {
                            final course = visible[i];
                            final key =
                                normalizeCourseCode(course.courseCode);
                            final existing =
                                widget.alreadyChosen.contains(key);
                            final selected = _picked.containsKey(key);

                            if (widget.singleSelect) {
                              return ListTile(
                                title: Text(course.courseCode),
                                subtitle: Text(course.title),
                                enabled: !existing,
                                onTap: () => Navigator.of(context).pop([course]),
                              );
                            }
                            return CheckboxListTile(
                              dense: true,
                              value: existing || selected,
                              // Already-added courses stay ticked but locked.
                              onChanged:
                                  existing ? null : (_) => _toggle(course),
                              title: Text(
                                course.courseCode,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              subtitle: Text(
                                course.title,
                                style: const TextStyle(fontSize: 12),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              secondary: Text(
                                '${course.effectiveCredits.round()}'
                                '${course.isInCreditHours ? 'ch' : 'u'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            );
                          },
                        ),
            ),
            if (!widget.singleSelect) Padding(
              padding: const EdgeInsets.all(AppDesign.spacingMd),
              child: AppButton(
                label: _picked.isEmpty
                    ? 'Select courses'
                    : 'Add ${_picked.length} course${_picked.length == 1 ? '' : 's'}',
                icon: Icons.add,
                expand: true,
                onTap: _picked.isEmpty
                    ? null
                    : () => Navigator.of(context)
                        .pop(_picked.values.toList(growable: false)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

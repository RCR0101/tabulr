import 'package:flutter/material.dart';
import '../services/data/courses_master_service.dart';
import '../utils/course_code.dart';
import 'common/app_search_field.dart';
import 'common/app_dialog.dart';

Future<String?> pickSemesterCourse(
  BuildContext context,
  String title,
  Set<String> used,
  Map<String, CourseMasterEntry> courses,
) async {
  String query = '';
  return AppDialog.sheet<String>(
    context: context,
    showDragHandle: false,
    builder:
        (context) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: StatefulBuilder(
            builder: (context, update) {
              final hits =
                  CoursesMasterService().searchIndex
                      .search(query)
                      .where((m) => !used.contains(normalizeCourseCode(m.code)))
                      .take(30)
                      .toList();
              return SizedBox(
                height: 480,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                      child: Text(
                        'Add to $title',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: AppSearchField(
                        autofocus: true,
                        onChanged: (s) => update(() => query = s),
                        hint: 'Search by course code or title',
                      ),
                    ),
                    if (hits.isEmpty)
                      const Text('No new matches in this catalogue'),
                    Expanded(
                      child: ListView(
                        children: [
                          for (final match in hits)
                            ListTile(
                              title: Text(match.code),
                              subtitle: Text(
                                courses[normalizeCourseCode(match.code)]
                                        ?.title ??
                                    '',
                              ),
                              trailing: const Icon(Icons.add),
                              onTap: () => Navigator.pop(context, match.code),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
  );
}

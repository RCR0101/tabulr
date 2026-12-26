import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/cgpa/grade_tiles.dart';
import 'package:timetable_maker/widgets/cgpa/semester_list.dart';
import 'package:timetable_maker/widgets/common/app_tab_bar.dart';
import 'package:timetable_maker/widgets/common/empty_state_widget.dart';
import 'package:timetable_maker/widgets/common/shimmer_loading.dart';
import 'package:timetable_maker/widgets/shared_week_grid.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

import '../helpers/preview_harness.dart';

/// The controls and pages drawn with tiles, which need an account in the app.
void main() {
  setUpAll(loadPreviewFont);

  CourseEntry course(String code, double units, String? grade) => CourseEntry(
    courseCode: code,
    courseTitle: 'Course $code',
    credits: units,
    courseType: CourseType.normal,
    grade: grade,
  );
  final data = CGPAData(
    semesters: {
      '1-1': SemesterData(
        semesterName: '1-1',
        courses: [
          course('MATH F111', 3, 'A'),
          course('PHY F111', 3, 'B'),
          course('BITS F110', 2, 'A-'),
          course('PHY F110', 1, 'A'),
          course('CS F111', 4, 'B-'),
        ],
      ),
      '1-2': SemesterData(
        semesterName: '1-2',
        courses: [
          course('MATH F112', 3, 'D'),
          course('CHEM F111', 3, 'A'),
          course('BIO F111', 3, null),
          course('EEE F111', 5, 'B'),
        ],
      ),
    },
  );

  for (final (name, theme, light) in [
    ('github_light', AppTheme.githubDark, true),
    ('dracula_dark', AppTheme.draculaDark, false),
    ('gruvbox_light', AppTheme.gruvboxDark, true),
    ('amoled_dark', AppTheme.amoledDark, false),
  ]) {
    testWidgets('renders $name', (tester) async {
      usePreviewSurface(tester, const Size(840, 3000));
      final degree = AppWorkspaces.of(AppWorkspace.degree);
      final picked = <(int, int)>[];
      await tester.pumpWidget(
        RepaintBoundary(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme:
                light
                    ? ThemeService().getLightThemeData(theme)
                    : ThemeService().getDarkThemeData(theme),
            home: WorkspaceFrame(
              workspace: degree,
              workspaces: AppWorkspaces.all,
              entries: degree.entries,
              selectedId: degree.entries[1].id,
              onWorkspaceSelected: (_) {},
              onEntrySelected: (_) {},
              onSearch: () {},
              onTheme: () {},
              collapsed: false,
              onToggleCollapse: () {},
              child: AreaAccent(
                workspace: AppWorkspace.degree,
                child: Builder(
                  builder:
                      (context) => Scaffold(
                        appBar: AppDesign.appBar(context, title: 'Degree'),
                        body: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const DefaultTabController(
                              length: 3,
                              child: AppTabBar(
                                tabs: [
                                  Tab(text: 'Classes'),
                                  Tab(text: 'Needs'),
                                  Tab(text: 'Teachers'),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  FilterChip(
                                    label: const Text('Fits my week'),
                                    selected: true,
                                    onSelected: (_) {},
                                  ),
                                  FilterChip(
                                    label: const Text('No exams'),
                                    selected: false,
                                    onSelected: (_) {},
                                  ),
                                  ChoiceChip(
                                    label: const Text('Picked'),
                                    selected: true,
                                    onSelected: (_) {},
                                  ),
                                  SegmentedButton<bool>(
                                    segments: const [
                                      ButtonSegment(
                                        value: true,
                                        label: Text('Units'),
                                      ),
                                      ButtonSegment(
                                        value: false,
                                        label: Text('Hours'),
                                      ),
                                    ],
                                    selected: const {true},
                                    onSelectionChanged: (_) {},
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: GradeTiles(
                                courses: data.semesters['1-2']!.courses,
                                skipped: const {'MATH F112'},
                              ),
                            ),
                            SizedBox(
                              height: 230,
                              child: SemesterList(
                                semesters: const ['1-1', '1-2'],
                                data: data,
                                selected: 1,
                                onSelect: (_) {},
                                onAdd: () {},
                                onRemove: (_) {},
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(12),
                              child: SharedWeekGrid(
                                daysAcross: true,
                                people: [
                                  for (final (i, (who, busy)) in [
                                    ('Me', {'0-2', '2-2', '4-2', '1-7', '1-8'}),
                                    ('Asha', {'0-2', '0-3', '2-3', '3-5'}),
                                    ('Vik', {'0-2', '1-4', '3-4', '5-1'}),
                                  ].indexed)
                                    (
                                      name: who,
                                      color:
                                          AppDesign.timetableColors(context)[i],
                                      busy: busy,
                                    ),
                                ],
                                isPicked: (d, h) => d == 4 && h == 5,
                                onTap: (d, h) => picked.add((d, h)),
                              ),
                            ),
                            const Expanded(
                              child: EmptyStateWidget(
                                icon: Icons.menu_book_outlined,
                                title: 'No courses here yet',
                              ),
                            ),
                          ],
                        ),
                      ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // A shared free hour can be picked; one with someone in class cannot.
      await tester.tap(find.bySemanticsLabel('Mon 8:00, everyone free'));
      await tester.tap(
        find.bySemanticsLabel('Mon 10:00, Asha busy'),
        warnIfMissed: false,
      );
      expect(picked, [(0, 1)]);
      await capturePreview(tester, 'tile_pages_$name');
    });
  }

  testWidgets('a plan loads as the card it becomes', (tester) async {
    usePreviewSurface(tester, const Size(780, 1200));
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: const Scaffold(body: TimetableListSkeleton()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    expect(tester.takeException(), isNull);
    await capturePreview(tester, 'tile_pages_loading');
  });
}

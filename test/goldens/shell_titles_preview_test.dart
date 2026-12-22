import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/exam_seating_screen.dart';
import 'package:timetable_maker/screens/faq_screen.dart';
import 'package:timetable_maker/screens/sample_timetables_screen.dart';
import 'package:timetable_maker/services/data/exam_seating_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/app_tools.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';
import 'package:timetable_maker/widgets/workspace_navigation_scope.dart';

import '../helpers/preview_harness.dart';

/// Real shell pages inside the frame: a plain-title page with tabs (Samples),
/// an icon-title page (FAQ) and a single-page workspace (Exams). The rest of
/// the shell reaches Firebase on build.
/// The render pass for the shared app bar's title rule. Writes PNGs.
void main() {
  setUpAll(loadPreviewFont);

  final exam = ExamSeating(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures and Algorithms',
    examDate: '09 March 27 - 09:30 AM to 11:00 AM',
    rooms: [
      ExamRoom(roomNo: 'C-101', idFrom: '2022A7PS0001H', idTo: '2022A7PS0999H'),
    ],
  );

  final pages = <(String, String, Widget Function())>[
    (
      'samples',
      AppTool.sampleTimetables.name,
      () => SampleTimetablesScreen(courseLoader: () async => const []),
    ),
    ('faq', DrawerScreen.faq.name, () => const FaqScreen()),
    (
      'exams',
      DrawerScreen.examSeating.name,
      () => ExamSeatingScreen(
        initialExams: [exam],
        initialSelectedCourses: [exam],
        initialStudentId: '2022A7PS0042H',
      ),
    ),
  ];

  for (final (page, entryId, build) in pages) {
    final workspace = AppWorkspaces.all.firstWhere(
      (info) => info.entries.any((entry) => entry.id == entryId),
    );
    for (final (device, size) in [
      ('phone', const Size(820, 1700)),
      ('desktop', const Size(2400, 1600)),
    ]) {
      for (final (label, brightness) in previewBrightnesses) {
        final name = 'shell_titles_${page}_${device}_$label';
        testWidgets(name, (tester) async {
          usePreviewSurface(tester, size);
          await tester.pumpWidget(
            RepaintBoundary(
              key: const ValueKey('screen'),
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme:
                    brightness == Brightness.dark
                        ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                        : ThemeService().getLightThemeData(AppTheme.githubDark),
                home: WorkspaceFrame(
                  workspace: workspace,
                  workspaces: AppWorkspaces.all,
                  entries: workspace.entries,
                  selectedId: entryId,
                  onWorkspaceSelected: (_) {},
                  onEntrySelected: (_) {},
                  onSearch: () {},
                  onTheme: () {},
                  collapsed: false,
                  onToggleCollapse: () {},
                  child: build(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (page == 'samples' && device == 'desktop') {
            // Lent to the frame's header, not left in a row under the tabs.
            expect(
              tester.getCenter(find.byTooltip('Page info')).dy,
              lessThan(tester.getTopLeft(find.byType(WorkspaceTabs)).dy),
            );
          }
          await capturePreview(
            tester,
            name,
            boundaryFinder: find.byKey(const ValueKey('screen')),
          );
        });
      }
    }
  }
}

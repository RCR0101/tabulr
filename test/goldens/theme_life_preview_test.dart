import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/guide_content.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/common/empty_state_widget.dart';
import 'package:timetable_maker/widgets/guide_visuals.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

import '../helpers/preview_harness.dart';

const _dir = String.fromEnvironment('THEME_PREFIX', defaultValue: 'theme_life');

void main() {
  setUpAll(loadPreviewFont);

  for (final theme in AppTheme.values) {
    for (final (mode, brightness) in previewBrightnesses) {
      testWidgets('${theme.name} $mode', (tester) async {
        usePreviewSurface(tester, const Size(2300, 1500));
        final area = AppWorkspaces.of(AppWorkspace.degree);
        await tester.pumpWidget(
          RepaintBoundary(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme:
                  brightness == Brightness.light
                      ? ThemeService().getLightThemeData(theme)
                      : ThemeService().getDarkThemeData(theme),
              home: WorkspaceFrame(
                workspace: area,
                workspaces: AppWorkspaces.all,
                entries: area.entries,
                selectedId: 'electives',
                onWorkspaceSelected: (_) {},
                onEntrySelected: (_) {},
                onSearch: () {},
                onTheme: () {},
                collapsed: false,
                onToggleCollapse: () {},
                child: Builder(
                  builder:
                      (context) => Scaffold(
                        body: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppDesign.iconTitle(
                                context,
                                icon: Icons.fact_check_outlined,
                                title: theme.displayName,
                                subtitle: 'What is left to finish',
                              ),
                              const SizedBox(height: 16),
                              const Expanded(
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Card(
                                        child: SingleChildScrollView(
                                          child: GuideVisualFrame(visual:
                                            GuideVisual.examTimeline,
                                          ),
                                        ),
                                      ),
                                    ),
                                    Expanded(
                                      child: EmptyStateWidget(
                                        icon: Icons.school_outlined,
                                        title: 'Nothing here yet',
                                        subtitle: 'Add a course to begin.',
                                      ),
                                    ),
                                  ],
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
        await capturePreview(tester, '${_dir}_${theme.name}_$mode');
      });
    }
  }
}

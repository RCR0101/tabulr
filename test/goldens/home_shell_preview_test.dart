import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_stats.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/account_button.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/timetables/timetable_library_card.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// The home page (Timetables) inside the app shell, at phone and desktop.
///
/// `TimetablesScreen` itself subscribes to Firebase Auth in `initState`, so the
/// body here is its real app bar and real library cards without the list's
/// loading. Writes PNGs; asserts only that nothing threw.
void main() {
  setUpAll(loadPreviewFont);

  final courses = [
    makeCourse(courseCode: 'CS F211'),
    makeCourse(courseCode: 'MATH F211'),
    makeCourse(courseCode: 'EEE F111'),
  ];
  final timetable = makeTimetable(courses: courses, name: 'Sem 2 — plan A');

  // Long on purpose: the menu must show the whole address, not cut it.
  final signedIn = AccountButton.signedIn(
    name: 'Aarav Venkataraman Subramanian',
    email: 'f20240123@hyderabad.bits-pilani.ac.in',
    onProfile: () {},
    onSignOut: () {},
  );
  final guest = AccountButton.guest(onSignIn: () {});

  for (final (device, size) in [
    ('phone', const Size(820, 1700)),
    ('desktop', const Size(2400, 1600)),
  ]) {
    for (final (label, brightness, account, menu) in [
      for (final (label, brightness) in previewBrightnesses)
        (label, brightness, signedIn, false),
      ('guest_light', Brightness.light, guest, false),
      ('menu_light', Brightness.light, signedIn, true),
      ('menu_dark', Brightness.dark, signedIn, true),
      if (device == 'phone') ...[
        ('more_light', Brightness.light, signedIn, false),
        ('more_dark', Brightness.dark, signedIn, false),
      ],
    ]) {
      final name = 'home_shell_${device}_$label';
      testWidgets(name, (tester) async {
        usePreviewSurface(tester, size);
        final theme =
            brightness == Brightness.dark
                ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                : ThemeService().getLightThemeData(AppTheme.githubDark);
        final plan = AppWorkspaces.forScreen(DrawerScreen.timetables);
        await tester.pumpWidget(
          RepaintBoundary(
            key: const ValueKey('screen'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
            theme: theme,
            home: WorkspaceFrame(
              workspace: plan,
              workspaces: AppWorkspaces.all,
              entries: plan.entries,
              selectedId: DrawerScreen.timetables.name,
              onWorkspaceSelected: (_) {},
              onEntrySelected: (_) {},
              onSearch: () {},
              onTheme: () {},
              account: account,
              collapsed: false,
              onToggleCollapse: () {},
              child: Builder(
                builder:
                    (context) => Scaffold(
                      appBar: AppDesign.appBar(
                        context,
                        title: 'My timetables',
                        actions: [
                          IconButton(
                            onPressed: () {},
                            icon: const Icon(Icons.info_outline),
                          ),
                        ],
                      ),
                      body: ListView(
                        children: [
                          for (var i = 0; i < 2; i++)
                            TimetableLibraryCard(
                              timetable: timetable,
                              stats: TimetableStats.fromTimetable(timetable),
                              courseCodes: const [
                                'CS F211',
                                'MATH F211',
                                'EEE F111',
                              ],
                              totalCredits: 12,
                              creditBasis: CreditBasis.units,
                              accent: AppDesign.timetableColors(context)[i],
                              index: i,
                              isCustomSort: false,
                              canDelete: true,
                              updatedLabel: 'Edited 16 Dec',
                              onOpen: (_) {},
                              onInsights: () {},
                              onRename: () {},
                              onDuplicate: () {},
                              onDelete: () {},
                            ),
                        ],
                      ),
                    ),
              ),
            ),
          ),
          ),
        );
        await tester.pumpAndSettle();
        if (label.startsWith('more')) {
          await tester.tap(find.text('More'));
          await tester.pumpAndSettle();
        }
        if (menu) {
          await tester.tap(find.byType(CircleAvatar));
          await tester.pumpAndSettle();
          expect(find.text('Sign out'), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
        // The whole app, so the open menu (an overlay route) is in the shot.
        await capturePreview(
          tester,
          name,
          boundaryFinder: find.byKey(const ValueKey('screen')),
        );
      });
    }
  }
}

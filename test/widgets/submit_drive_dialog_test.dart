import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/acad_drives/submit_drive_dialog.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';
import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);
  tearDown(() => CoursesMasterService().resetForTest());
  for (final (name, width, scale) in [
    ('desktop', 960.0, 1.0),
    ('phone', 320.0, 1.35),
  ]) {
    testWidgets('optional course is single-select and clearable on $name', (
      t,
    ) async {
      usePreviewSurface(t, Size(width * 2, 1700));
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F211',
          title: 'Data Structures and Algorithms',
          credits: 4,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'CS F320',
          title: 'Foundations of Data Science',
          credits: 3,
          type: 'Normal',
        ),
      ]);
      final fields = List.generate(3, (_) => TextEditingController());
      addTearDown(() {
        for (final field in fields) {
          field.dispose();
        }
      });
      await t.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed:
                        () => AppDialog.open<void>(
                          context: context,
                          builder:
                              (_) => RepaintBoundary(
                                key: const ValueKey('dialog'),
                                child: SubmitDriveDialog(
                                  link: fields[0],
                                  title: fields[1],
                                  contributor: fields[2],
                                ),
                              ),
                        ),
                    child: const Text('Open'),
                  ),
            ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      Future<void> preview(String state) async => capturePreview(
        t,
        'share_drive_${name}_$state',
        boundaryFinder: find.byKey(const ValueKey('dialog')),
      );
      Future<void> tap(Finder finder) async {
        await t.ensureVisible(finder);
        await t.pumpAndSettle();
        await t.tap(finder);
        await t.pumpAndSettle();
      }

      await preview('empty');
      await tap(find.text('Choose a course'));
      expect(find.byType(CheckboxListTile), findsNothing);
      await t.enterText(find.byType(TextField).last, 'csf211');
      await t.pumpAndSettle();
      await tap(find.text('CS F211'));
      final selected = find.text('CS F211 · Data Structures and Algorithms');
      expect(selected, findsOneWidget);
      await preview('selected');
      await tap(selected);
      await tap(find.text('CS F320'));
      expect(find.textContaining('CS F320'), findsOneWidget);
      await tap(find.byTooltip('Clear course'));
      expect(find.text('Leave blank for multiple courses.'), findsOneWidget);
      await tap(find.text('Cancel'));
      expect(t.takeException(), isNull);
    });
  }
}

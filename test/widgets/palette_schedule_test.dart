import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    CoursesMasterService().seedForTest([]);
  });
  tearDown(() {
    CoursesMasterService().resetForTest();
    CommandPaletteActions.resetForTest();
  });
  final tt = makeTimetable(
    name: 'My week',
    courses: [
      makeCourse(
        courseCode: 'CS F212',
        courseTitle: 'Database Systems',
        sections: [
          makeSection(
            sectionId: 'L2',
            days: [DayOfWeek.Th],
            hours: [7, 8],
            instructor: 'Prof Roy',
            room: 'LT 2',
          ),
          makeSection(
            sectionId: 'L3',
            days: [DayOfWeek.M],
            hours: [2],
            room: 'Never selected',
          ),
        ],
        midSemExam: makeExam(
          date: DateTime(2027, 3, 12),
          timeSlot: TimeSlot.MS1,
        ),
        endSemExam: makeExam(date: DateTime(2027, 5, 14)),
      ),
      makeCourse(
        courseCode: 'CS F211',
        courseTitle: 'Data Structures',
        sections: [
          makeSection(days: [DayOfWeek.Th], hours: [2]),
        ],
        endSemExam: makeExam(date: DateTime(2027, 5, 11)),
      ),
    ],
  );

  for (final (name, width, scale) in [
    ('desktop', 1100.0, 1.0),
    ('phone', 390.0, 1.0),
    ('large', 320.0, 1.45),
  ]) {
    testWidgets('schedule answers and example selection on $name', (t) async {
      usePreviewSurface(t, Size(width * 2, 1688));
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
          home: Builder(
            builder:
                (context) => Scaffold(
                  body: TextButton(
                    onPressed:
                        () => CommandPalette.show(
                          context,
                          onNavigate: (_) {},
                          currentScreen: null,
                          activePlan: tt,
                        ),
                    child: const Text('Open'),
                  ),
                ),
          ),
        ),
      );
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      Future<void> query(String text) async {
        await t.enterText(find.byType(TextField), text);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }

      Future<void> preview(String what) async => capturePreview(
        t,
        'palette_${what}_$name',
        boundaryFinder: find.byKey(
          const ValueKey('command-palette-route-boundary'),
        ),
      );
      await query('/');
      await preview('examples');
      expect(find.text('classes today'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'free thu',
      );
      expect(find.text('Thursday · 8:00-8:50 AM'), findsOneWidget);
      expect(find.text('Thursday · 10AM–1:50 PM'), findsOneWidget);
      expect(find.text('Thursday · 4PM–5:50 PM'), findsOneWidget);
      await query('classes thursday');
      await preview('classes');
      final first = find.text('9:00-9:50 AM · CS F211 L1');
      final second = find.text('2PM–3:50 PM · CS F212 L2');
      expect(t.getTopLeft(first).dy, lessThan(t.getTopLeft(second).dy));
      await query('room dbms');
      expect(find.text('CS F212 L2 · LT 2'), findsOneWidget);
      expect(find.textContaining('Never selected'), findsNothing);
      await query('instructor csf212 l2');
      expect(find.text('CS F212 L2 · Prof Roy'), findsOneWidget);
      await query('classes monday');
      expect(find.text('No listed classes · Monday'), findsOneWidget);
      await query('exams');
      expect(
        t.getTopLeft(find.text('CS F212 · Midsem')).dy,
        lessThan(t.getTopLeft(find.text('CS F211 · Compre')).dy),
      );
      await query('compre dbms');
      expect(find.textContaining('14 May 2027'), findsOneWidget);
      expect(find.text('CS F212 · Midsem'), findsNothing);
      await query('free sun');
      expect(find.text('No Sunday slots in the timetable'), findsOneWidget);
      await query('? room dbms');
      expect(find.text('CS F212 L2 · LT 2'), findsNothing);
      if (name == 'desktop') {
        CourseScreen.offeredForTest = tt.availableCourses;
        CourseScreen.prerequisitesForTest = [];
        CourseScreen.signedInForTest = false;
        addTearDown(() {
          CourseScreen.offeredForTest = null;
          CourseScreen.prerequisitesForTest = null;
          CourseScreen.signedInForTest = null;
        });
        await query('where is dbms?');
        await t.sendKeyEvent(LogicalKeyboardKey.enter);
        await t.pumpAndSettle();
        expect(
          t.widget<CourseScreen>(find.byType(CourseScreen)).code,
          'CS F212',
        );
      }
    });
  }
  testWidgets('saved week flags missing times when checking availability', (
    t,
  ) async {
    final saved = makeTimetable(
      courses: [
        makeCourse(sections: [Section.unlisted()]),
      ],
    );
    CommandPaletteActions.setSavedTimetables([
      SavedTimetablePaletteItem(
        id: saved.id,
        name: saved.name,
        subtitle: 'Saved',
        onOpen: (_) {},
        timetable: saved,
      ),
    ]);
    await t.pumpWidget(
      MaterialApp(
        home: CommandPalette(
          currentScreen: null,
          onNavigate: (_) {},
          initialQuery: 'free tue',
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('Some times unknown'), findsOneWidget);
    expect(find.textContaining('Free in weekly timetable'), findsNothing);
  });
}

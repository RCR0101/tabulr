import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/widgets/quick_replace_view.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  setUpAll(loadPreviewFont);

  final dsa = makeCourse(
    courseCode: 'CS F211',
    courseTitle: 'Data Structures and Algorithms',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.M, DayOfWeek.W], hours: [2]),
      makeSection(sectionId: 'T1', type: SectionType.T, days: [DayOfWeek.F], hours: [4], instructor: 'BIJU K RAVEENDRAN'),
      makeSection(sectionId: 'T2', type: SectionType.T, days: [DayOfWeek.Th], hours: [5], instructor: 'APURBA DAS'),
      makeSection(sectionId: 'T3', type: SectionType.T, days: [DayOfWeek.T], hours: [1], instructor: 'ARUNA MALAPATI'),
    ],
  );
  final optics = makeCourse(
    courseCode: 'PHY F213',
    courseTitle: 'Optics',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.T, DayOfWeek.Th], hours: [1]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.S], hours: [3]),
    ],
  );
  final economics = makeCourse(
    courseCode: 'ECON F211',
    courseTitle: 'Principles of Economics',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.F], hours: [4]),
    ],
  );
  // Meets when Optics L1 does, so Optics has to move.
  final biology = makeCourse(
    courseCode: 'BIO F111',
    courseTitle: 'General Biology',
    sections: [
      makeSection(sectionId: 'L1', days: [DayOfWeek.T], hours: [1]),
    ],
  );
  final courses = [dsa, optics, biology, economics];
  SelectedSection pick(Course c, int i) => makeSelectedSection(
        courseCode: c.courseCode,
        sectionId: c.sections[i].sectionId,
        section: c.sections[i],
      );
  final selected = [pick(dsa, 0), pick(dsa, 1), pick(optics, 0)];

  Future<List<SelectedSection>?> Function() open(
    WidgetTester tester, {
    ThemeData? theme,
    bool accept = true,
    Map<String, List<String>> backups = const {},
  }) {
    List<SelectedSection>? applied;
    return () async {
      await tester.pumpWidget(RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Material(child: QuickReplaceView(
            availableCourses: courses,
            selectedSections: selected,
            backups: backups,
            onBackupsChanged: (_, __) {},
            onApply: (s) {
              applied = s;
              return accept;
            },
          )),
        ),
      ));
      await tester.pumpAndSettle();
      return applied;
    };
  }

  testWidgets('a full section lists what works, and "Full too" rules one out',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 3000));
    List<SelectedSection>? applied;
    await tester.pumpWidget(MaterialApp(
      home: Material(child: QuickReplaceView(
        availableCourses: courses,
        selectedSections: selected,
        onApply: (s) {
          applied = s;
          return false; // the editor refusing must leave the screen open
        },
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data Structures and Algorithms').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutorial T1'));
    await tester.pumpAndSettle();

    // T2 moves nothing, so it leads; T3 needs Optics to move.
    expect(find.text('Nothing else moves'), findsOneWidget);
    expect(find.textContaining('Also moves PHY F213 L1 to L2'), findsOneWidget);

    await tester.tap(find.text('Full too').first);
    await tester.pumpAndSettle();
    expect(find.text('Also full: T2'), findsOneWidget);
    expect(find.text('Nothing else moves'), findsNothing);

    await tester.tap(find.text('Use this week'));
    await tester.pumpAndSettle();
    expect({for (final s in applied!) '${s.courseCode} ${s.sectionId}'},
        {'CS F211 L1', 'CS F211 T3', 'PHY F213 L2'});
    expect(find.byType(QuickReplaceView), findsOneWidget);
  });

  testWidgets('a section you got but took off the week does not block every swap',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 3000));
    final session = Registration(makeTimetable(courses: courses, selectedSections: selected))
      ..mark('ECON F211 L1', 'registered');
    await tester.pumpWidget(MaterialApp(
      home: Material(child: QuickReplaceView(
        availableCourses: courses,
        selectedSections: selected,
        registration: session,
        onApply: (_) => true,
      )),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data Structures and Algorithms').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tutorial T1'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing else moves'), findsOneWidget);
  });

  testWidgets('courses with no sections are not listed', (tester) async {
    usePreviewSurface(tester, const Size(2600, 3000));
    final project = makeCourse(
      courseCode: 'CS F266',
      courseTitle: 'Study Project',
      sections: const [],
    );
    final placeholder = project.addableSections.first;
    await tester.pumpWidget(MaterialApp(
      home: Material(child: QuickReplaceView(
        availableCourses: [...courses, project],
        selectedSections: [
          ...selected,
          makeSelectedSection(
            courseCode: project.courseCode,
            sectionId: placeholder.sectionId,
            section: placeholder,
          ),
        ],
        onApply: (_) => true,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Optics'), findsWidgets);
    expect(find.textContaining('CS F266 ·'), findsNothing);
  });

  testWidgets('saved backups lead the list and carry over once one is used',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 3000));
    final saved = <String, List<String>>{};
    await tester.pumpWidget(MaterialApp(
      home: Material(child: QuickReplaceView(
        availableCourses: courses,
        selectedSections: selected,
        backups: const {'CS F211': ['BIO F111']},
        onBackupsChanged: (code, list) => saved[code] = list,
        onApply: (_) => true,
      )),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 backup'), findsOneWidget);
    // A course with backups opens straight on them.
    await tester.tap(find.text('Data Structures and Algorithms').first);
    await tester.pumpAndSettle();
    expect(find.text('Backup 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Save as a backup'));
    await tester.pumpAndSettle();
    expect(saved['CS F211'], ['BIO F111', 'ECON F211']);
    // It clashes and Economics doesn't, but it was the first choice.
    expect(
      tester.getTopLeft(find.text('General Biology').first).dy,
      lessThan(tester.getTopLeft(find.text('Principles of Economics').first).dy),
    );
    await tester.tap(find.text('General Biology').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this week'));
    await tester.pumpAndSettle();
    expect(saved['BIO F111'], ['ECON F211']);
  });

  testWidgets('swapping lists courses that fit before ones that clash',
      (tester) async {
    usePreviewSurface(tester, const Size(2600, 3000));
    await open(tester)();
    await tester.tap(find.text('Data Structures and Algorithms').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Swap the course'));
    await tester.pumpAndSettle();
    expect(find.text('Fits your week'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Principles of Economics').first).dy,
      lessThan(tester.getTopLeft(find.text('General Biology').first).dy),
    );
  });

  for (final (name, brightness) in previewBrightnesses) {
    for (final (kind, size) in [
      ('desktop', const Size(2600, 1700)),
      ('phone', const Size(820, 1700)),
    ]) {
      testWidgets('quick replace $kind — $name', (tester) async {
        usePreviewSurface(tester, size);
        await open(tester,
            backups: const {'CS F211': ['BIO F111']},
            theme: brightness == Brightness.dark
                ? ThemeService().getDarkThemeData(AppTheme.tabulr)
                : ThemeService().getLightThemeData(AppTheme.tabulr))();
        await tester.tap(find.text('Data Structures and Algorithms').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Section is full'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Tutorial T1'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'quick_replace_section_${kind}_$name');
        await tester.tap(find.text('Swap the course'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('General Biology'));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'quick_replace_course_${kind}_$name');
      });
    }
  }
}

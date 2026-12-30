import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/core/timetable_generator_controller.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/cgpa/first_visit.dart';
import 'package:timetable_maker/widgets/generator/quick_questions.dart';
import 'package:timetable_maker/widgets/registration_backups.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// The first steps of each guided page, and what their answers do.
void main() {
  setUpAll(loadPreviewFont);
  Widget app(Widget child, {bool dark = false}) => RepaintBoundary(
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: dark
          ? ThemeService().getDarkThemeData(AppTheme.githubDark)
          : ThemeService().getLightThemeData(AppTheme.githubDark),
      home: Scaffold(body: SafeArea(child: child)),
    ),
  );

  Registration week() => Registration(makeTimetable(courses: [
    makeCourse(courseCode: 'CS F363', courseTitle: 'Compiler Construction', sections: [
      makeSection(hours: [2]),
      makeSection(sectionId: 'L2', hours: [5]),
      makeSection(sectionId: 'L3', hours: [8]),
    ]),
    makeCourse(courseCode: 'CS F303', courseTitle: 'Computer Networks', sections: [makeSection(hours: [3])]),
    makeCourse(courseCode: 'CS F342', courseTitle: 'Computer Architecture', sections: [
      makeSection(hours: [4]),
      makeSection(sectionId: 'L2', hours: [6]),
    ]),
  ]));

  for (final (name, size, dark) in [
    ('phone', const Size(720, 1280), false),
    ('desktop', const Size(960, 1240), true),
  ]) {
    testWidgets('choosing backups asks the riskiest first and saves each answer - $name', (t) async {
      usePreviewSurface(t, size);
      final s = week();
      final saved = <String>[];
      await t.pumpWidget(app(dark: dark, BackupPlanner(
        session: s,
        items: s.week.selectedSections,
        shortlist: const {},
        save: (item, order) async {
          saved.add('${Registration.id(item)}: ${order.sections.join(', ')}');
          s.fallbacks['${item.courseCode} L'] = order.sections;
          return true;
        },
      )));
      await t.pumpAndSettle();
      expect(find.text('CS F342 L1'), findsOneWidget); // one other section; CS F363 has two
      await t.tap(find.text('L2'));
      await t.pumpAndSettle();
      await t.tap(find.text('Save and next'));
      await t.pumpAndSettle();
      expect(find.text('CS F363 L1'), findsOneWidget);
      await t.tap(find.text('L3'));
      await t.pumpAndSettle();
      await t.tap(find.text('L2'));
      await t.pumpAndSettle();
      await capturePreview(t, 'backups_${name}_ask');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(saved, ['CS F342 L1: L2', 'CS F363 L1: L3, L2']);
      expect(find.text('2 sections have a backup'), findsOneWidget);
      expect(find.text('CS F303 L1'), findsOneWidget); // nothing else fits
      await capturePreview(t, 'backups_${name}_done');
      expect(t.takeException(), isNull);
    });

    testWidgets('the generator asks three things - $name', (t) async {
      usePreviewSurface(t, size);
      final c = TimetableGeneratorController();
      addTearDown(c.dispose);
      var finished = false;
      await t.pumpWidget(app(dark: dark, QuickQuestions(
        controller: c,
        fromTimetable: const ['CS F303', 'CS F342', 'CS F363'],
        addCompulsory: () async {},
        onFinish: () => finished = true,
        onShowAll: () {},
      )));
      await t.pumpAndSettle();
      await capturePreview(t, 'questions_${name}_1');
      // Closing the branch pop-up without an answer asks again.
      await t.tap(find.text('My compulsory courses'));
      await t.pumpAndSettle();
      expect(find.text('Which courses?'), findsOneWidget);
      await t.tap(find.text('The 3 courses on my timetable'));
      await t.pumpAndSettle();
      await capturePreview(t, 'questions_${name}_2');
      await t.tap(find.text('Not before 9 AM'));
      await t.pumpAndSettle();
      await capturePreview(t, 'questions_${name}_3');
      await t.tap(find.text('Back'));
      await t.pumpAndSettle();
      await t.tap(find.text('Not before 10 AM'));
      await t.pumpAndSettle();
      await t.tap(find.text('Friday'));
      await t.pumpAndSettle();
      expect(finished, isTrue);
      expect(c.mandatoryCourses, ['CS F303', 'CS F342', 'CS F363']);
      expect(c.earliestStartSlot, 3);
      expect(c.freeDayPreference, [DayOfWeek.F]);
      expect(t.takeException(), isNull);
    });

    testWidgets('an empty CGPA record offers two ways in - $name', (t) async {
      usePreviewSurface(t, size);
      final tapped = <String>[];
      await t.pumpWidget(app(dark: dark, CgpaFirstVisit(
        onImport: () => tapped.add('import'),
        onByHand: () => tapped.add('hand'),
      )));
      await t.pumpAndSettle();
      await capturePreview(t, 'cgpa_first_$name');
      await t.tap(find.text('Import your performance sheet'));
      await t.tap(find.text('Add courses by hand'));
      expect(tapped, ['import', 'hand']);
    });
  }

  testWidgets('with two exams at once, backups say so', (t) async {
    usePreviewSurface(t, const Size(720, 1280));
    final exam = ExamSchedule(date: DateTime(2027, 3, 8), timeSlot: TimeSlot.MS1);
    final s = Registration(makeTimetable(courses: [
      makeCourse(courseCode: 'CS F303', midSemExam: exam, sections: [makeSection(hours: [2]), makeSection(sectionId: 'L2', hours: [5])]),
      makeCourse(courseCode: 'CS F342', midSemExam: exam, sections: [makeSection(hours: [3])]),
    ]));
    await t.pumpWidget(app(BackupPlanner(
      session: s, items: s.week.selectedSections, shortlist: const {}, save: (_, _) async => true)));
    await t.pumpAndSettle();
    expect(find.text('Fix the exam clash first'), findsOneWidget);
    expect(find.text('No other section fits'), findsNothing);
  });

  testWidgets('nothing overflows with a keyboard up or sideways', (t) async {
    for (final size in const [Size(720, 760), Size(1480, 720)]) {
      usePreviewSurface(t, size);
      final s = week();
      final c = TimetableGeneratorController();
      addTearDown(c.dispose);
      for (final page in [
        BackupPlanner(session: s, items: s.week.selectedSections, shortlist: const {}, save: (_, _) async => true),
        QuickQuestions(controller: c, fromTimetable: const ['CS F303'], addCompulsory: () async {}, onFinish: () {}, onShowAll: () {}),
        CgpaFirstVisit(onImport: () {}, onByHand: () {}),
      ]) {
        await t.pumpWidget(app(page));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      }
    }
  });
}

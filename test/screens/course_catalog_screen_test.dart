import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/services/data/course_descriptions.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import '../helpers/preview_harness.dart';

void main() {
  tearDown(() {
    CourseCatalogScreen.poolsForTest = null;
    CourseCatalogScreen.historyForTest = null;
    CourseCatalogScreen.offeringCodesForTest = null;
    CourseCatalogScreen.recordForTest = null;
    CoursesMasterService().clear();
  });

  testWidgets(
    'a failed history request offers retry without hiding the catalogue',
    (t) async {
      final read = Completer<CourseHistory>();
      CourseCatalogScreen.historyForTest = read.future;
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F211',
          title: 'Sample',
          credits: 4,
          type: 'Normal',
        ),
      ]);
      CourseCatalogScreen.recordForTest = AcademicRecord.empty;
      await t.pumpWidget(const MaterialApp(home: CourseCatalogScreen()));
      read.completeError(Exception('offline'));
      await t.pumpAndSettle();
      expect(find.text('CS F211'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(
        t
            .widget<ChoiceChip>(
              find.widgetWithText(ChoiceChip, 'Not offered now'),
            )
            .onSelected,
        isNull,
      );
      CourseCatalogScreen.historyForTest = CourseHistory.empty;
      await t.tap(find.text('Retry'));
      await t.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expect(
        find.textContaining('Offering history unavailable'),
        findsOneWidget,
      );
    },
  );

  for (final verified in [false, true]) {
    testWidgets(
      'empty history never invents offering results, timetable $verified',
      (t) async {
        CoursesMasterService().seedForTest([
          for (final code in ['CS F211', 'CS F212'])
            CourseMasterEntry(
              courseCode: code,
              title: 'Sample',
              credits: 4,
              type: 'Normal',
            ),
        ]);
        CourseCatalogScreen.historyForTest = CourseHistory.empty;
        CourseCatalogScreen.offeringCodesForTest = verified
            ? {'CS F211'}
            : null;
        CourseCatalogScreen.recordForTest = AcademicRecord.empty;
        await t.pumpWidget(const MaterialApp(home: CourseCatalogScreen()));
        await t.pumpAndSettle();
        expect(
          find.textContaining('Offering history unavailable'),
          findsOneWidget,
        );
        expect(find.text('2 courses'), findsOneWidget);
        for (final label in [
          'Offered now',
          'Not offered now',
          'No past record',
          'New this sem',
        ]) {
          final chip = t.widget<ChoiceChip>(
            find.widgetWithText(ChoiceChip, label),
          );
          expect(chip.onSelected != null, verified && label.endsWith('now'));
        }
        if (verified) {
          await t.tap(find.text('Not offered now'));
          await t.pumpAndSettle();
          expect(find.text('CS F211'), findsNothing);
          expect(find.text('CS F212'), findsOneWidget);
        }
      },
    );
  }

  testWidgets(
    'shows full master catalog with last-offered history and filters by pool & offering',
    (tester) async {
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F211',
          title: 'Data Structures & Algorithms',
          credits: 4,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'CS F320',
          title: 'Foundations of Data Science',
          credits: 3,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'BITS F499',
          title: 'Rare Special Topics',
          credits: 3,
          type: 'Normal',
        ),
      ]);

      CourseCatalogScreen.historyForTest = CourseHistory.fromBundle([
        {
          'term': '2025-26-2',
          'courses': {
            'CS F320': {
              'ic': ['ALICE'],
              'instructors': ['ALICE'],
              'sections': 1,
            },
          },
        },
        {
          'term': '2026-27-1',
          'courses': {
            'CS F211': {
              'ic': ['BOB'],
              'instructors': ['BOB'],
              'sections': 2,
            },
          },
        },
      ]);

      CourseCatalogScreen.poolsForTest = (_) async => const ElectivePools(
        cdcs: {'CS F211'},
        dels: {'CS F320'},
        huels: {},
      );
      CourseCatalogScreen.recordForTest = AcademicRecord.empty;

      await tester.pumpWidget(
        const MaterialApp(
          home: CourseCatalogScreen(initialBranch: 'A7'),
        ),
      );
      await tester.pumpAndSettle();

      // All three catalogue courses are visible regardless of the live timetable.
      expect(find.text('CS F211'), findsOneWidget);
      expect(find.text('CS F320'), findsOneWidget);
      expect(find.text('BITS F499'), findsOneWidget);
      expect(find.text('3 courses'), findsOneWidget);

      // History badges show current vs past vs no record.
      expect(find.textContaining('Offered this sem'), findsOneWidget);
      expect(find.textContaining('Last offered: Last semester'), findsOneWidget);
      expect(find.text('No record in the 2 semesters we have'), findsOneWidget);

      // Filter by DEL pool hides CDC and OPEL entries.
      await tester.tap(find.widgetWithText(ChoiceChip, 'DEL'));
      await tester.pumpAndSettle();
      expect(find.text('CS F320'), findsOneWidget);
      expect(find.text('CS F211'), findsNothing);
      expect(find.text('BITS F499'), findsNothing);

      // Tapping a course opens it, here beside the list.
      CourseScreen.offeredForTest = const [];
      addTearDown(() => CourseScreen.offeredForTest = null);
      await tester.tap(find.text('CS F320'));
      await tester.pumpAndSettle();
      expect(find.byType(CourseScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      // Reset to All pool and filter by "No past record".
      await tester.tap(find.widgetWithText(ChoiceChip, 'All').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('No past record'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('No past record'));
      await tester.pumpAndSettle();
      expect(find.text('1 course'), findsOneWidget);
      expect(find.text('BITS F499'), findsOneWidget);
      expect(find.text('CS F211'), findsNothing);
      expect(find.text('CS F320'), findsNothing);
    },
  );

  testWidgets('an elective filter never shows every course while its list loads or fails', (t) async {
    CoursesMasterService().seedForTest([
      CourseMasterEntry(courseCode: 'CS F211', title: 'Data Structures', credits: 4, type: 'Normal'),
      CourseMasterEntry(courseCode: 'CS F320', title: 'Data Science', credits: 3, type: 'Normal'),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    var answer = Completer<ElectivePools>();
    CourseCatalogScreen.poolsForTest = (_) => answer.future;
    await t.pumpWidget(const MaterialApp(home: CourseCatalogScreen(initialBranch: 'A7')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('CS F211'), findsOneWidget);
    await t.tap(find.widgetWithText(ChoiceChip, 'DEL'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('CS F211'), findsNothing);
    expect(find.text('Retry'), findsNothing); // still loading

    answer.completeError(Exception('offline'));
    await t.pumpAndSettle();
    expect(find.text('CS F211'), findsNothing);
    answer = Completer()..complete(const ElectivePools(cdcs: {'CS F211'}, dels: {'CS F320'}, huels: {}));
    await t.ensureVisible(find.text('Retry'));
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.text('CS F320'), findsOneWidget);
    expect(find.text('CS F211'), findsNothing);
  });

  testWidgets('phone returns from course details to the same search and offset', (t) async {
    usePreviewSurface(t, const Size(780, 1688));
    CoursesMasterService().seedForTest([
      for (var i = 10; i < 60; i++)
        CourseMasterEntry(courseCode: 'CS F2$i', title: 'Algorithms $i', credits: 4, type: 'Normal'),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    CourseScreen.offeredForTest = const [];
    CourseScreen.signedInForTest = false;
    addTearDown(() {
      CourseScreen.offeredForTest = null;
      CourseScreen.signedInForTest = null;
    });
    await t.pumpWidget(const MaterialApp(home: CourseCatalogScreen()));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'algorithms');
    await t.pump(const Duration(milliseconds: 250));
    await t.pumpAndSettle();
    final target = find.text('CS F225');
    await t.scrollUntilVisible(target, 260, scrollable: find.descendant(
        of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first);
    await t.pumpAndSettle();
    final y = t.getTopLeft(target).dy;
    await t.tap(target);
    await t.pumpAndSettle();
    expect(find.byType(CourseScreen), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('algorithms'), findsOneWidget);
    expect(t.getTopLeft(target).dy, closeTo(y, 1));
  });

  testWidgets('on a phone the filters scroll away and the search stays', (t) async {
    await loadPreviewFont();
    usePreviewSurface(t, const Size(780, 1688));
    CoursesMasterService().seedForTest([
      for (var i = 10; i < 60; i++)
        CourseMasterEntry(courseCode: 'CS F2$i', title: 'Algorithms $i', credits: 4, type: 'Normal'),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    await t.pumpWidget(RepaintBoundary(child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeService().getLightThemeData(AppTheme.githubDark), home: const CourseCatalogScreen())));
    await t.pumpAndSettle();
    expect(find.text('Name, code or topic'), findsOneWidget);
    await capturePreview(t, 'catalog_phone_top');
    await t.drag(find.text('CS F210'), const Offset(0, -400));
    await t.pumpAndSettle();
    await capturePreview(t, 'catalog_phone_scrolled');
    expect(find.text('50 courses').hitTestable(), findsNothing);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('on a phone one button holds the filters, and says what is on', (t) async {
    await loadPreviewFont();
    usePreviewSurface(t, const Size(780, 1688));
    CoursesMasterService().seedForTest([
      CourseMasterEntry(courseCode: 'CS F211', title: 'Data Structures', credits: 4, type: 'Normal'),
      CourseMasterEntry(courseCode: 'CS F320', title: 'Data Science', credits: 3, type: 'Normal'),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    CourseCatalogScreen.poolsForTest = (_) async =>
        const ElectivePools(cdcs: {'CS F211'}, dels: {'CS F320'}, huels: {});
    await t.pumpWidget(RepaintBoundary(child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeService().getLightThemeData(AppTheme.githubDark),
      home: const CourseCatalogScreen(initialBranch: 'A7'))));
    await t.pumpAndSettle();
    expect(find.byType(ChoiceChip), findsNothing);
    await t.tap(find.text('Filters'));
    await t.pumpAndSettle();
    await t.tap(find.text('Discipline (DEL)'));
    await t.pumpAndSettle();
    await capturePreview(t, 'catalog_phone_filters');
    await t.tap(find.text('Show 1 course'));
    await t.pumpAndSettle();
    expect(find.text('Filters · 1'), findsOneWidget);
    expect(find.text('CS F211'), findsNothing);
    expect(find.text('CS F320'), findsOneWidget);
    await t.tap(find.descendant(of: find.byType(InputChip), matching: find.byType(Icon)));
    await t.pumpAndSettle();
    expect(find.text('CS F211'), findsOneWidget);
    expect(find.text('Filters'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('the search keeps its focus when a phone keyboard leaves little room', (t) async {
    await loadPreviewFont();
    usePreviewSurface(t, const Size(720, 1280));
    CoursesMasterService().seedForTest([
      for (var i = 10; i < 60; i++)
        CourseMasterEntry(courseCode: 'CS F2$i', title: 'Algorithms $i', credits: 4, type: 'Normal'),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    await t.pumpWidget(RepaintBoundary(child: MaterialApp(
      theme: ThemeService().getLightThemeData(AppTheme.githubDark), home: const CourseCatalogScreen())));
    await t.pumpAndSettle();
    await t.showKeyboard(find.byType(TextField).first);
    t.view.viewInsets = const FakeViewPadding(bottom: 760);
    addTearDown(t.view.resetViewInsets);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.testTextInput.isVisible, isTrue);

    // The list can still be reached by scrolling the page.
    await t.drag(find.text('50 courses'), const Offset(0, -250));
    await t.pumpAndSettle();
    await capturePreview(t, 'catalog_keyboard');
    expect(find.textContaining('CS F2').hitTestable(), findsWidgets);
  });

  testWidgets('a course opens beside the list, and stays there', (
    tester,
  ) async {
    await loadPreviewFont();
    usePreviewSurface(tester, const Size(2600, 1600));
    CoursesMasterService().seedForTest([
      for (var i = 1; i < 9; i++)
        CourseMasterEntry(
          courseCode: 'CS F21$i',
          title: 'Course number $i',
          credits: 4,
          type: 'Normal',
        ),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    CourseScreen.offeredForTest = const [];
    CourseScreen.signedInForTest = false;
    addTearDown(() {
      CourseScreen.offeredForTest = null;
      CourseScreen.signedInForTest = null;
    });
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: const CourseCatalogScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('CS F212'));
    await tester.pumpAndSettle();
    expect(find.byType(CourseScreen), findsOneWidget);
    expect(find.text('CS F213'), findsOneWidget);
    await capturePreview(tester, 'catalog_panel');

    await tester.tap(find.text('CS F213'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<CourseScreen>(find.byType(CourseScreen)).code,
      'CS F213',
    );
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(CourseScreen), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (name, size, beside) in [
    ('a tablet held upright', const Size(1536, 2048), true),
    ('a small tablet beside its rail', const Size(1390, 2048), true),
    ('a phone on its side', const Size(1864, 860), false),
  ]) {
    testWidgets('on $name a course ${beside ? 'opens beside the list' : 'gets the whole page'}', (t) async {
      await loadPreviewFont();
      usePreviewSurface(t, size);
      CoursesMasterService().seedForTest([
        for (var i = 10; i < 40; i++)
          CourseMasterEntry(courseCode: 'CS F2$i', title: 'Algorithms $i', credits: 4, type: 'Normal'),
      ]);
      CourseCatalogScreen.historyForTest = CourseHistory.empty;
      CourseCatalogScreen.recordForTest = AcademicRecord.empty;
      CourseScreen.offeredForTest = const [];
      CourseScreen.signedInForTest = false;
      addTearDown(() {
        CourseScreen.offeredForTest = null;
        CourseScreen.signedInForTest = null;
      });
      await t.pumpWidget(RepaintBoundary(child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getLightThemeData(AppTheme.githubDark), home: const CourseCatalogScreen())));
      await t.pumpAndSettle();
      final row = find.text('Algorithms 11');
      await t.ensureVisible(row);
      await t.pumpAndSettle();
      final y = t.getTopLeft(row).dy;
      await t.tap(row);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byType(CourseScreen), findsOneWidget);
      expect(find.text('CS F212'), beside ? findsOneWidget : findsNothing);
      if (!beside) return;
      await capturePreview(t, 'catalog_tablet');
      expect((t.getTopLeft(row).dy - y).abs(), lessThan(120), reason: 'the list barely moves');
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(find.byType(CourseScreen), findsNothing);
    });
  }

  testWidgets('searching a topic finds courses that cover it, after named ones', (
    tester,
  ) async {
    await loadPreviewFont();
    usePreviewSurface(tester, const Size(2600, 1600));
    CourseDescriptions.forTest = {
      'BITS F464': 'Supervised and unsupervised models, neural networks.',
      'CS F320':
          'Vector spaces, matrices, probability and statistics for working with '
          'data; machine learning basics, regression and clustering.',
      'CS F211': 'Lists, trees, graphs, hashing and heaps.',
    };
    addTearDown(() {
      CourseDescriptions.forTest = null;
      CourseScreen.offeredForTest = null;
      CourseScreen.signedInForTest = null;
    });
    CoursesMasterService().seedForTest([
      for (final (code, title) in [
        ('CS F211', 'Data Structures & Algorithms'),
        ('CS F320', 'Foundations of Data Science'),
        ('ZZ F464', 'Machine Learning'),
      ])
        CourseMasterEntry(
          courseCode: code,
          title: title,
          credits: 3,
          type: 'Normal',
        ),
    ]);
    CourseCatalogScreen.historyForTest = CourseHistory.empty;
    CourseCatalogScreen.recordForTest = AcademicRecord.empty;
    CourseScreen.offeredForTest = const [];
    CourseScreen.signedInForTest = false;
    await tester.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeService().getLightThemeData(AppTheme.githubDark),
          home: const CourseCatalogScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'machine learning');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('CS F211'), findsNothing);
    expect(find.textContaining('Covers: …machine learning basics'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('ZZ F464')).dy,
      lessThan(tester.getTopLeft(find.text('CS F320')).dy),
    );

    await tester.tap(find.text('CS F320'));
    await tester.pumpAndSettle();
    expect(find.text('Not running this semester.'), findsOneWidget);
    await capturePreview(tester, 'catalog_topic_search');
    expect(tester.takeException(), isNull);
  });
}

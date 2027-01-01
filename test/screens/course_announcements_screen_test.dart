import 'dart:async';

import 'package:timetable_maker/services/data/student_features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

void main() {
  final said = <String>[];
  final post = find.widgetWithText(FilledButton, 'Post an update');

  Future<void> open(
    WidgetTester tester, {
    List<CourseAnnouncement> updates = const [],
    DateTime? suspendedUntil,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    said.clear();
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction, onNever}) => said.add(message);
    addTearDown(() {
      tester.view.reset();
      ToastService.presenter = null;
      CourseAnnouncementsScreen.timetablesForTest = null;
      CourseAnnouncementsScreen.announcementsStreamForTest = null;
      CourseAnnouncementsScreen.reputationStreamForTest = null;
      CourseAnnouncementsScreen.authorUidForTest = null;
    });
    CourseAnnouncementsScreen.authorUidForTest = 'me';
    CourseAnnouncementsScreen.timetablesForTest = () async => [
      makeTimetable(selectedSections: [
        makeSelectedSection(courseCode: 'CS F211', sectionId: 'L1'),
      ]),
    ];
    CourseAnnouncementsScreen.reputationStreamForTest = () => Stream.value(
      UserReputation(
        uid: 'me',
        lastActive: DateTime.now(),
        suspendedUntil: suspendedUntil,
      ),
    );
    CourseAnnouncementsScreen.announcementsStreamForTest = (_, __) => Stream.value(updates);
    await tester.pumpWidget(const MaterialApp(home: CourseAnnouncementsScreen()));
    await tester.pumpAndSettle();
  }

  CourseAnnouncement update({String author = 'other', String dispute = 'undisputed'}) =>
      CourseAnnouncement(
        id: 'a1',
        title: 'Quiz on Friday',
        courseCode: 'CS F211',
        campus: 'hyderabad',
        eventDate: DateTime.now().add(const Duration(days: 2)),
        authorUid: author,
        authorName: 'Someone',
        createdAt: DateTime.now(),
        disputeState: dispute,
      );

  testWidgets('campus pause leaves updates and reporting available', (tester) async {
    final access = StudentFeatures.instance;
    addTearDown(() => access.apply(null));
    await open(tester, updates: [update()]);
    access.apply({'updates_goa_off': true});
    await tester.pumpAndSettle();
    expect(post, findsOneWidget);
    access.apply({'updates_hyderabad_off': true});
    await tester.pumpAndSettle();
    expect(find.text('Quiz on Friday'), findsOneWidget);
    expect(post, findsNothing);
    expect(find.text('Helpful'), findsNothing);
    expect(find.byTooltip('More for this update'), findsOneWidget);
    access.apply(null);
    await tester.pumpAndSettle();
    expect(post, findsOneWidget);
  });

  testWidgets('an update that could not be posted keeps what was typed', (tester) async {
    await open(tester);
    await tester.tap(post);
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(
      of: find.byType(Dialog),
      matching: find.byType(AppDropdown<String>),
    ).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('CS F211').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), 'Quiz moved ${'x' * 300}');
    expect(
      tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text.length,
      200,
      reason: 'the rules refuse a longer title',
    );
    expect(PageLeaveWarningService().hasUnsavedChanges, isTrue);
    await tester.tap(find.text('Pick event date *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();

    // Firebase isn't up here, so posting fails.
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(said, ["Couldn't post announcement"]);
    expect(find.textContaining('Quiz moved'), findsOneWidget);
    // It can be tried again.
    await tester.tap(find.text('Post'));
    await tester.pumpAndSettle();
    expect(said, hasLength(2));

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(PageLeaveWarningService().hasUnsavedChanges, isFalse);
  });

  testWidgets('a suspended student can neither post nor report', (tester) async {
    await open(
      tester,
      updates: [update()],
      suspendedUntil: DateTime.now().add(const Duration(days: 3)),
    );
    await tester.tap(post);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More for this update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report a mistake'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(said, [
      'You are temporarily suspended from posting',
      'You are temporarily suspended',
    ]);
  });

  testWidgets('a report that could not be sent stays open and is undone', (tester) async {
    await open(tester, updates: [update()]);
    await tester.tap(find.byTooltip('More for this update'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Report a mistake'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'too short');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(said, isEmpty);

    const reason = 'The quiz is on Monday, not on Friday';
    await tester.enterText(find.byType(TextField).first, reason);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();
    expect(said, ["Couldn't submit flag"]);
    expect(find.text(reason), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More for this update'));
    await tester.pumpAndSettle();
    expect(find.text('Report a mistake'), findsOneWidget);
    expect(find.text('You reported this'), findsNothing);
  });

  testWidgets('a correction that could not be saved keeps what was typed', (tester) async {
    await open(tester, updates: [update(author: 'me', dispute: 'disputed')]);
    await tester.tap(find.text('Accept & Correct'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'It is on Monday');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save correction'));
    await tester.pumpAndSettle();
    expect(said, ["Couldn't accept correction"]);
    expect(find.text('It is on Monday'), findsOneWidget);
  });

  for (final (name, size, text) in [
    ('desktop', const Size(1300, 900), 1.0),
    ('phone', const Size(390, 844), 1.0),
    ('small', const Size(320, 700), 1.4),
  ]) {
    testWidgets('by date, with the exams between, on $name', (tester) async {
      await tester.runAsync(loadPreviewFont);
      await open(tester);
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final today = DateTime.now();
      DateTime away(int days) => DateTime(today.year, today.month, today.day + days);
      final courses = [
        makeCourse(courseCode: 'CS F303', courseTitle: 'Computer Networks',
            midSemExam: makeExam(date: away(60), timeSlot: TimeSlot.MS2), endSemExam: makeExam(date: away(120), timeSlot: TimeSlot.AN)),
        makeCourse(courseCode: 'CS F363', courseTitle: 'Compiler Construction',
            midSemExam: makeExam(date: away(-3), timeSlot: TimeSlot.MS1)),
        makeCourse(courseCode: 'AN F312', courseTitle: 'Aircraft Propulsion'),
      ];
      CourseAnnouncement said(String id, String code, String title, int days, {int hour = 10, String section = '',
              String body = '', int yes = 0, int no = 0, String state = 'unverified'}) =>
          CourseAnnouncement(id: id, title: title, courseCode: code, sectionId: section, campus: 'hyderabad', description: body,
              eventDate: away(days), startTime: TimeOfDay(hour: hour, minute: 0), authorUid: 'x', authorName: 'Rhea',
              createdAt: today.subtract(const Duration(hours: 2)), confirmCount: yes, denyCount: no, verificationState: state);
      final updates = StreamController<List<CourseAnnouncement>>();
      addTearDown(updates.close);
      CourseAnnouncementsScreen.timetablesForTest = () async => [
        makeTimetable(name: 'pilani loader', courses: courses, selectedSections: [
          for (final c in courses) makeSelectedSection(courseCode: c.courseCode, sectionId: 'L1'),
        ]),
      ];
      CourseAnnouncementsScreen.announcementsStreamForTest = (_, __) => updates.stream;
      await tester.pumpWidget(RepaintBoundary(child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
        home: const CourseAnnouncementsScreen(key: ValueKey('dated')),
      )));
      updates.add(const []);
      await tester.pumpAndSettle();
      expect(find.text('Nobody has posted for your courses yet'), findsOneWidget);
      expect(find.text('Midsem'), findsOneWidget, reason: 'the other one is over');
      await capturePreview(tester, 'updates_empty_$name');

      updates.add([
        said('b', 'CS F303', 'Room changed to F105', 1, hour: 15),
        said('a', 'CS F303', 'Quiz 1 in class', 1, section: 'L1', body: 'Chapters 1 to 3. Closed book.', yes: 6, state: 'community_verified'),
        said('c', 'CS F363', 'Lab moved to D314', 4, yes: 2, no: 1, state: 'contested'),
        said('d', 'AN F312', 'Assignment was due', -2),
      ]);
      await tester.pumpAndSettle();
      await capturePreview(tester, 'updates_$name');
      expect(find.text('Tomorrow'), findsOneWidget, reason: 'two on one day share it');
      expect(tester.getTopLeft(find.text('Quiz 1 in class')).dy, lessThan(tester.getTopLeft(find.text('Room changed to F105')).dy));
      expect(find.text('Assignment was due'), findsNothing);

      Future<void> tap(String chip) async {
        await tester.ensureVisible(find.widgetWithText(FilterChip, chip));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilterChip, chip));
        await tester.pumpAndSettle();
      }

      await tap('CS F363 · 1');
      expect(find.text('Lab moved to D314'), findsOneWidget);
      expect(find.text('Quiz 1 in class'), findsNothing);
      await tap('All');
      await tap('Past');
      expect(find.text('Assignment was due'), findsOneWidget);
      expect(find.text('Lab moved to D314'), findsNothing);
      expect(find.text('Midsem'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

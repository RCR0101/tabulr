import 'package:timetable_maker/services/data/student_features.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/test_data.dart';

void main() {
  final said = <String>[];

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
        ({required message, required type, actionLabel, onAction}) => said.add(message);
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
    expect(find.byTooltip('Post announcement'), findsOneWidget);
    access.apply({'updates_hyderabad_off': true});
    await tester.pumpAndSettle();
    expect(find.text('Quiz on Friday'), findsOneWidget);
    expect(find.byTooltip('Post announcement'), findsNothing);
    expect(find.text('Helpful'), findsNothing);
    expect(find.byTooltip('More for this update'), findsOneWidget);
    access.apply(null);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Post announcement'), findsOneWidget);
  });

  testWidgets('an update that could not be posted keeps what was typed', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Post announcement'));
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
    await tester.tap(find.byTooltip('Post announcement'));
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
}

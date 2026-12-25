import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/test_data.dart';

void main() {
  testWidgets('an update that could not be posted keeps what was typed', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    final said = <String>[];
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction}) => said.add(message);
    addTearDown(() {
      tester.view.reset();
      ToastService.presenter = null;
      CourseAnnouncementsScreen.timetablesForTest = null;
      CourseAnnouncementsScreen.announcementsStreamForTest = null;
      CourseAnnouncementsScreen.reputationStreamForTest = null;
    });
    CourseAnnouncementsScreen.timetablesForTest = () async => [
      makeTimetable(selectedSections: [
        makeSelectedSection(courseCode: 'CS F211', sectionId: 'L1'),
      ]),
    ];
    CourseAnnouncementsScreen.reputationStreamForTest =
        () => Stream.value(UserReputation.empty('me'));
    CourseAnnouncementsScreen.announcementsStreamForTest = (_, __) => Stream.value([]);
    await tester.pumpWidget(const MaterialApp(home: CourseAnnouncementsScreen()));
    await tester.pumpAndSettle();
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
}

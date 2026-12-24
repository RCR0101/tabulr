import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/announcement_source.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/user_reputation.dart';
import 'package:timetable_maker/screens/course_announcements_screen.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';

import 'package:timetable_maker/widgets/common/app_dialog.dart';

import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

/// Renders the Updates feed so the cards can be looked at.
void main() {
  setUpAll(loadPreviewFont);
  tearDown(() {
    CourseAnnouncementsScreen.timetablesForTest = null;
    CourseAnnouncementsScreen.announcementsStreamForTest = null;
    CourseAnnouncementsScreen.reputationStreamForTest = null;
    CourseAnnouncementsScreen.authorTiersForTest = null;
    CourseAnnouncementsScreen.authorUidForTest = null;
  });

  CourseAnnouncement post(
    String id,
    String title, {
    String description = '',
    String state = 'unverified',
    int confirms = 0,
    int denies = 0,
    int upvotes = 0,
    String author = 'a',
  }) => CourseAnnouncement(
    id: id,
    courseCode: 'CS F211',
    sectionId: 'L1',
    campus: 'hyderabad',
    title: title,
    description: description,
    eventDate: DateTime.now().add(const Duration(days: 6)),
    startTime: const TimeOfDay(hour: 9, minute: 0),
    endTime: const TimeOfDay(hour: 9, minute: 50),
    authorUid: author,
    authorName: 'Aarav Sharma',
    createdAt: DateTime.now().subtract(const Duration(hours: 2)),
    verificationState: state,
    confirmCount: confirms,
    denyCount: denies,
    upvotes: upvotes,
    source: const AnnouncementSource(
      type: SourceType.lmsLink,
      url: 'https://example.com',
    ),
  );

  for (final (name, brightness) in previewBrightnesses) {
    for (final (kind, size) in [
      ('desktop', const Size(2400, 1700)),
      ('phone', const Size(820, 1700)),
    ]) {
      testWidgets('updates $kind — $name', (tester) async {
        usePreviewSurface(tester, size);
        CourseAnnouncementsScreen.timetablesForTest =
            () async => [
              makeTimetable(
                selectedSections: [
                  makeSelectedSection(courseCode: 'CS F211', sectionId: 'L1'),
                ],
              ),
            ];
        CourseAnnouncementsScreen.reputationStreamForTest =
            () => Stream.value(UserReputation.empty('me'));
        CourseAnnouncementsScreen.authorTiersForTest = {
          'a': TrustTier.reliable,
        };
        CourseAnnouncementsScreen.authorUidForTest = 'me';
        CourseAnnouncementsScreen.announcementsStreamForTest =
            (_, __) => Stream.value([
              post(
                '1',
                'Quiz 1 moved to F101',
                description: 'Carry your ID card and arrive 10 minutes early.',
                state: 'community_verified',
                confirms: 5,
                upvotes: 3,
              ),
              post('2', 'No class on Friday', state: 'contested', confirms: 2, denies: 2),
              post('3', 'Assignment 2 is out', author: 'me'),
            ]);
        await tester.pumpWidget(
          RepaintBoundary(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme:
                  brightness == Brightness.dark
                      ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                      : ThemeService().getLightThemeData(AppTheme.githubDark),
              home: const CourseAnnouncementsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Right 5'), findsOneWidget);
        await capturePreview(tester, 'updates_${kind}_$name');
        await tester.tap(find.byTooltip('More for this update').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Report a mistake'));
        await tester.pumpAndSettle();
        expect(find.byType(AppDialogFrame), findsOneWidget);
        await capturePreview(tester, 'updates_flag_${kind}_$name');
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Post announcement'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(AppDialogFrame), findsOneWidget);
        await capturePreview(tester, 'updates_post_${kind}_$name');
      });
    }
  }
}

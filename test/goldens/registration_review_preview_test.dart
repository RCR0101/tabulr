import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/registration_tools.dart';
import '../helpers/preview_harness.dart';
import '../helpers/test_data.dart';

Registration _example() => Registration(
  makeTimetable(
    courses: [],
    selectedSections: [
      for (final (code, id) in const [
        ('CS F303', 'L1'),
        ('CS F363', 'L1'),
        ('CS F303', 'T1'),
        ('CS F303', 'P1'),
        ('CS F363', 'P2'),
        ('CS F364', 'L1'),
        ('AN F312', 'L1'),
        ('BIOT F422', 'L1'),
        ('CS F364', 'T4'),
      ])
        makeSelectedSection(courseCode: code, sectionId: id),
    ],
  ),
)..apply([
  '+CS F303 L1',
  '+CS F363 L1',
  '+CS F303 T1',
  '+CS F303 P1',
  '+CS F363 P2',
]);

Future<void> _open(
  WidgetTester t,
  Registration session,
  Size size, {
  bool dark = true,
  double scale = 1,
}) async {
  usePreviewSurface(t, size);
  final themes = ThemeService();
  await t.pumpWidget(
    RepaintBoundary(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme:
            dark
                ? themes.getDarkThemeData(AppTheme.tabulr)
                : themes.getLightThemeData(AppTheme.tabulr),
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
                (context) => Center(
                  child: TextButton(
                    onPressed: () => reviewRegistration(context, session),
                    child: const Text('open'),
                  ),
                ),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  setUpAll(loadPreviewFont);
  for (final (name, size, dark) in [
    ('phone', const Size(720, 1280), false),
    ('desktop', const Size(1440, 1260), true),
  ]) {
    testWidgets('review groups all sections of each course on $name', (
      t,
    ) async {
      await _open(t, _example(), size, dark: dark);
      expect(find.text('You have 5 of 9 sections on ERP'), findsOneWidget);
      expect(find.text('CS F303'), findsOneWidget);
      expect(find.text('CS F364'), findsOneWidget);
      expect(find.text('T4'), findsOneWidget);
      // What each section is, to check against ERP.
      expect(find.textContaining('F101'), findsNWidgets(9));
      expect(
        t.getTopLeft(find.text('CS F364')).dy,
        lessThan(t.getTopLeft(find.text('CS F303')).dy),
      );
      await capturePreview(t, 'registration_review_$name');
      await t.tap(find.text('Close'));
      await t.pumpAndSettle();
      expect(find.text('Review selection'), findsNothing);
    });
  }

  testWidgets(
    'mixed marks and swaps remain readable and copyable at large text sizes',
    (t) async {
      final session =
          _example()
            ..original.add('MATH F111 L1')
            ..apply(['+CS F303 L1', '-CS F303 T1', '+EEE F211 P1']);
      session.week.availableCourses.add(
        makeCourse(
          courseCode: 'CS F364',
          sections: [makeSection(), makeSection(sectionId: 'L2')],
        ),
      );
      session.week.selectedSections.removeWhere(
        (s) => Registration.id(s) == 'CS F364 L1',
      );
      session.week.selectedSections.add(
        makeSelectedSection(courseCode: 'CS F364', sectionId: 'L2'),
      );
      session.registered.add('CS F364 L2');
      String? copied;
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await _open(t, session, const Size(640, 1160), scale: 1.35);
      expect(find.text('CS F303'), findsOneWidget);
      for (final text in [
        'Full',
        'Swapped',
        'L1 → L2',
        'Not on this timetable',
        'Removed',
        'As planned',
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      await capturePreview(t, 'registration_review_mixed');
      final label = find.descendant(
        of: find.text('Copy review'),
        matching: find.byType(RichText),
      );
      expect(t.renderObject<RenderParagraph>(label).didExceedMaxLines, isFalse);
      await t.tap(find.text('Copy review'));
      await t.pumpAndSettle();
      expect(copied, contains('CS F364 · L1 → L2'));
      expect(copied, contains('On ERP, not on this timetable · EEE F211 P1'));
    },
  );
}

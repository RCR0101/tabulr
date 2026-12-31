import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/common/app_dialog.dart';

void main() {
  testWidgets('phone footer keeps icon labels and both tap targets visible', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder:
              (context) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: const TextScaler.linear(1.35)),
                child: Scaffold(
                  body: AppDialogFrame(
                    title: 'Registration',
                    content: const Text('Help'),
                    actions: [
                      Builder(
                        builder:
                            (_) => AppButton(
                              label: 'Read the guide',
                              icon: Icons.auto_stories_outlined,
                              variant: AppButtonVariant.ghost,
                              onTap: () {},
                            ),
                      ),
                      AppButton(label: 'Got it', onTap: () {}),
                    ],
                  ),
                ),
              ),
        ),
      ),
    );
    for (final label in ['Read the guide', 'Got it']) {
      final text = find.text(label);
      expect(text.hitTestable(), findsOneWidget);
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
      );
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('screen readers get a pop-up\'s title and subtitle', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: AppDialogFrame(
            title: 'The title',
            subtitle: 'The subtitle',
            content: Text('The body'),
            actions: [],
          ),
        ),
      ),
    );
    expect(
      tester.getSemantics(find.text('The title')),
      matchesSemantics(label: 'The title', namesRoute: true),
    );
    expect(
      tester.getSemantics(find.text('The subtitle')).label,
      'The subtitle',
    );
    handle.dispose();
  });
}

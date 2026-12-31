import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/screens/availability_workspace.dart';

void main() {
  for (final admin in [false, true]) {
    testWidgets('availability workspace, admin $admin', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 780);
      addTearDown(tester.view.reset);
      final calls = <String>[];
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          home: AvailabilityWorkspace(
            assignedCampus: admin ? null : 'goa',
            call: (args) async {
              calls.add(args['action']);
              if (args['action'] == 'start') return {'id': 'lease', 'now': now};
              if (args['action'] == 'publish') {
                expect(args['session'], 'lease');
                expect(args['snapshots'][0]['sections'][0]['status'], 'Closed');
                return {'ok': true};
              }
              return {
                'isAdmin': admin,
                'now': now,
                'until': now + 3600000,
                'version': 'v1',
                'term': '2026-2027_sem2',
                'enabled': false,
                'paused': false,
                'roster': [],
                'unmatched': 0,
                'courses': {
                  'CS F211': ['L1', 'L2'],
                },
                'preview': {},
              };
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Missing 2'), admin ? findsOneWidget : findsNothing);
      expect(find.text('Connect reader'), findsNothing);
      if (admin) {
        await tester.tap(find.byTooltip('Publishing settings and updaters'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show section availability'));
        await tester.pumpAndSettle();
        expect(find.text('Change student visibility?'), findsOneWidget);
        await tester.tap(find.text('Cancel'));
        await tester.pumpAndSettle();
        expect(calls, ['dashboard']);
      } else {
        expect(find.textContaining('My assignment'), findsOneWidget);
        expect(find.byType(Checkbox), findsNothing);
        expect(find.textContaining('Assign courses'), findsNothing);
      }
      await tester.ensureVisible(find.text('CS F211').last);
      await tester.tap(find.text('CS F211').last);
      await tester.pumpAndSettle();
      final record = find.byTooltip('Record CS F211 L1');
      await tester.ensureVisible(record);
      await tester.tap(record);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Closed'));
      await tester.pumpAndSettle();
      final seats = find.widgetWithText(TextField, 'Available seats');
      final capacity = find.widgetWithText(TextField, 'Capacity');
      final publish = find.widgetWithText(FilledButton, 'Publish');
      Future<void> enter(Finder field, String text) async {
        await tester.enterText(field, text);
        await tester.pumpAndSettle();
      }

      await enter(seats, '151');
      expect(find.text('Enter both counts or clear both.'), findsOneWidget);
      await enter(capacity, '150');
      expect(find.text('Available seats exceed capacity.'), findsOneWidget);
      expect(tester.widget<FilledButton>(publish).onPressed, isNull);
      for (final invalid in ['-1', '3.5', '0x42', '100001']) {
        await enter(seats, invalid);
        expect(tester.widget<FilledButton>(publish).onPressed, isNull);
        expect(find.textContaining('Enter a whole number'), findsOneWidget);
      }
      await enter(seats, '0');
      expect(tester.widget<FilledButton>(publish).onPressed, isNotNull);
      await enter(seats, '');
      expect(tester.widget<FilledButton>(publish).onPressed, isNull);
      await enter(capacity, '');
      await tester.tap(find.text('Publish'));
      await tester.pumpAndSettle();
      expect(calls, ['dashboard', 'start', 'publish', 'dashboard']);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'coverage filters count only active sections and keep selection',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1200, 800);
      addTearDown(tester.view.reset);
      final now = DateTime.now().millisecondsSinceEpoch;
      await tester.pumpWidget(
        MaterialApp(
          home: AvailabilityWorkspace(
            call:
                (args) async => {
                  'isAdmin': true,
                  'now': now,
                  'version': 'v1',
                  'term': '2026-2027_sem2',
                  'enabled': false,
                  'paused': false,
                  'roster': [],
                  'unmatched': 1,
                  'courses': {
                    'CS F211': ['L1'],
                    'CS F212': ['L1'],
                    'CS F213': ['L1'],
                  },
                  'preview': {
                    'CS F211': {
                      'L1': {'at': now - 10000, 'status': 'Open'},
                      'L2': {'at': now, 'status': 'Closed'},
                    },
                    'CS F212': {
                      'L1': {'at': now - 900000, 'status': 'Closed'},
                    },
                  },
                },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 fresh'), findsOneWidget);
      await tester.tap(find.text('Stale 1'));
      await tester.pumpAndSettle();
      expect(find.text('CS F211'), findsNothing);
      expect(find.text('CS F212'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Missing 1'));
      await tester.pumpAndSettle();
      expect(find.text('CS F213'), findsOneWidget);
      expect(find.text('CS F212'), findsNothing);
      expect(find.text('Assign 1 course'), findsOneWidget);
      await tester.tap(find.text('Assign 1 course'));
      await tester.pumpAndSettle();
      expect(find.text('CS F212'), findsOneWidget);
      expect(find.text('Updater email'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextField, 'Updater email'),
        'example@sample.test',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('24h'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Review assignment'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 course for 24 hours'), findsOneWidget);
      expect(find.textContaining('Semester 2, 2026–27'), findsWidgets);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('expiry closes the recording form and prevents publishing', (
    tester,
  ) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await tester.pumpWidget(
      MaterialApp(
        home: AvailabilityWorkspace(
          assignedCampus: 'goa',
          call: (args) async {
            expect(args['action'], 'dashboard');
            return {
              'isAdmin': false,
              'now': now,
              'version': 'v1',
              'term': '2026-2027_sem2',
              'until': now + 5000,
              'lastPublished': now - 10000,
              'courses': {
                'CS F211': ['L1'],
              },
            };
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Last upload'), findsOneWidget);
    await tester.tap(find.text('CS F211'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Record CS F211 L1'));
    await tester.pumpAndSettle();
    expect(find.text('Publish'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Publish'), findsNothing);
    expect(find.textContaining('Assignment expired'), findsOneWidget);
  });
}

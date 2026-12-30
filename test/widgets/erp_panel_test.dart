import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/erp_availability.dart';
import 'package:timetable_maker/widgets/erp_panel.dart';

void main() {
  testWidgets(
    'setup distinguishes cancellation, opening ERP and an existing tab',
    (tester) async {
      final results = <bool?>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder:
                  (context) => TextButton(
                    onPressed: () async {
                      results.add(
                        await showErpSetup(
                          context,
                          campus: 'Goa',
                          semester: 'SECOND SEMESTER 2026-2027',
                          courses: 3,
                        ),
                      );
                    },
                    child: const Text('Setup'),
                  ),
            ),
          ),
        ),
      );
      for (final choice in ['Cancel', 'Use open tab', 'Open ERP']) {
        await tester.tap(find.text('Setup'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Goa · SECOND SEMESTER 2026-2027'),
          findsOneWidget,
        );
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();
      }
      expect(results, [null, false, true]);
    },
  );

  testWidgets('setup and availability fit in the registration sidebar', (
    tester,
  ) async {
    var taps = 0;
    Future<void> show(ErpAvailability data) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 258,
                child: ErpPanel(data: data, toggle: () => taps++),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(const ErpAvailability('missing'));
    await tester.tap(find.text('Check again'));
    await show(const ErpAvailability('wrongTab'));
    expect(find.textContaining('Browse Course Catalog'), findsOneWidget);
    await tester.tap(find.text('Cancel setup'));
    await show(
      const ErpAvailability(
        'checking',
        current: 'CS F212',
        processed: 2,
        total: 3,
      ),
    );
    expect(find.text('2 of 3 checked'), findsOneWidget);
    await show(
      ErpAvailability(
        'connected',
        sections: const {
          'CS F212 L1': 'Open',
          'MATH F111 L1': 'Closed',
          'CS F212 P2': 'Open · 4 of 25 seats left',
        },
        checked: DateTime(2026, 1, 1, 10),
        next: DateTime(2026, 1, 1, 10, 15),
      ),
    );
    expect(find.textContaining('Next '), findsOneWidget);
    await tester.tap(find.text('Sections (3)'));
    await tester.pumpAndSettle();
    expect(find.text('CS F212'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('P2')).dy,
      lessThan(tester.getTopLeft(find.text('MATH F111')).dy),
    );
    await tester.tap(find.text('Disconnect from ERP'));
    expect(taps, 3);
  });
}

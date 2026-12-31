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

  test('detects Chromium, Firefox, and unsupported browsers', () {
    expect(
      detectErpBrowser(
        'Mozilla/5.0 Chrome/131.0.0.0 Safari/537.36',
      ).extensionsUrl,
      'chrome://extensions',
    );
    expect(
      detectErpBrowser(
        'Mozilla/5.0 Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0',
      ).extensionsUrl,
      'edge://extensions',
    );
    expect(
      detectErpBrowser(
        'Mozilla/5.0 Chrome/131.0.0.0 Safari/537.36 OPR/114.0.0.0',
      ).extensionsUrl,
      'opera://extensions',
    );
    expect(
      detectErpBrowser(
        'Mozilla/5.0 Chrome/131.0.0.0 Safari/537.36 Vivaldi/7.0',
      ).extensionsUrl,
      'vivaldi://extensions',
    );
    final firefox = detectErpBrowser(
      'Mozilla/5.0 (Macintosh; Intel Mac OS X 14.0; rv:133.0) Gecko/20100101 Firefox/133.0',
    );
    expect(firefox.supported, isTrue);
    expect(firefox.isFirefox, isTrue);
    expect(firefox.extensionsUrl, 'about:debugging#/runtime/this-firefox');
    expect(firefox.downloadUrl, contains('tabulr-erp-reader-firefox.zip'));
    expect(
      detectErpBrowser(
        'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15',
      ).supported,
      isFalse,
    );
    expect(detectErpBrowser('Android Chrome/131.0').supported, isFalse);
    expect(detectErpBrowser(null).extensionsUrl, 'chrome://extensions');
  });

  testWidgets('setup and availability fit in the registration sidebar', (
    tester,
  ) async {
    var taps = 0;
    var downloads = 0;
    final copied = <String>[];
    Future<void> show(ErpAvailability data, {String? userAgent}) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(
                width: 258,
                child: ErpPanel(
                  data: data,
                  toggle: () => taps++,
                  userAgent: userAgent,
                  onDownload: () => downloads++,
                  onCopyExtensionsUrl: copied.add,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(const ErpAvailability('off'));
    expect(find.text('Live seat check'), findsOneWidget);
    expect(find.text('Optional'), findsOneWidget);
    await tester.tap(find.text('Connect reader'));
    await show(
      const ErpAvailability('missing'),
      userAgent: 'Mozilla/5.0 Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0',
    );
    expect(find.text('ERP reader extension not found'), findsOneWidget);
    expect(find.text('Download extension (.zip)'), findsOneWidget);
    await tester.tap(find.text('Download extension (.zip)'));
    await tester.tap(find.text('Copy edge://extensions'));
    await tester.pump();
    expect(find.text('Copied edge://extensions'), findsOneWidget);
    expect(downloads, 1);
    expect(copied, ['edge://extensions']);
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    await tester.ensureVisible(find.text('Check again'));
    await tester.tap(find.text('Check again'));
    await tester.pump(const Duration(seconds: 2));

    await show(
      const ErpAvailability('missing'),
      userAgent:
          'Mozilla/5.0 (Macintosh; rv:133.0) Gecko/20100101 Firefox/133.0',
    );
    expect(find.text('Download Firefox add-on (.zip)'), findsOneWidget);
    expect(
      find.text('Copy about:debugging#/runtime/this-firefox'),
      findsOneWidget,
    );
    expect(find.textContaining('Load Temporary Add-on'), findsOneWidget);

    await show(
      const ErpAvailability('missing'),
      userAgent:
          'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15',
    );
    expect(find.textContaining('Use Record status'), findsOneWidget);
    expect(find.text('Download extension (.zip)'), findsNothing);
    expect(find.textContaining('Developer mode'), findsNothing);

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
        skipped: const ['BIO F111'],
        checked: DateTime(2026, 1, 1, 10),
        next: DateTime(2026, 1, 1, 10, 15),
      ),
    );
    expect(find.textContaining('Next '), findsOneWidget);
    expect(find.text('Unverified · BIO F111'), findsOneWidget);
    await tester.tap(find.text('Sections (3)'));
    await tester.pumpAndSettle();
    expect(find.text('CS F212'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('P2')).dy,
      lessThan(tester.getTopLeft(find.text('MATH F111')).dy),
    );
    await tester.tap(find.text('Disconnect'));
    expect(taps, 4);
  });
}

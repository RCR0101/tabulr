// Standalone Flutter diagnostics use mock storage outside the default test tree.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/screens/availability_workspace.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/widgets/account_button.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/theme_selector_widget.dart';
import '../../test/helpers/preview_harness.dart';

const devices = [
  ('phone', Size(360, 740), 1.0),
  ('large', Size(320, 640), 1.35),
  ('desktop', Size(1120, 800), 1.0),
];

class Audit {
  Audit(this.t, this.device, this.size, this.scale, {this.folder = 'core'});
  final WidgetTester t;
  final String device, folder;
  final Size size;
  final double scale;
  Future<void> open(Widget child) async {
    usePreviewSurface(t, size * 2);
    await t.pumpWidget(
      RepaintBoundary(
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme:
              device == 'phone'
                  ? ThemeService().getLightThemeData(AppTheme.tabulr)
                  : ThemeService().getDarkThemeData(AppTheme.tabulr),
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
          home: child,
        ),
      ),
    );
    await settle();
  }

  Future<void> settle() async {
    for (int i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 160));
    }
  }

  Future<void> tap(Finder target) async {
    await t.ensureVisible(target.first);
    await settle();
    await t.tap(target.first);
    await settle();
  }

  Future<void> press(String label) => tap(find.text(label));
  Future<void> shot(String name) async {
    final tag = '${name}_$device';
    final screen = t.firstRenderObject<RenderRepaintBoundary>(
      find.byType(RepaintBoundary),
    );
    final clipped = <String>[];
    for (final text in t.allRenderObjects.whereType<RenderParagraph>()) {
      if (!text.hasSize || !text.attached || text.debugNeedsLayout) continue;
      if (text.didExceedMaxLines &&
          (Offset.zero & size).overlaps(
            text.localToGlobal(Offset.zero) & text.size,
          )) {
        clipped.add(text.text.toPlainText());
      }
    }
    debugPrint('CAPTURE $tag ellipsis=$clipped');
    await t.runAsync(() async {
      final frame = await screen.toImage(pixelRatio: 2);
      final bytes = await frame.toByteData(format: ui.ImageByteFormat.png);
      final dir = Directory('build/interaction-audit/$folder')
        ..createSync(recursive: true);
      File(
        '${dir.path}/$tag.png',
      ).writeAsBytesSync(bytes!.buffer.asUint8List());
      frame.dispose();
    });
  }
}

void main() {
  setUpAll(loadPreviewFont);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService().initialize();
  });
  for (final (device, size, scale) in devices) {
    final codes = [
      for (int i = 0; i < 43; i++)
        '${['BIOT', 'CHEM', 'CS', 'MATH'][i % 4]} F${211 + i}',
    ]..sort();
    const email = 'f20231234@hyderabad.bits-pilani.ac.in';
    final now = DateTime.now().millisecondsSinceEpoch;
    Map<String, dynamic> dashboard(bool admin) => {
      'isAdmin': admin,
      'version': 'v1',
      'now': now,
      'until': now + 60000,
      'lastPublished': now - 120000,
      'term': '2026-2027_sem2',
      'enabled': true,
      'paused': false,
      'roster': [
        {
          'uid': 'test',
          'email': email,
          'codes': codes.take(40).toList(),
          'term': '2026-2027_sem2',
          'until': now + 3600000,
          'lastPublished': now - 300000,
        },
      ],
      'unmatched': 3,
      'courses': {
        for (final c in admin ? codes : codes.take(40))
          c: ['L1', 'L2', 'T1', 'P1'],
      },
      'preview': {
        for (final c in codes)
          c: {
            'L1': {
              'status': 'Open',
              'at': now - 120000,
              'seats': 13,
              'capacity': 220,
            },
            'L2': {'status': 'Closed', 'at': now - 920000},
          },
      },
    };
    testWidgets('assignment $device', (t) async {
      final a = Audit(t, device, size, scale);
      await a.open(
        AvailabilityWorkspace(
          call: (args) async {
            expect(args['action'], 'dashboard');
            return dashboard(true);
          },
        ),
      );
      await a.press('Select up to 40');
      await a.shot('selected');
      await a.press('40/40 selected');
      await a.shot('list');
      await t.enterText(
        find.widgetWithText(TextField, 'Search courses'),
        'csf213',
      );
      await a.settle();
      expect(find.text('1 of 40 courses'), findsOneWidget);
      await a.shot('filtered_courses');
      await a.tap(find.byTooltip('Close'));
      await a.press('Assign 40 courses');
      await a.shot('assign');
      await t.enterText(find.byType(TextField).last, email);
      await a.press('24h');
      await a.press('Review assignment');
      await a.shot('confirm');
      await a.press('Cancel');
      if (device != 'desktop') {
        await a.tap(find.byTooltip('Publishing settings and updaters'));
      }
      await t.ensureVisible(find.text(email));
      await a.settle();
      await a.shot('roster');
      await a.press('40 courses');
      expect(find.text('40 of 40 courses'), findsOneWidget);
      await a.tap(find.byTooltip('Close').last);
      await a.tap(find.byTooltip('Revoke access'));
      await a.shot('revoke');
      await a.press('Cancel');
      await a.tap(find.byTooltip('Change campus'));
      await a.shot('campuses');
    });
    testWidgets('manual $device', (t) async {
      final a = Audit(t, device, size, scale);
      await a.open(
        AvailabilityWorkspace(
          assignedCampus: 'goa',
          call: (args) async {
            expect(args['action'], 'dashboard');
            return dashboard(false);
          },
        ),
      );
      if (device != 'desktop') await a.press(codes.first);
      await a.shot('sections');
      await a.tap(find.byTooltip('Record ${codes.first} L1'));
      await a.press('Open');
      await t.enterText(
        find.widgetWithText(TextField, 'Available seats'),
        '151',
      );
      await t.enterText(find.widgetWithText(TextField, 'Capacity'), '150');
      await a.settle();
      await a.shot('invalid');
      expect(find.text('Available seats exceed capacity.'), findsOneWidget);
      expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Publish'))
            .onPressed,
        isNull,
      );
      if (device != 'desktop') {
        t.view.viewInsets = FakeViewPadding(bottom: size.height * .84);
        addTearDown(t.view.resetViewInsets);
        await a.settle();
        await a.shot('keyboard');
        t.view.resetViewInsets();
      }
      await t.pump(const Duration(seconds: 65));
      await a.settle();
      await a.shot('expired');
      expect(find.text('Publish'), findsNothing);
    });
    testWidgets('retry $device', (t) async {
      final a = Audit(t, device, size, scale);
      int load = 0;
      await a.open(
        AvailabilityWorkspace(
          call: (args) async {
            if (load++ == 0) throw const SocketException('Offline');
            return dashboard(true)..['paused'] = true;
          },
        ),
      );
      await a.shot('failure');
      await a.tap(find.byTooltip('Reload coverage'));
      await a.shot('paused');
      await a.press('Stale 43');
      await t.enterText(find.byType(TextField).first, 'ZZZZ');
      await a.settle();
      await a.shot('no_match');
    });
    testWidgets('theme $device', (t) async {
      final a = Audit(t, device, size, scale);
      await a.open(const Scaffold(body: ThemeSelectorWidget()));
      await a.press('Create theme');
      await t.enterText(find.byKey(const ValueKey('theme-hex')), 'oooooo');
      await a.settle();
      await a.shot('theme_error');
      await a.press('Accent');
      await a.shot('theme_accent');
    });
    testWidgets('account $device', (t) async {
      final a = Audit(t, device, size, scale);
      await a.open(
        Scaffold(
          appBar: AppBar(
            actions: [
              AccountButton.signedIn(
                name: 'Aarav Venkataraman Subramanian',
                email: email,
                onProfile: () {},
                onAvailability: () {},
                onSignOut: () {},
              ),
            ],
          ),
        ),
      );
      await a.tap(find.byTooltip('Account'));
      await a.shot('account');
      await a.press('Section availability');
    });
    testWidgets('search $device', (t) async {
      final a = Audit(t, device, size, scale);
      await a.open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => Center(
                  child: TextButton(
                    onPressed:
                        () => CommandPalette.show(
                          ctx,
                          onNavigate: (_) {},
                          currentScreen: null,
                          activePlan: DemoData.timetable,
                          onToggleTheme: () {},
                        ),
                    child: const Text('Open'),
                  ),
                ),
          ),
        ),
      );
      await a.press('Open');
      for (final (label, query) in [
        ('missing', 'ZZZ F99999'),
        ('repair', 'CS F211 P1 full'),
        ('slot', 'free thu 2pm'),
        ('registration', 'registration mode'),
      ]) {
        await t.enterText(find.byType(TextField).last, query);
        await a.settle();
        await a.shot('search_$label');
      }
    });
  }
}

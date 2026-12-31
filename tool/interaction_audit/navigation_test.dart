// Standalone Flutter diagnostics use mock storage outside the default test tree.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'package:timetable_maker/utils/design_constants.dart';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/core/erp_availability.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/screens/auth_screen.dart';
import 'package:timetable_maker/widgets/account_button.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/erp_panel.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import 'package:timetable_maker/utils/page_info_helper.dart';
import '../../test/helpers/preview_harness.dart';
import 'core_test.dart' show Audit, devices;

void main() {
  setUpAll(loadPreviewFont);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ThemeService().initialize();
  });
  for (final (device, size, scale) in devices) {
    testWidgets('help $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'help');
      late BuildContext ctx;
      await a.open(
        Scaffold(
          body: Builder(
            builder: (c) {
              ctx = c;
              return const SizedBox();
            },
          ),
        ),
      );
      for (final info in PageInfoHelper.all) {
        if (!ctx.mounted) fail('Detached host');
        PageInfoHelper.show(ctx, info);
        await a.settle();
        final name = info.title.toLowerCase().replaceAll(
          RegExp('[^a-z0-9]+'),
          '_',
        );
        await a.shot(name);
        expect(find.text('Got it').hitTestable(), findsOneWidget);
        await a.press('Got it');
        expect(find.text('Got it'), findsNothing);
      }
    });
    testWidgets('sign-in failure and interrupted guest $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'navigation');
      AppRoutes.pendingShareCode = 'b3c1d2e4-0000-4000-8000-000000000000';
      addTearDown(() => AppRoutes.pendingShareCode = null);
      final result = Completer<AuthSignInResult>();
      await a.open(
        AuthScreen(
          signInWithGoogle: () => result.future,
          continueAsGuest: () async => throw StateError('No storage'),
        ),
      );
      await a.tap(find.byKey(const ValueKey('google-sign-in-button')));
      await a.shot('signing_in');
      result.completeError(Exception('Network unavailable'));
      await a.settle();
      await a.shot('sign_in_error');
      await a.press('OK');
      await a.tap(find.byKey(const ValueKey('guest-sign-in-button')));
      await a.shot('guest_error');
      await a.press('OK');
    });
    testWidgets('shell $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'navigation');
      final area = AppWorkspaces.all[1];
      final actions = <String>[];
      await a.open(
        WorkspaceFrame(
          workspace: area,
          workspaces: AppWorkspaces.all,
          entries: area.entries,
          selectedId: area.entries.first.id,
          onWorkspaceSelected: (w) => actions.add(w.toString()),
          onEntrySelected: (e) => actions.add(e.toString()),
          onSearch: () {},
          onTheme: () {},
          account: AccountButton.guest(onSignIn: () {}),
          collapsed: false,
          onToggleCollapse: () {},
          child: Builder(
            builder:
                (ctx) => Scaffold(
                  appBar: AppDesign.appBar(
                    ctx,
                    title: area.entries.first.label,
                  ),
                ),
          ),
        ),
      );
      await a.shot('navigation');
      if (device != 'desktop') {
        await a.press('More');
        await a.shot('more');
        await a.press('Help & support');
      } else {
        await a.press(area.entries.last.label);
      }
      expect(actions, isNotEmpty);
    });
    testWidgets('reader $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'navigation');
      await a.open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => Center(
                  child: TextButton(
                    onPressed:
                        () => showErpSetup(
                          ctx,
                          campus: 'Hyderabad',
                          semester: 'SECOND SEMESTER 2026-2027',
                          courses: 40,
                        ),
                    child: const Text('Setup'),
                  ),
                ),
          ),
        ),
      );
      await a.press('Setup');
      await a.shot('reader_setup');
      await a.press('Cancel');
      if (device != 'desktop') return;
      for (final s in [
        'missing',
        'firefox',
        'wrongTab',
        'ended',
        'checking',
        'connected',
      ]) {
        final data = ErpAvailability(
          s == 'firefox' ? 'missing' : s,
          processed: 3,
          total: 40,
          current: 'CS F211',
          sections:
              s == 'connected'
                  ? {
                    for (int i = 0; i < 15; i++)
                      'BIOT F${211 + i} P1': 'Open · 4 of 125 seats left',
                  }
                  : {},
          skipped:
              s == 'connected'
                  ? [for (int i = 0; i < 10; i++) 'MATH F${211 + i}']
                  : [],
        );
        await a.open(
          Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: SingleChildScrollView(
                  child: ErpPanel(
                    data: data,
                    toggle: () {},
                    userAgent:
                        s == 'firefox'
                            ? 'Mozilla/5.0 (Macintosh; rv:133.0) Gecko/20100101 Firefox/133.0'
                            : null,
                    onCopyExtensionsUrl: (_) {},
                    onDownload: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        if (s == 'connected') await a.press('Sections (15)');
        await a.shot('reader_$s');
      }
    });
  }
}

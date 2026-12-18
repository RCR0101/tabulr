import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/connect_ai_dialog.dart';

import '../helpers/preview_harness.dart';

void main() {
  late List<Uri> opened;
  late List<String> copied;

  Future<void> pump(WidgetTester tester, {Size size = const Size(780, 1600), Brightness b = Brightness.light}) async {
    opened = [];
    copied = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    usePreviewSurface(tester, size);
    await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('screen'),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: b == Brightness.dark
            ? ThemeService().getDarkThemeData(AppTheme.githubDark)
            : ThemeService().getLightThemeData(AppTheme.githubDark),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                ToastService.init(context); // as AppShell does
                ConnectAi.show(context, open: (u) async => opened.add(u));
              },
              child: const Text('go'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
  }

  Future<void> tapOn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  test('only accounts the server signs in see the button', () {
    expect(ConnectAi.isFor('f20220123H'), isTrue);
    expect(ConnectAi.isFor('f20220123P'), isTrue);
    expect(ConnectAi.isFor('f20220123G'), isTrue);
    expect(ConnectAi.isFor('f20220123D'), isFalse); // Dubai
    expect(ConnectAi.isFor(null), isFalse); // a guest or personal Google account
    // Switched off by an admin: gone for students, kept for admins.
    expect(ConnectAi.isFor('f20220123H', off: true), isFalse);
    expect(ConnectAi.isFor('f20220123H', off: true, admin: true), isTrue);
    expect(ConnectAi.isFor(null, admin: true), isTrue);
  });

  test('install links carry the server in each vendor\'s format', () {
    expect(
      ConnectAi.claudeUrl.toString(),
      'https://claude.ai/customize/connectors?modal=add-custom-connector&connectorName=Tabulr'
      '&connectorUrl=https%3A%2F%2Ftabulr-mcp.dalmia-aryan.workers.dev%2Fmcp',
    );
    final vs = ConnectAi.vsCodeUrl.toString();
    expect(vs, startsWith('vscode:mcp/install?%7B'));
    expect(jsonDecode(Uri.decodeComponent(vs.split('?').last)),
        {'name': 'tabulr', 'type': 'http', 'url': AppUrls.mcpServer});
    final cursor = ConnectAi.cursorUrl;
    expect(cursor.toString(), startsWith('cursor://anysphere.cursor-deeplink/mcp/install?name=tabulr&config='));
    expect(jsonDecode(utf8.decode(base64Decode(cursor.queryParameters['config']!))), {'url': AppUrls.mcpServer});
    expect(jsonDecode(ConnectAi.configJson),
        {'mcpServers': {'tabulr': {'type': 'http', 'url': AppUrls.mcpServer}}});
  });

  testWidgets('Claude opens straight from the first dialog', (tester) async {
    await pump(tester);
    await tapOn(tester, find.text('Claude'));
    expect(opened, [ConnectAi.claudeUrl]);
  });

  testWidgets('ChatGPT shows the steps, copies the address and opens Plugins', (tester) async {
    await pump(tester);
    await tapOn(tester, find.text('ChatGPT'));
    expect(find.textContaining('Add custom MCP server'), findsOneWidget);
    await tapOn(tester, find.byTooltip('Copy address'));
    await tapOn(tester, find.text('Open ChatGPT'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(copied, [AppUrls.mcpServer]);
    expect(opened, [ConnectAi.chatGptUrl]);
  });

  testWidgets('other assistants get the address, links, commands and config', (tester) async {
    await pump(tester);
    await tapOn(tester, find.text('Other assistants'));
    await tapOn(tester, find.text('VS Code'));
    await tapOn(tester, find.text('Cursor'));
    expect(opened, [ConnectAi.vsCodeUrl, ConnectAi.cursorUrl]);
    for (var i = 0; i < ConnectAi.commands.length; i++) {
      await tapOn(tester, find.byTooltip('Copy command').at(i));
    }
    await tapOn(tester, find.byTooltip('Copy config'));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(copied, [for (final c in ConnectAi.commands) c.$2, ConnectAi.configJson]);
    expect(tester.takeException(), isNull);
  });

  // PREVIEW=1 flutter test ... writes test/goldens/connect_ai_*.png to look at.
  for (final (device, size) in [('phone', const Size(820, 2500)), ('desktop', const Size(2000, 2100))]) {
    for (final (label, b) in previewBrightnesses) {
      for (final page in ['start', 'ChatGPT', 'Other assistants']) {
        testWidgets('preview $device $label $page', (tester) async {
          await loadPreviewFont();
          await pump(tester, size: size, b: b);
          if (page != 'start') await tapOn(tester, find.text(page));
          await capturePreview(
            tester,
            'connect_ai_${device}_${label}_${page.split(' ').first.toLowerCase()}',
            boundaryFinder: find.byKey(const ValueKey('screen')),
          );
        }, skip: Platform.environment['PREVIEW'] == null);
      }
    }
  }
}

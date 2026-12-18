import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/connect_ai_card.dart';

void main() {
  Widget host(Widget child, [Brightness b = Brightness.light]) => MaterialApp(
        theme: ThemeData(brightness: b, fontFamily: 'Inter'),
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)),
      );

  test('only campuses the server signs in see the card', () {
    expect(ConnectAiCard.isFor('f20220123H'), isTrue);
    expect(ConnectAiCard.isFor('f20220123P'), isTrue);
    expect(ConnectAiCard.isFor('f20220123G'), isTrue);
    expect(ConnectAiCard.isFor('f20220123D'), isFalse); // Dubai
    expect(ConnectAiCard.isFor(null), isFalse); // a personal Google account
    // Switched off by an admin: gone for students, kept for admins.
    expect(ConnectAiCard.isFor('f20220123H', off: true), isFalse);
    expect(ConnectAiCard.isFor('f20220123H', off: true, admin: true), isTrue);
    expect(ConnectAiCard.isFor(null, admin: true), isTrue);
  });

  testWidgets('Claude opens with the address filled in', (tester) async {
    final opened = <Uri>[];
    await tester.pumpWidget(host(ConnectAiCard(openUrl: (u) async => opened.add(u))));
    await tester.tap(find.text('Connect to Claude'));
    await tester.pumpAndSettle();
    expect(
      opened.single.toString(),
      'https://claude.ai/customize/connectors?modal=add-custom-connector&connectorName=Tabulr'
      '&connectorUrl=https%3A%2F%2Ftabulr-mcp.dalmia-aryan.workers.dev%2Fmcp',
    );
  });

  testWidgets('ChatGPT shows the steps, copies the address and opens Plugins', (tester) async {
    final opened = <Uri>[];
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text'] as String);
      return null;
    });
    tester.view
      ..physicalSize = const Size(390, 800)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(host(ConnectAiCard(openUrl: (u) async => opened.add(u))));
    ToastService.init(tester.element(find.byType(ConnectAiCard))); // as AppShell does
    await tester.tap(find.text('Connect to ChatGPT'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Add custom MCP server'), findsOneWidget);
    final copy = find.descendant(of: find.byType(AlertDialog), matching: find.text('Copy address'));
    await tester.ensureVisible(copy);
    await tester.tap(copy);
    final open = find.text('Open ChatGPT');
    await tester.ensureVisible(open);
    await tester.tap(open);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    expect(copied, [AppUrls.mcpServer]);
    expect(opened.single.toString(), 'https://chatgpt.com/plugins');
  });

  // PREVIEW_DIR=/tmp/x flutter test ... writes pictures to look at.
  final dir = Platform.environment['PREVIEW_DIR'];
  for (final b in Brightness.values) {
    for (final dialog in [false, true]) {
      testWidgets('preview ${b.name} dialog=$dialog', (tester) async {
        final font = File('assets/fonts/Inter.ttf').readAsBytesSync();
        await (FontLoader('Inter')..addFont(Future.value(ByteData.view(font.buffer)))).load();
        tester.view
          ..physicalSize = const Size(780, 1400)
          ..devicePixelRatio = 2;
        addTearDown(tester.view.reset);
        final key = GlobalKey();
        await tester.pumpWidget(RepaintBoundary(key: key, child: host(const ConnectAiCard(), b)));
        if (dialog) {
          await tester.tap(find.text('Connect to ChatGPT'));
          await tester.pumpAndSettle();
        }
        await tester.runAsync(() async {
          final image = await (key.currentContext!.findRenderObject()! as dynamic).toImage(pixelRatio: 1.5) as ui.Image;
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('$dir/ai_${b.name}_$dialog.png').writeAsBytesSync(png!.buffer.asUint8List());
        });
      }, skip: dir == null);
    }
  }
}

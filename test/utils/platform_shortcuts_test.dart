import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/platform_shortcuts.dart';

void main() {
  testWidgets('uses Apple symbols on macOS/iOS and Ctrl on Windows/Linux',
      (tester) async {
    Future<Map<String, String>> labelsFor(TargetPlatform platform) async {
      late Map<String, String> out;
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(platform),
          theme: ThemeData(platform: platform),
          home: Builder(
            builder: (context) {
              out = {
                'palette': PlatformShortcuts.commandPalette(context),
                'save': PlatformShortcuts.save(context),
                'undo': PlatformShortcuts.undo(context),
                'redo': PlatformShortcuts.redo(context),
              };
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      return out;
    }

    for (final apple in [TargetPlatform.macOS, TargetPlatform.iOS]) {
      expect(await labelsFor(apple), {
        'palette': '⌘K',
        'save': '⌘S',
        'undo': '⌘Z',
        'redo': '⇧⌘Z',
      });
    }

    for (final other in [TargetPlatform.windows, TargetPlatform.linux]) {
      expect(await labelsFor(other), {
        'palette': 'Ctrl+K',
        'save': 'Ctrl+S',
        'undo': 'Ctrl+Z',
        'redo': 'Ctrl+Shift+Z',
      });
    }
  });
}

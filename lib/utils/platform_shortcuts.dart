import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Shortcut labels: `⌘` on macOS and iOS, `Ctrl+...` elsewhere. Pass a
/// [BuildContext] so tests can override the platform.
abstract final class PlatformShortcuts {
  static bool isApple([BuildContext? context]) {
    final platform =
        context != null ? Theme.of(context).platform : defaultTargetPlatform;
    return platform == TargetPlatform.macOS || platform == TargetPlatform.iOS;
  }

  static String commandPalette([BuildContext? context]) =>
      isApple(context) ? '⌘K' : 'Ctrl+K';

  static String save([BuildContext? context]) =>
      isApple(context) ? '⌘S' : 'Ctrl+S';

  static String undo([BuildContext? context]) =>
      isApple(context) ? '⌘Z' : 'Ctrl+Z';

  static String redo([BuildContext? context]) =>
      isApple(context) ? '⇧⌘Z' : 'Ctrl+Shift+Z';

  static String get enter => '↵';
  static String get escape => 'Esc';
  static String get arrows => '↑↓';
}

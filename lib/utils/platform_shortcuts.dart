import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Platform-aware keyboard shortcut labels so macOS/iOS users see `⌘` symbols
/// and Windows/Linux/Android users see `Ctrl+...`.
///
/// Uses [ThemeData.platform] when a [BuildContext] is available so widget tests
/// can override `platform`, falling back to [defaultTargetPlatform].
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

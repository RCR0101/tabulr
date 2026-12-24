import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Tabulr added to a home screen. Flutter web reports no safe area, so nothing
/// may let the page draw under the phone's status bar or window buttons.
void main() {
  final html = File('web/index.html').readAsStringSync();

  test('the page starts below the iPhone status bar', () {
    final style =
        RegExp(
          r'apple-mobile-web-app-status-bar-style" content="([^"]+)"',
        ).firstMatch(html)![1];
    expect(style, isNot('black-translucent'));
    expect(html, isNot(contains('viewport-fit=cover')));
  });

  test('the manifest opens Tabulr in its own window', () {
    final manifest =
        jsonDecode(File('web/manifest.json').readAsStringSync())
            as Map<String, dynamic>;
    expect(manifest['display'], 'standalone');
    expect(
      manifest['display_override'] ?? const [],
      isNot(contains('window-controls-overlay')),
    );
  });

  test('the app can recolour the status bar', () {
    expect(html, contains('<meta name="theme-color"'));
    // Flutter removes a tag with this id.
    expect(html, isNot(contains('flutterweb-theme')));
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Autocomplete calls fieldViewBuilder on every keystroke. Setting the
/// controller's text there resets the cursor and the keyboard's in-progress
/// word (jumping cursor, doubled letters on Android), and an addListener there
/// stacks one more listener per keystroke. Five admin forms shipped both.
/// Sync through the TextField's onChanged and Autocomplete's initialValue.
void main() {
  test('no fieldViewBuilder writes text or adds a listener', () {
    final offenders = <String>[];
    final builder = RegExp(r'fieldViewBuilder:\s*\([^)]*\)\s*(?:=>|\{)');
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final m in builder.allMatches(src)) {
        // The builder's own body, up to the TextField it returns.
        final end = src.indexOf('TextField(', m.end);
        final body = src.substring(m.end, end < 0 ? m.end : end);
        if (RegExp(r'\.text\s*=[^=]|addListener\(').hasMatch(body)) {
          final line = '\n'.allMatches(src.substring(0, m.start)).length + 1;
          offenders.add('${f.path}:$line');
        }
      }
    }
    expect(offenders, isEmpty);
  });
}

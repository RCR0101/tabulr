import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Which part of the app may use which. A failure names the file and the line.
void main() {
  List<String> lines(List<String> folders, RegExp what) => [
    for (final folder in folders)
      for (final f in Directory(folder).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart'))
          for (final (i, line) in f.readAsLinesSync().indexed)
            if (what.hasMatch(line)) '${f.path}:${i + 1}: ${line.trim()}',
  ];

  test('services and models do not use screens or widgets', () {
    expect(
      lines(['lib/services', 'lib/models', 'lib/repositories'], RegExp(r"^import '.*\b(screens|widgets|mixins)/")),
      isEmpty,
    );
  });

  test('screens and widgets reach Firestore through a service', () {
    expect(
      lines(['lib/screens', 'lib/widgets', 'lib/mixins'], RegExp(r'FirebaseFirestore\.instance')),
      isEmpty,
    );
  });
}

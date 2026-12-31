import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `SliverLayoutBuilder` runs again on every scroll step, building every row on
/// screen with it. Measure with a `LayoutBuilder` around the scroll instead.
void main() {
  test('nothing inside a scroll is rebuilt by scrolling it', () {
    final used = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && f.readAsStringSync().contains('SliverLayoutBuilder(')) f.path,
    ];
    expect(used, isEmpty);
  });
}

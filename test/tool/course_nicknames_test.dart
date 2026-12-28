import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import '../../tool/course_nicknames.dart';

void main() {
  test('palette uses the MCP nickname data', () {
    expect(
      File('lib/constants/course_nicknames.dart').readAsStringSync(),
      generateNicknames(),
    );
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/services/ui/remote_log_sink.dart';
import 'package:timetable_maker/services/ui/secure_logger.dart';

void main() {
  final sink = RemoteLogSink();
  late List<Map<String, dynamic>> posted;

  setUp(() {
    SecureLogger.resetForTest();
    sink.resetForTest();
    posted = [];
    sink.poster = (_, __, body) async =>
        posted.add(jsonDecode(body) as Map<String, dynamic>);
    sink.initialize(minLevelIndex: 2);
  });

  Map<String, dynamic> firstEntry() =>
      (posted.first['entries'] as List).first as Map<String, dynamic>;

  test('a crash is sent at once with version, trail and a usable stack', () {
    SecureLogger.info('NAV', 'opened the catalog');
    const frame =
        'at _TimetableEditorScreenState.addSection (https://x.test/main.dart.wasm?v=2:wasm-function[12345]:0x1a2b3c) a.b@c.com';
    SecureLogger.crash(StateError('boom'), StackTrace.fromString(frame));

    expect(posted.single['metadata']['version'], AppMeta.version);
    expect(posted.single['metadata']['commit'], AppMeta.commit);
    final context = firstEntry()['context'] as Map;
    expect(context['before'].single, endsWith('NAV opened the catalog'));
    expect(context['stack_trace'], contains('_TimetableEditorScreenState'));
    expect(context['stack_trace'],
        contains('main.dart.wasm:wasm-function[12345]:0x1a2b3c'));
    expect(context['stack_trace'], isNot(contains('a.b@c.com')));
  });

  test('the same crash is sent once', () {
    final stack = StackTrace.fromString('at build');
    SecureLogger.crash(StateError('boom'), stack);
    SecureLogger.crash(StateError('boom'), stack);
    expect(posted, hasLength(1));
  });

  test('an error logged without a stack says where it was logged', () async {
    SecureLogger.error('DATA', 'failed', Exception('x'));
    await sink.flush();
    final context = firstEntry()['context'] as Map;
    expect(context['stack_from'], 'log call');
    expect(context['stack_trace'], contains('secure_logger_crash_test'));
  });
}

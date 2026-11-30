import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:timetable_maker/services/data/cgpa_service.dart';

void main() {
  test('a request that dies in transport is sent once more', () async {
    var calls = 0;
    final retried = <Object>[];
    final res = await sendWithOneRetry(() async {
      calls++;
      if (calls == 1) throw http.ClientException('connection closed');
      return http.Response('{"result":"x"}', 200);
    }, onRetry: retried.add);
    expect(res.statusCode, 200);
    expect(calls, 2);
    expect(retried, hasLength(1));
  });

  test('a second transport failure surfaces, no third try', () async {
    var calls = 0;
    await expectLater(
      sendWithOneRetry(() async {
        calls++;
        throw http.ClientException('down');
      }),
      throwsA(isA<http.ClientException>()),
    );
    expect(calls, 2);
  });

  test('an HTTP error is a response, not retried', () async {
    var calls = 0;
    final res = await sendWithOneRetry(() async {
      calls++;
      return http.Response('nope', 403);
    });
    expect(res.statusCode, 403);
    expect(calls, 1);
  });
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/server_reads.dart';

void main() {
  test('one entry that cannot be read does not hide the rest', () {
    expect(readEach('TEST', ['1', 'two', '3'], int.parse), [1, 3]);
  });

  final offline = FirebaseException(plugin: 'firestore', code: 'unavailable');
  const noWait = [Duration.zero, Duration.zero];
  tearDown(ConnectionWatch.resetForTest);

  test('a read that fails while the connection drops is tried again', () async {
    var calls = 0;
    final got = await retryRead(() async {
      if (++calls < 3) throw offline;
      return 'data';
    }, waits: noWait);
    expect((got, calls), ('data', 3));
  });

  test('it gives up in the end, and other errors are not repeated', () async {
    var calls = 0;
    await expectLater(
      retryRead(() async {
        calls++;
        throw const Unreachable();
      }, waits: noWait),
      throwsA(isA<Unreachable>()),
    );
    expect(calls, 3);

    calls = 0;
    await expectLater(
      retryRead(() async {
        calls++;
        throw FirebaseException(plugin: 'firestore', code: 'permission-denied');
      }, waits: noWait),
      throwsA(isA<FirebaseException>()),
    );
    expect(calls, 1);
  });
}

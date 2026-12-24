
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/error_messages.dart';

void main() {
  test('getUserFriendlyError turns Firestore b815 assertion into guidance', () {
    const raw =
        'Failed to load branches: Error: FIRESTORE (11.9.1) INTERNAL ASSERTION '
        'FAILED: Unexpected state (ID: b815) CONTEXT: {"cc":"Failed to obtain '
        'exclusive access to the persistence layer."}';
    final friendly = getUserFriendlyError(raw);
    expect(friendly.toLowerCase(), contains('tab'));
    expect(friendly, isNot(contains('INTERNAL ASSERTION')));
    expect(friendly, isNot(contains('b815')));
  });
}

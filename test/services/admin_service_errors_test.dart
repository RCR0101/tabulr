import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/admin_service.dart';

void main() {
  test('a changes notice error is told in words', () {
    String say(String code, String message) => AdminService.describeNoticeError(
      FirebaseFunctionsException(code: code, message: message),
    );
    expect(say('internal', 'internal'), contains('firebase deploy'));
    expect(say('not-found', 'That notice is gone.'), 'That notice is gone.');
    expect(say('unavailable', ''), 'unavailable');
    expect(AdminService.describeNoticeError(StateError('x')), 'Bad state: x');
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/config_service.dart';

void main() {
  test('the last archive is the semester before the current one', () {
    expect(ConfigService.termBefore('2026-2027_sem2'), '2026-2027_sem1');
    expect(ConfigService.termBefore('2026-2027_sem1'), '2025-2026_sem2');
    expect(ConfigService.termBefore(''), isNull);
  });
}

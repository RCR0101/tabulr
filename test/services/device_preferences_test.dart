import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/device_preferences.dart';

void main() {
  test('device preferences round-trip the original keys and types', () async {
    SharedPreferences.setMockInitialValues({
      'bug_report_read_a': 12,
      'cgpa_target_main': 8.5,
      'cgpa_target_b': 7.3,
      'timetable_stats_wishes': ['late'],
    });
    final device = await DevicePreferences.open();
    expect(device.lastRead('a'), 12);
    expect(device.lastRead('b'), 0);
    expect(device.target(null), 8.5);
    expect(device.target('b'), 7.3);
    expect(device.wishes, ['late']);
    await device.markRead('b', DateTime.fromMillisecondsSinceEpoch(55));
    await device.saveWishes(['early']);
    await device.saveTarget('b', 8.0);
    final raw = await SharedPreferences.getInstance();
    expect(raw.getInt('bug_report_read_b'), 55);
    expect(raw.getDouble('cgpa_target_b'), 8.0);
    expect(raw.getDouble('cgpa_target_main'), 8.5);
    expect(raw.getStringList('timetable_stats_wishes'), ['early']);
  });

  test('palette respects the guest, account and campus boundaries', () async {
    const key = 'command_palette_recent_v2_goa_amy';
    SharedPreferences.setMockInitialValues({
      key: ['search'],
      '$key.courses': ['math'],
      '$key.pins': ['plan'],
      '$key.slash': true,
      'command_palette_recent_v2_goa_guest': ['guest'],
    });
    const amy = (campus: 'goa', uid: 'amy');
    final a = await PalettePreferences.open(amy);
    expect(a.courses, ['math']);
    expect(a.pins, ['plan']);
    expect(a.recent, ['search']);
    expect(a.slash, isTrue);
    final guest = await PalettePreferences.open((campus: 'goa', uid: null));
    expect(guest.recent, ['guest']);
    for (final owner in [
      (campus: 'goa', uid: 'bob'),
      (campus: 'pilani', uid: 'amy'),
    ]) {
      final other = await PalettePreferences.open(owner);
      expect(other.recent, isEmpty);
      expect(other.pins, isEmpty);
      expect(other.courses, isEmpty);
      expect(other.slash, isFalse);
      await other.saveRecent(['settings']);
      await other.saveCourses(['cs']);
      await other.savePins(['pin']);
      await other.saveSlash(false);
    }
    expect(a.recent, ['search']);
    expect(a.slash, isTrue);
    expect(a.pins, ['plan']);
    expect(a.courses, ['math']);
    expect(guest.courses, isEmpty);
  });
}

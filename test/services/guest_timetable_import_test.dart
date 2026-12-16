import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';

Timetable timetable(String id, {String? name}) => Timetable(
  id: id,
  name: name ?? id,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  campus: Campus.hyderabad,
  availableCourses: const <Course>[],
  selectedSections: const [],
  clashWarnings: const [],
);

void main() {
  late Map<String, Timetable> account;
  late Set<String> local;
  late List<String> uploads;
  late Set<String> failing;

  Future<int> run(List<Timetable> guest) => copyGuestTimetables(
    guest,
    accountIds: account.keys.toSet(),
    upload: (t) async {
      uploads.add(t.id);
      if (failing.contains(t.id)) return false;
      account[t.id] = t;
      return true;
    },
    removeLocal: (id) async => local.remove(id),
  );

  setUp(() {
    account = {'mine': timetable('mine')};
    local = {'a', 'b'};
    uploads = [];
    failing = {};
  });

  test('copies guest timetables under their own ids and drops local copies',
      () async {
    final guest = [timetable('a'), timetable('b')];

    expect(await run(guest), 2);
    expect(account.keys, unorderedEquals(['mine', 'a', 'b']));
    expect(local, isEmpty);
  });

  test('a second run uploads nothing and adds no duplicates', () async {
    final guest = [timetable('a'), timetable('b')];
    await run(guest);
    uploads.clear();
    local = {'a', 'b'}; // as if the first run's local cleanup had failed

    expect(await run(guest), 2);
    expect(uploads, isEmpty);
    expect(account, hasLength(3));
    expect(local, isEmpty);
  });

  test('never overwrites an account timetable with the same id', () async {
    account['a'] = timetable('a', name: 'edited in account');

    await run([timetable('a', name: 'stale guest copy')]);

    expect(uploads, isEmpty);
    expect(account['a']!.name, 'edited in account');
  });

  test('a failed upload keeps its local copy and is not counted', () async {
    failing = {'b'};

    expect(await run([timetable('a'), timetable('b')]), 1);
    expect(account.containsKey('b'), isFalse);
    expect(local, {'b'});
  });
}

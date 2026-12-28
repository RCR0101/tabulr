import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:mocktail/mocktail.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/services/data/student_plan_sync.dart';
import '../helpers/test_data.dart';

class _OfflineStore extends Mock implements FirebaseFirestore {}

void main() {
  late FakeFirebaseFirestore db;
  setUp(() {
    db = FakeFirebaseFirestore();
    SharedPreferences.setMockInitialValues({});
  });

  StudentPlanSync device(String name, {String owner = 'student', bool Function()? active}) {
    final sync = StudentPlanSync(owner, owner, database: db, localPrefix: '$name.$owner.',
        isCurrent: active ?? () => true);
    addTearDown(sync.close);
    return sync;
  }

  test('named plans sync independently and concurrent names survive', () async {
    final phone = device('phone');
    final laptop = device('mac');
    final a = phone.record('goa','semesterIndex');
    final b = laptop.record('goa','semesterIndex');
    await Future.wait([a.read(),b.read()]);
    await a.write(['semesters.1|4052|First']);
    await b.write(['semesters.2|4053|Second']);
    await a.flush();
    await b.flush();
    expect(await a.read(),unorderedEquals(['semesters.1|4052|First','semesters.2|4053|Second']));
    final copy = phone.record('goa','semesters.1');
    await copy.read();
    await copy.write(['CS F211','']);
    await copy.flush();
    expect(await laptop.record('goa','semesters.1').read(),['CS F211','']);
    expect(await laptop.record('goa','semesters').read(),isEmpty);
    expect(await laptop.record('goa','semesters.2').read(),isEmpty);
  });

  const key = 'registration.2026-27-1.tt1';
  test('different devices merge marks and propagate removals and reset', () async {
    final phone = device('phone').record('goa',key);
    final laptop = device('mac').record('goa',key);
    await Future.wait([phone.read(),laptop.read()]);
    await phone.write(['+CS F111 L1']);
    await phone.flush();
    expect(phone.state.value, PlanSyncState.synced);
    await laptop.write(['-CS F222 T2']);
    await laptop.flush();
    expect(await phone.read(), unorderedEquals(['+CS F111 L1','-CS F222 T2']));
    await phone.write(['+CS F222 T2']);
    await phone.flush();
    expect(await laptop.read(), ['+CS F222 T2']);
    await laptop.write([]);
    await laptop.flush();
    expect(await phone.read(),isEmpty);
  });

  test('a semester move preserves concurrent course additions and empty terms', () async {
    final a = device('a').record('pilani','semesters');
    final b = device('b').record('pilani','semesters');
    await a.write(['CS F111','','']);
    await a.flush();
    expect(await b.read(),['CS F111','','']);
    await a.write(['','CS F111','']);
    await a.flush();
    await b.write(['CS F111|MATH F111','','','']);
    await b.flush();
    expect(await a.read(),['MATH F111','CS F111','','']);
    expect(await device('c').record('goa','semesters').read(),isEmpty);
    expect(await device('d',owner:'other').record('pilani','semesters').read(),isEmpty);
  });

  test('live updates arrive in an open view and stop after sign-out', () async {
    final a = device('a').record('hyderabad',key);
    final session = device('b');
    final b = session.record('hyderabad',key);
    final observed = <List<String>>[];
    final first = Completer<void>();
    final sub = b.watch((rows) {
      observed.add(rows);
      if (!first.isCompleted) first.complete();
    });
    await b.read();
    await a.write(['+MATH F111 L1']);
    await a.flush();
    await first.future.timeout(const Duration(seconds: 2));
    session.close();
    await a.write([]);
    await a.flush();
    expect(observed, [['+MATH F111 L1']]);
    expect(await b.write(['+MATH F111 L3']),isFalse);
    await sub.cancel();
  });

  test('a remote closure invalidates a proposed swap while the grid stays open', () async {
    final grid = Registration(makeTimetable(courses: [makeCourse()]));
    final open = device('laptop').record('hyderabad', grid.key);
    final phone = device('phone').record('hyderabad', grid.key);
    final moved = [makeSelectedSection(sectionId: 'L2')];
    final changed = Completer<void>();
    final gridSub = open.watch((rows) {
      grid.apply(rows);
      if (!changed.isCompleted) changed.complete();
    });
    final registrationSub = open.watch((_) {});
    await open.read();
    await registrationSub.cancel();
    expect(grid.allows(moved), isTrue);
    await phone.write(['-CS F111 L2']);
    await phone.flush();
    await changed.future.timeout(const Duration(seconds: 2));
    expect(grid.allows(moved), isFalse);
    expect(await open.read(), ['-CS F111 L2']);
    await gridSub.cancel();
  });

  test('concurrent drafts survive the other device saving its own work', () async {
    PlanJournal journal(String label) => PlanJournal(
        StudentStore(label, sync:device(label), campus:'goa'), 'tt-1');
    final a = journal('a'), b = journal('b');
    final first = makeTimetable(name:'Original',courses:[makeCourse()]).copyWith(shareId: ()=>'secret');
    await a.draft(first);
    await a.syncedDraft!.flush();
    final restored = (await b.entries('draft')).single;
    expect(restored.week.shareId,isNull);
    b.resumeDraft(restored);
    await b.draft(first.copyWith(name:'Laptop'));
    await a.draft(first.copyWith(name:'Phone'));
    await a.syncedDraft!.flush();
    await b.syncedDraft!.flush();
    expect((await a.entries('draft')).map((d)=>d.week.name),unorderedEquals(['Phone','Laptop']));
    await b.draft(null);
    await b.syncedDraft!.flush();
    expect((await a.entries('draft')).single.week.name,'Phone');
    expect(jsonEncode(db.dump()),isNot(contains('secret')));
    await a.removeDraft((await a.entries('draft')).single);
    await a.syncedDraft!.flush();
    expect(await b.entries('draft'),isEmpty);
  });

  test('pending edit survives an offline restart and replays only for its owner', () async {
    final offline = _OfflineStore();
    when(() => offline.collection('users')).thenThrow(StateError('offline'));
    final first = StudentPlanSync('student', 'student', database: offline,
        localPrefix: 'phone.student.', isCurrent: () => true);
    final draft = first.record('pilani', 'draft.a');
    await draft.write(['private']);
    await draft.flush();
    expect(draft.state.value, PlanSyncState.offline);
    expect(draft.isPendingRow('private'), isTrue);
    expect(await draft.read(), ['private']);
    first.close();
    final other = device('phone',owner:'different');
    await other.resume();
    expect(await other.record('pilani','draft.a').read(),isEmpty);
    final next = device('phone');
    await next.resume();
    await next.record('pilani','draft.a').flush();
    expect(next.record('pilani','draft.a').isPendingRow('private'), isFalse);
    expect(await device('desktop').record('pilani','draft.a').read(),['private']);
  });

  test('a concurrent edit does not resurrect a removed sibling draft', () {
    expect(mergePlanRows('draft.a', ['phone', 'laptop'], ['new', 'laptop'],
        ['phone']), ['new']);
  });

  test('existing local drafts on two devices are both recoverable', () async {
    SharedPreferences.setMockInitialValues({
      'a.student.goa.draft.tt': ['phone'],
      'b.student.goa.draft.tt': ['laptop'],
    });
    final a = device('a'), b = device('b');
    await a.resume();
    await a.record('goa', 'draft.tt').flush();
    await b.resume();
    await b.record('goa', 'draft.tt').flush();
    expect(await a.record('goa', 'draft.tt').read(), unorderedEquals(['phone', 'laptop']));
  });

  test('legacy named checkpoints migrate without automatic backups or conflict copies', () async {
    final tt = makeTimetable().copyWith(shareId: () => 'secret-link');
    final automatic = PlanJournal.encode(tt, 'Before save');
    final conflict = PlanJournal.encode(tt, 'Conflicting edits');
    final named = PlanJournal.encode(tt, 'Before midsems');
    SharedPreferences.setMockInitialValues({
      'a.student.goa.history.tt': [automatic, named, conflict],
    });
    final a = device('a'), b = device('b');
    await a.resume();
    final record = a.record('goa', 'checkpoints.tt');
    await record.flush();
    expect(await b.record('goa', 'checkpoints.tt').read(), [named]);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('a.student.goa.history.tt'), [automatic, conflict]);
    expect(db.dump(), isNot(contains('secret-link')));
    expect(db.dump(), isNot(contains('Conflicting edits')));
    expect(await b.record('pilani', 'checkpoints.tt').read(), isEmpty);
  });

  test('checkpoint additions merge by time across devices and retain the newest eight', () async {
    PlanJournal journal(String label) => PlanJournal(
        StudentStore(label, sync: device(label), campus: 'pilani'), 'tt');
    final a = journal('a'), b = journal('b');
    final tt = makeTimetable();
    for (int i = 0; i < 10; i++) {
      await (i.isOdd ? a : b).checkpoint(tt, 'week $i');
    }
    await a.store.synced('checkpoints.tt')!.flush();
    await b.store.synced('checkpoints.tt')!.flush();
    final versions = await a.entries('checkpoints');
    expect(versions.map((v) => v.name), List.generate(8, (i) => 'week ${9-i}'));
  });

  test('week edits preserve changes made while a preferences dialog is open', () async {
    for (final (key, initial, added, changed) in [
      ('colors', 'CS F111|1', 'MATH F111|2', 'CS F111|4'),
      ('avoid', 'M 1', 'F 2', 'T 3'),
    ]) {
      final a = device('a').record('goa', key);
      final b = device('b').record('goa', key);
      await a.write([initial]);
      await a.flush();
      final before = await b.read();
      await a.write([initial, added]);
      await a.flush();
      expect(await b.read(), unorderedEquals([initial, added]));
      await b.patch(before, [changed]);
      await b.flush();
      expect(await a.read(), unorderedEquals([changed, added]));
      await a.patch([changed], []);
      await a.flush();
      expect(await b.read(), [added]);
    }
  });

  test('saved groups merge by their references, including a simultaneous removal', () async {
    const key = 'studyGroups';
    final own = jsonEncode(['Lab', ['mine','tt']]);
    final other = jsonEncode(['Project', ['share','sh1'], ['availability','a_4321']]);
    SharedPreferences.setMockInitialValues({'a.student.goa.studyGroups': [own]});
    final a = device('a').record('goa', key);
    final b = device('b').record('goa', key);
    await a.flush();
    expect(await b.read(), [own]);
    await a.write([]);
    await a.flush();
    await b.write([other, own]);
    await b.flush();
    expect(await a.read(), [other]);
    expect(await a.write(['bad-data']), isFalse);
    expect(await device('another', owner:'other').record('goa', key).read(), isEmpty);
  });

  test('only allowlisted signed-in legacy keys migrate and stale copies cannot undo reset', () async {
    SharedPreferences.setMockInitialValues({
      'a.student.pilani.$key': ['+A L1'],
      'b.student.pilani.$key': ['+A L2'],
      'a.student.pilani.history.a':['local checkpoint'],
      'a.student.pilani.studyGroups':['private link'],
      'a.guest.pilani.semesters':['guest plan'],
    });
    final a = device('a'), b = device('b');
    await a.resume();
    final item = a.record('pilani',key);
    await item.flush();
    expect(await item.read(),['+A L1']);
    await item.write([]);
    await item.flush();
    await b.resume();
    await b.record('pilani',key).flush();
    expect(await b.record('pilani',key).read(), isEmpty);
    expect(() => a.record('pilani','history.a'), throwsArgumentError);
    final data = db.dump();
    for (final text in ['local checkpoint','private link','guest plan']) {
      expect(data, isNot(contains(text)));
    }
  });
}

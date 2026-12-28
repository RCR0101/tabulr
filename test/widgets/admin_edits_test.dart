import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/widgets/admin/admin_edits.dart';

void main() {
  final warning = PageLeaveWarningService();
  setUp(warning.disable);
  tearDown(warning.disable);
  test('two save taps share a write and newer edits stay dirty', () async {
    final writes = <Completer<String>>[];
    final edits = AdminEdits(
      'editor',
      message: 'Leave?',
      write: () {
        final c = Completer<String>();
        writes.add(c);
        return c.future;
      },
    );
    addTearDown(edits.dispose);
    edits.changed();
    final pending = edits.save();
    expect(edits.save(), same(pending));
    expect(writes, hasLength(1));
    edits.changed();
    writes.single.complete('OK');
    expect(await pending, isFalse);
    expect(edits.dirty, isTrue);
    expect(edits.saving, isFalse);
    expect(warning.hasUnsavedChanges, isTrue);
    final retry = edits.save();
    writes.last.complete('OK');
    expect(await retry, isTrue);
    expect(warning.hasUnsavedChanges, isFalse);
  });

  test(
    'a stale load or write cannot clear another campus after A B A',
    () async {
      final first = Completer<String>();
      final second = Completer<String>();
      var count = 0;
      final edits = AdminEdits(
        'calendar',
        message: 'Leave?',
        write: () => (++count == 1 ? first : second).future,
      );
      final old = edits.beginLoad();
      edits.changed();
      final before = edits.save();
      edits.beginLoad();
      final now = edits.beginLoad();
      expect(edits.current(old), isFalse);
      expect(edits.current(now), isTrue);
      edits.changed();
      final after = edits.save();
      first.complete('Old');
      expect(await before, isFalse);
      expect(edits.saving && edits.dirty, isTrue);
      edits.dispose();
      second.complete('New');
      expect(await after, isFalse);
      expect(warning.hasUnsavedChanges, isFalse);
    },
  );

  test('a failed save and another editor keep independent warnings', () async {
    AdminEdits editor() => AdminEdits(
      'same',
      message: 'Leave?',
      write: () => throw StateError('failed'),
    );
    final a = editor()..changed();
    final b = editor()..changed();
    expect(await a.save(), isFalse);
    expect(a.dirty, isTrue);
    expect(a.saving, isFalse);
    b.dispose();
    expect(warning.hasUnsavedChanges, isTrue);
    a.dispose();
    expect(warning.hasUnsavedChanges, isFalse);
  });
}

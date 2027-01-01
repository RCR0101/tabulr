import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/campus.dart';
import '../../utils/course_code.dart';
import 'auth_service.dart';

/// Only explicitly supported records sync to the owner's account. Study
/// groups contain references, never a snapshot of somebody else's week.
class StudentPlanSync {
  StudentPlanSync(this.uid, this.owner, {FirebaseFirestore? database,
      required this.isCurrent, String? localPrefix})
      : _database = database, prefix = localPrefix ?? 'student.v1.$uid.';

  final String uid, owner, prefix;
  final FirebaseFirestore? _database;
  final bool Function() isCurrent;
  final _records = <String, PlanRecord>{};
  bool _closed = false;
  bool get active => !_closed && isCurrent();

  static StudentPlanSync? _session;
  static StudentPlanSync? current() {
    final user = AuthService().currentUser;
    if (user == null) return null;
    final uid = user.uid;
    final owner = AuthService.docIdFor(user)!;
    if (_session?.uid != uid || _session?.owner != owner) {
      signOut();
      _session = StudentPlanSync(uid, owner, isCurrent: () =>
          AuthService().currentUser?.uid == uid && AuthService().userDocId == owner);
    }
    return _session;
  }

  static void signOut() {
    _session?.close();
    _session = null;
  }

  static bool supports(String key) => const {
    'semesters', 'semesterIndex', 'avoid', 'colors', 'studyGroups',
  }.contains(key) || RegExp(r'^semesters\.\d+$').hasMatch(key) || key.startsWith('checkpoints.') ||
      key.startsWith('draft.') || key.startsWith('registration.') || key.startsWith('registrationSetup.');

  PlanRecord record(String campus, String key) {
    if (!supports(key) || !Campus.values.any((c) => c.code == campus)) {
      throw ArgumentError('Unsupported student plan');
    }
    final name = '$campus.$key';
    return _records.putIfAbsent(name, () => PlanRecord._(this, key, '$prefix$name',
        () => (_database ?? FirebaseFirestore.instance).collection('users')
            .doc(owner).collection('student_plans')
            .doc(base64Url.encode(utf8.encode(name)))));
  }

  /// Resume unfinished writes after a browser restart, even if the student
  /// never opens the original timetable again. Also migrate signed-in v1 data.
  Future<void> resume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final full in prefs.getKeys().where((s) => s.startsWith(prefix))) {
        if (!active) return;
        final suffix = full.substring(prefix.length);
        final split = suffix.indexOf('.');
        if (split < 1) continue;
        final campus = suffix.substring(0, split);
        final oldKey = suffix.substring(split+1);
        final key = oldKey.startsWith('history.')
            ? oldKey.replaceFirst('history.', 'checkpoints.') : oldKey;
        if (!supports(key) || !Campus.values.any((c) => c.code == campus)) continue;
        final raw = prefs.get('$prefix$campus.$key') ?? prefs.get(full);
        // Clean envelopes always end with a null pending value.
        if (raw is List || raw is String && !raw.endsWith(',null]')) {
          final item = record(campus, key);
          await item._ready;
          if (item._dirty) item._schedule(Duration.zero);
        }
      }
    } catch (_) {
      // Screens can still load from Firestore when browser storage is disabled.
    }
  }

  void close() {
    _closed = true;
    for (final item in _records.values) {
      item._stop();
    }
    _records.clear();
  }
}

typedef _Snapshot = ({int revision, List<String> rows});

enum PlanSyncState { checking, pending, synced, offline, failed }

/// One local cache and one in-flight write per document. A single persisted
/// envelope holds both the last server state and any unsent changes.
class PlanRecord {
  PlanRecord._(this._session, this.key, this._local, this._ref) {
    _ready = _restore();
  }

  final StudentPlanSync _session;
  final String key, _local;
  final DocumentReference<Map<String, dynamic>> Function() _ref;
  late final Future<void> _ready;
  final state = ValueNotifier(PlanSyncState.checking);
  final _changes = StreamController<List<String>>.broadcast();
  StreamSubscription<DocumentSnapshot<Map<String,dynamic>>>? _subscription;
  bool _live = false;
  Timer? _timer;
  int _revision = -1;
  List<String> _base = const [], _rows = const [];
  bool _dirty = false, _migrating = false;
  int _attempt = 0;
  Future<void>? _sending;
  Future<void>? _reading;
  _Snapshot? _deferred;

  bool isPendingRow(String? row) => _dirty && _rows.contains(row) && !_base.contains(row);

  Future<void> _restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.get(_local);
      if (raw == null && key.startsWith('checkpoints.')) {
        // Older versions kept named and automatic snapshots in one list.
        final history = _local.replaceFirst('checkpoints.', 'history.', _local.length - key.length);
        final previous = prefs.getStringList(history) ?? const [];
        final named = previous.where(_namedCheckpoint).toList();
        if (named.isEmpty) return;
        _rows = List.unmodifiable(named);
        _dirty = true;
        if (await _persist() && _session.active) {
          await prefs.setStringList(history, previous.where((r) => !named.contains(r)).toList());
        }
        _schedule(Duration.zero);
        return;
      }
      if (raw is List) {
        final rows = raw.cast<String>();
        _rows = List.unmodifiable(key == 'studyGroups' ? rows.where(isStudyGroup) : rows);
        _migrating = _dirty = _rows.isNotEmpty;
      } else if (raw is String) {
        final parts = jsonDecode(raw) as List;
        _revision = parts[0];
        _base = List.unmodifiable((parts[1] as List).cast<String>());
        _rows = parts[2] == null ? _base : List.unmodifiable((parts[2] as List).cast<String>());
        _dirty = parts[2] != null;
      }
      if (_dirty) _schedule(Duration.zero);
    } catch (_) {
      _revision = -1;
    }
  }

  Future<bool> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!_session.active) return false;
      return await prefs.setString(_local, jsonEncode([_revision, _base, _dirty ? _rows : null]));
    } catch (_) {
      return false;
    }
  }

  _Snapshot _decode(DocumentSnapshot<Map<String,dynamic>> snap) {
    final data = snap.data();
    if (data == null) return (revision: 0, rows: const <String>[]);
    final rows = List<String>.unmodifiable((data['rows'] as List).cast<String>());
    return (revision: data['revision'] as int, rows: rows);
  }

  void _receive(_Snapshot remote) {
    if (!_session.active || remote.revision < _revision) return;
    if (_sending != null) {
      if ((_deferred?.revision ?? -1) < remote.revision) _deferred = remote;
      return;
    }
    if (_dirty) {
      // Do not replace the unsent local copy. The transaction merges it.
      if (_timer == null) _schedule(Duration.zero);
      return;
    }
    _adopt(remote);
  }

  void _adopt(_Snapshot remote) {
    final changed = !listEquals(_rows, remote.rows);
    final persist = _revision != remote.revision || changed || _dirty;
    _revision = remote.revision;
    _base = _rows = remote.rows;
    _dirty = _migrating = false;
    _attempt = 0;
    state.value = PlanSyncState.synced;
    if (persist) unawaited(_persist());
    if (changed) _changes.add(_rows);
  }

  /// Read through to the server on entry, without blocking offline editing.
  Future<List<String>> read() async {
    await _ready;
    if (!_session.active) return const [];
    if (_dirty) {
      if (_timer == null && _sending == null) _schedule(Duration.zero);
    } else {
      if (_live && state.value == PlanSyncState.synced) return _rows;
      final task = _reading ??= _pull().whenComplete(() => _reading = null);
      await task;
    }
    return _session.active ? _rows : const [];
  }

  Future<void> _pull() async {
    try {
      final snap = await _ref().get(const GetOptions(source: Source.server))
          .timeout(const Duration(seconds: 3));
      _receive(_decode(snap));
    } catch (_) {
      if (_session.active && !_dirty) state.value = PlanSyncState.offline;
    }
  }

  /// A shared live subscription only while the record is visible.
  StreamSubscription<List<String>> watch(void Function(List<String>) onChange) {
    final sub = _changes.stream.listen(onChange);
    _changes.onCancel = () {
      _subscription?.cancel();
      _subscription = null;
      _live = false;
    };
    _ready.then((_) {
      if (!_session.active || !_changes.hasListener || _subscription != null) return;
      try {
        _subscription = _ref().snapshots(includeMetadataChanges:true).listen((snap) {
          if (!_session.active || snap.metadata.hasPendingWrites) return;
          _live = !snap.metadata.isFromCache;
          if (!_live) {
            if (!_dirty && state.value == PlanSyncState.synced) {
              state.value = PlanSyncState.offline;
            }
            return;
          }
          try {
            _receive(_decode(snap));
          } catch (_) {
            state.value = PlanSyncState.failed;
          }
        }, onError: (_) => state.value = PlanSyncState.offline);
      } catch (_) {
        state.value = PlanSyncState.offline;
      }
    });
    return sub;
  }

  Future<bool> replaceDraft(String? previous, String? next) async {
    await _ready;
    if (previous == null && next == null) return true;
    return _write([
      if (next != null) next,
      ..._rows.where((row) => row != previous && row != next),
    ].take(5).toList());
  }

  /// Apply only the edits made in a dialog. A listener may have received
  /// new remote data between the dialog opening and the user pressing Save.
  Future<bool> patch(List<String> before, List<String> after) async {
    await _ready;
    if (listEquals(before, after)) return true;
    return _write(mergePlanRows(key, before, after, _rows));
  }

  Future<bool> write(List<String> rows) async {
    await _ready;
    return _write(rows);
  }

  Future<bool> _write(List<String> rows) async {
    if (!_session.active) return false;
    if (key == 'studyGroups' && !rows.every(isStudyGroup)) return false;
    _rows = List.unmodifiable(rows);
    _dirty = true;
    _migrating = false;
    _changes.add(_rows);
    _schedule(key.startsWith('draft.') && rows.isNotEmpty
        // The device has it already; each upload is a read and a write.
        ? const Duration(seconds: 2) : Duration.zero);
    return _persist();
  }

  void _schedule(Duration delay) {
    if (!_session.active) return;
    _timer?.cancel();
    if (_attempt == 0) state.value = PlanSyncState.pending;
    _timer = Timer(delay, () {
      _timer = null;
      unawaited(flush());
    });
  }

  Future<void> flush() async {
    await _ready;
    _timer?.cancel();
    _timer = null;
    if (!_session.active || !_dirty) return;
    if (_sending != null) return _sending;
    _sending = _send();
    await _sending;
    _sending = null;
    final deferred = _deferred;
    _deferred = null;
    if (deferred != null && _session.active && !_dirty) _receive(deferred);
    if (_dirty && _timer == null && _session.active) _schedule(Duration.zero);
  }

  Future<void> _send() async {
    final sent = _rows;
    final base = _base;
    final migrating = _migrating;
    try {
      final ref = _ref();
      final result = await ref.firestore.runTransaction<_Snapshot>((tx) async {
        final current = _decode(await tx.get(ref));
        if (!_session.active) throw StateError('Signed out');
        // First run on an older device must not resurrect a cleared record.
        final importing = migrating && current.revision > 0;
        if (importing && (current.rows.isEmpty || key == 'semesters' ||
            key.startsWith('registration.'))) {
          return current;
        }
        // When importing preferences, an existing saved colour wins ties.
        final rows = importing && key == 'colors'
            ? mergePlanRows(key, const [], current.rows, sent)
            : mergePlanRows(key, base, sent, current.rows);
        if (listEquals(rows, current.rows) && current.revision > 0) return current;
        final revision = current.revision + 1;
        tx.set(ref, {'revision': revision, 'rows': rows, 'updatedAt': FieldValue.serverTimestamp()});
        return (revision: revision, rows: rows);
      }, timeout: const Duration(seconds: 12));
      if (!_session.active) return;
      if (identical(sent, _rows)) {
        _adopt(result);
      } else {
        _base = result.rows;
        _revision = result.revision;
        _rows = mergePlanRows(key, sent, _rows, result.rows);
        _changes.add(_rows);
        unawaited(_persist());
      }
    } catch (e) {
      if (!_session.active) return;
      state.value = e is FirebaseException && ['permission-denied', 'invalid-argument'].contains(e.code)
          ? PlanSyncState.failed : PlanSyncState.offline;
      _attempt = (_attempt + 1).clamp(1, 6);
      _schedule(Duration(seconds: 1 << _attempt));
    }
  }

  void _stop() {
    _timer?.cancel();
    _subscription?.cancel();
    _changes.close();
  }
}

bool _namedCheckpoint(String row) {
  try {
    final data = jsonDecode(row) as List;
    return data.length == 3 && data.first is String &&
        !const ['Before save', 'Conflicting edits'].contains(data.first) &&
        DateTime.tryParse(data[1]) != null && data.last is Map &&
        !data.last.containsKey('shareId');
  } catch (_) {
    return false;
  }
}

bool isStudyGroup(String row) {
  try {
    final data = jsonDecode(row) as List;
    return data.length > 1 && data.first is String &&
        data.skip(1).every((ref) => ref is List && ref.length == 2 &&
            const ['mine', 'share', 'availability'].contains(ref.first) &&
            ref.last is String && (ref.last as String).isNotEmpty);
  } catch (_) {
    return false;
  }
}

/// Apply only the changes made against this device's last known version.
/// Independent marks and course moves commute. The later transaction wins
/// when two devices deliberately change the same section or course.
List<String> mergePlanRows(String key, List<String> base, List<String> local, List<String> remote) {
  if (key.startsWith('checkpoints.')) {
    // Checkpoints are immutable. Trim after merging both sets of additions.
    final all = {...local, ...remote}.toList();
    DateTime at(String row) => DateTime.parse(jsonDecode(row)[1]);
    all.sort((a, b) => at(b).compareTo(at(a)));
    return all.take(8).toList();
  }
  if (key == 'studyGroups' || key == 'avoid') {
    final removed = base.toSet()..removeAll(local);
    return <String>{
      ...local.where((row) => !base.contains(row)),
      ...remote.where((row) => !removed.contains(row)),
    }.toList();
  }
  if (listEquals(base, remote) || listEquals(local, remote)) return local;
  if (key.startsWith('draft.')) {
    // A save/discard only clears the version it actually saw. Keep a
    // concurrent draft available for review, never apply it to the editor.
    return <String>{
      ...local.where((row) => !base.contains(row)),
      ...remote.where((row) => !base.contains(row) || local.contains(row)),
    }.take(5).toList();
  }
  final keyed = key == 'colors' || key == 'semesterIndex' || key.startsWith('registrationSetup.');
  if (key.startsWith('registration.') || keyed) {
    String identity(String row) => keyed ? row.split('|').first : row.substring(1);
    Map<String,String> marks(List<String> rows) =>
        {for (final r in rows) if (r.length > 1) identity(r): r};
    final before = marks(base), after = marks(local), result = marks(remote);
    for (final id in {...before.keys, ...after.keys}) {
      if (before[id] == after[id]) continue;
      if (after[id] == null) {
        result.remove(id);
      } else {
        result[id] = after[id]!;
      }
    }
    return result.values.toList();
  }
  Map<String,(int,String)> courses(List<String> rows) => {
    for (final (i,term) in rows.indexed)
      for (final c in term.split('|')) if (c.isNotEmpty) normalizeCourseCode(c): (i,c),
  };
  final before = courses(base), after = courses(local), result = courses(remote);
  for (final id in {...before.keys, ...after.keys}) {
    if (before[id] == after[id]) continue;
    if (after[id] == null) {
      result.remove(id);
    } else {
      result[id] = after[id]!;
    }
  }
  var count = local.length == base.length ? remote.length : local.length;
  for (final entry in result.values) {
    if (entry.$1 >= count) count = entry.$1 + 1;
  }
  final terms = List.generate(count, (_) => <String>[]);
  for (final (index, code) in result.values) {
    terms[index].add(code);
  }
  return terms.map((term) => term.join('|')).toList();
}

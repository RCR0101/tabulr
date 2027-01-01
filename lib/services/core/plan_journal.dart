import '../data/student_plan_sync.dart';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/timetable.dart';
import '../../models/course.dart';
import '../data/campus_service.dart';
import '../ui/secure_logger.dart';

/// Local records are never part of an exported or shared timetable.
class StudentStore {
  StudentStore(this.scope, {this.sync, this.campus});
  final StudentPlanSync? sync;
  final String? campus;
  PlanRecord? synced(String key) => StudentPlanSync.supports(key)
      ? sync?.record(campus!, key) : null;
  factory StudentStore.current([String? campus]) {
    StudentPlanSync? account;
    try {
      account = StudentPlanSync.current();
    } catch (_) {
      // Some public screens are available before Firebase starts.
      return StudentStore('unavailable');
    }
    final here = campus ?? CampusService.campusId;
    return StudentStore('${account?.prefix ?? "student.v1.guest."}$here.',
        campus: here, sync: account);
  }
  final String scope;
  Future<List<String>> list(String name) async {
    if (scope == 'unavailable') return [];
    final account = synced(name);
    if (account != null) return account.read();
    try {
      return List.of((await SharedPreferences.getInstance()).getStringList('$scope$name') ?? []);
    } catch (_) {
      return [];
    }
  }

  Future<bool> put(String name, Iterable<String> values) async {
    if (scope == 'unavailable') return false;
    final account = synced(name);
    if (account != null) return account.write(values.toList());
    try {
      final prefs = await SharedPreferences.getInstance();
      return values.isEmpty ? await prefs.remove('$scope$name')
          : await prefs.setStringList('$scope$name', values.toList());
    } catch (e) {
      SecureLogger.warning('LOCAL', 'Could not update local preferences', {'type': e.runtimeType.toString()});
      return false;
    }
  }

  Future<bool> patch(String key, Iterable<String> before, Iterable<String> after) =>
      synced(key)?.patch(before.toList(), after.toList()) ?? put(key, after);

  Future<void> remember(String key, String value, {int limit = 12}) async {
    final old = await list(key);
    await put(key, [value, ...old.where((s) => s != value)].take(limit));
  }
}

class PlanVersion {
  PlanVersion(this.name, this.at, this.week, [this.source]);
  final String? source;
  final String name;
  final DateTime at;
  final Timetable week;

  /// Changes are in restore order, from the open week to this version.
  /// Pair only sections of the same type, so a lab cannot replace a lecture.
  List<({String code, String? before, String? after})> changesFrom(Timetable current) {
    Map<(String, SectionType), Set<String>> ids(Timetable timetable) {
      final grouped = <(String, SectionType), Set<String>>{};
      for (final s in timetable.selectedSections) {
        (grouped[(s.courseCode, s.section.type)] ??= {}).add(
          '${s.sectionId}${s.comCode == null ? "" : " · COM ${s.comCode}"}',
        );
      }
      return grouped;
    }

    final before = ids(current), after = ids(week);
    final rows = <({String code, String? before, String? after})>[];
    for (final key in {...after.keys, ...before.keys}) {
      final from = before[key] ?? <String>{}, to = after[key] ?? <String>{};
      final added = to.difference(from), removed = from.difference(to);
      if (added.length == 1 && removed.length == 1) {
        rows.add((code: key.$1, before: removed.single, after: added.single));
      } else {
        for (final id in added) {
          rows.add((code: key.$1, before: null, after: id));
        }
        for (final id in removed) {
          rows.add((code: key.$1, before: id, after: null));
        }
      }
    }
    return rows;
  }

  List<String> settingsChangesFrom(Timetable current) => [
    if (week.creditBasis != current.creditBasis) 'Counts in ${week.creditBasis.label}',
    if (week.projectCount != current.projectCount) 'Projects change from ${current.projectCount} to ${week.projectCount}',
  ];

  String encode() => jsonEncode([name, at.toIso8601String(), week.toJson()..remove('shareId')]);
  static PlanVersion? read(String raw) {
    try {
      final row = jsonDecode(raw) as List;
      return PlanVersion(row[0], DateTime.parse(row[1]), Timetable.fromJson(row[2]), raw);
    } catch (e) {
      SecureLogger.warning('LOCAL','Skipped unreadable history entry',{'type':e.runtimeType.toString()});
      return null;
    }
  }
}

class PlanJournal {
  PlanJournal(this.store, this.id);
  factory PlanJournal.forWeek(Timetable tt) => PlanJournal(
    StudentStore.current(tt.campus.code), tt.id,
  );
  final StudentStore store;
  final String id;
  static String snapshot(Timetable tt) => jsonEncode([
    tt.creditBasis.name, tt.projectCount, tt.selectedSections.map((s)=>s.toJson()).toList(),
  ]);
  static String encode(Timetable tt, String name) => PlanVersion(name, DateTime.now().toUtc(), tt).encode();
  PlanRecord? get syncedDraft => store.synced('draft.$id');
  String? _ownDraft;
  void resumeDraft(PlanVersion draft) => _ownDraft = draft.source;
  Future<bool> removeDraft(PlanVersion draft) =>
      syncedDraft?.replaceDraft(draft.source, null) ?? store.put('draft.$id', []);

  /// Puts back one that was just removed.
  Future<bool> keepDraft(PlanVersion draft) =>
      syncedDraft?.replaceDraft(null, draft.source) ?? store.put('draft.$id', [if (draft.source case final source?) source]);

  /// Whether opening a timetable says that it has a draft. Kept on this device.
  Future<bool> tellsOfDrafts() async => (await store.list(_quiet)).isEmpty;
  Future<bool> tellOfDrafts(bool on) => store.put(_quiet, [if (!on) 'off']);
  static const _quiet = 'draftNotice';

  Future<bool> draft(Timetable? tt) {
    final next = tt == null ? null : encode(tt, 'Recovered draft');
    final previous = _ownDraft;
    _ownDraft = next;
    final account = syncedDraft;
    if (account != null) return account.replaceDraft(previous, next);
    return store.put('draft.$id', [if (next != null) next]);
  }
  Future<List<PlanVersion>> entries(String kind) async =>
    (await store.list(kind == 'trash' ? kind : '$kind.$id')).map(PlanVersion.read).whereType<PlanVersion>().toList();

  Future<bool> checkpoint(Timetable tt, String label) {
    final record = store.synced('checkpoints.$id');
    if (record == null) return keep(tt, label);
    return record.patch(const [], [encode(tt, label)]);
  }

  Future<bool> keep(Timetable tt, String label, {String kind = 'history'}) async {
    final raw = encode(tt,label);
    final key = kind == 'trash' ? kind : '$kind.$id';
    final old = await store.list(key);
    return store.put(key, [raw,...old].take(kind == 'trash' ? 10 : 8));
  }

  Future<void> changes(Timetable tt) async {
    final changes = tt.reconciliation?.changes;
    if (changes == null || changes.isEmpty) return;
    for(final c in changes) {
      String details(Section s) => [TimeSlotInfo.getFormattedSchedule(s.schedule),s.room,s.instructor]
          .where((v)=>v.isNotEmpty).join(' · ');
      final row = jsonEncode([c.courseCode,c.sectionId,details(c.oldSection),
        c.newSection == null ? 'No longer offered' : details(c.newSection!)]);
      await store.remember('changes.$id',row,limit:25);
    }
  }
}

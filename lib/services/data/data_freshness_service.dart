import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../../constants/app_constants.dart';
import '../../models/data_freshness.dart';
import 'acad_drives_service.dart';

/// When each dataset students depend on was last uploaded, from the markers the
/// upload paths already write.
typedef StudentCheck = ({String label, bool reached, DateTime? stamp});

abstract final class DataFreshnessService {
  static const _limit = Duration(seconds: 8);
  static Future<StudentCheck> _check(String label, Future<DateTime?> Function() probe) async {
    try {
      return (label: label, reached: true, stamp: await probe().timeout(_limit));
    } catch (_) {
      return (label: label, reached: false, stamp: null);
    }
  }

  static Future<StudentCheck> _marker(String label, String path) => _check(label, () async {
    final data = (await (firestoreForTest ?? FirebaseFirestore.instance)
        .doc(path).get(const GetOptions(source: Source.server))).data();
    for (final name in ['uploadedAt', 'updatedAt', 'lastUpdated']) {
      final parsed = parseUploadStamp(data?[name]);
      if (parsed != null) return parsed;
    }
    return null;
  });

  static Future<StudentCheck> timetable(String campus) =>
      _marker('Timetables', 'campuses/$campus/metadata/current');

  static Future<List<StudentCheck>> checkCampus(String campus, {required bool signedIn}) {
    return Future.wait([
      timetable(campus),
      _marker('Academic calendar', 'campuses/$campus/academicCalendar/current'),
      _marker('Exam seating', 'admin_metadata/exam_seating_$campus'),
      _marker('Professor schedules', 'admin_metadata/professors_$campus'),
      _check('Tabulr MCP', () async {
        final url = AppUrls.mcpServer.replaceFirst(RegExp(r'/mcp$'), '/health');
        final response = await http.get(Uri.parse(url));
        if (response.statusCode != 200) throw StateError('Unavailable');
        return parseUploadStamp((jsonDecode(response.body) as Map)['refreshedAt']);
      }),
      if (signedIn) _check('Academic Drives', () async {
        final res = await AcadDrivesService.authedGet(Uri.parse(AppUrls.acadDrivesIndexUrl), _limit);
        if (res.statusCode != 200) throw StateError('Unavailable');
        return parseUploadStamp((jsonDecode(res.body) as Map)['updatedAt']);
      }),
    ]);
  }

  /// Test seam: an in-memory Firestore.
  @visibleForTesting
  static FirebaseFirestore? firestoreForTest;

  static DateTime? _cachedDrivesAt;
  static DateTime? _cachedMcpAt;
  static DateTime? _lastWorkerProbe;

  static Future<List<FreshnessRow>> load() async {
    final db = firestoreForTest ?? FirebaseFirestore.instance;
    Future<DateTime?> stamp(String path, List<String> fields) async {
      try {
        final data = (await db.doc(path).get()).data();
        for (final f in fields) {
          final t = parseUploadStamp(data?[f]);
          if (t != null) return t;
        }
      } catch (_) {
        // A missing or unreadable marker shows as "Never", which is the point.
      }
      return null;
    }

    Future<Map<String?, DateTime?>> perCampus(String Function(String) path, List<String> fields) async {
      final ids = CampusConstants.ids;
      final values = await Future.wait(ids.map((c) => stamp(path(c), fields)));
      return {for (var i = 0; i < ids.length; i++) ids[i]: values[i]};
    }

    final workerFresh = _lastWorkerProbe != null &&
        DateTime.now().difference(_lastWorkerProbe!) < const Duration(minutes: 5);

    Future<DateTime?> drivesIndex() async {
      if (workerFresh) return _cachedDrivesAt;
      try {
        final res = await AcadDrivesService.authedGet(Uri.parse(AppUrls.acadDrivesIndexUrl), const Duration(seconds: 8));
        final parsed = parseUploadStamp((jsonDecode(res.body) as Map)['updatedAt']);
        _cachedDrivesAt = parsed;
        _lastWorkerProbe = DateTime.now();
        return parsed;
      } catch (_) {
        return _cachedDrivesAt;
      }
    }

    Future<DateTime?> mcpHealth() async {
      if (workerFresh) return _cachedMcpAt;
      try {
        final healthUrl = AppUrls.mcpServer.replaceFirst(RegExp(r'/mcp$'), '/health');
        final res = await http.get(Uri.parse(healthUrl)).timeout(const Duration(seconds: 6));
        if (res.statusCode != 200) return _cachedMcpAt;
        final parsed = parseUploadStamp((jsonDecode(res.body) as Map)['refreshedAt']);
        _cachedMcpAt = parsed;
        _lastWorkerProbe = DateTime.now();
        return parsed;
      } catch (_) {
        return _cachedMcpAt;
      }
    }

    final results = await Future.wait([
      perCampus((c) => 'campuses/$c/metadata/current', ['uploadedAt', 'lastUpdated']),
      perCampus((c) => 'campuses/$c/academicCalendar/current', ['updatedAt']),
      perCampus((c) => 'admin_metadata/exam_seating_$c', ['lastUpdated']),
      perCampus((c) => 'admin_metadata/professors_$c', ['lastUpdated']).then(
        (m) async => {
          ...m,
          if (m['hyderabad'] == null)
            'hyderabad': await stamp('admin_metadata/professors', ['lastUpdated']),
        },
      ),
      stamp('reference/prerequisites', ['lastUpdated']).then((t) => {null: t}),
      drivesIndex().then((t) => {null: t}),
      mcpHealth().then((t) => {null: t}),
    ]);
    return [
      FreshnessRow('Timetable', results[0],
          howTo: 'From the booklet PDF', page: AdminPage.timetable),
      FreshnessRow('Academic calendar', results[1],
          howTo: 'Comes with the booklet, or edit it by hand', page: AdminPage.calendar),
      FreshnessRow('Exam seating', results[2],
          howTo: 'From the seating PDF', page: AdminPage.seating),
      FreshnessRow('Professor schedules', results[3],
          howTo: 'Rebuilds when a timetable changes', page: AdminPage.professors),
      FreshnessRow('Prerequisites', results[4],
          howTo: 'Changes only with the Bulletin', page: AdminPage.prerequisites),
      FreshnessRow('Acad Drives', results[5], howTo: 'Syncs every Monday morning'),
      FreshnessRow('Connect AI', results[6],
          howTo: 'Refreshes every hour', page: AdminPage.aiAccess),
    ];
  }
}

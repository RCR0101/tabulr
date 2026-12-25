import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;

import '../../constants/app_constants.dart';
import '../../models/data_freshness.dart';
import 'acad_drives_service.dart';

/// When each dataset students depend on was last uploaded, from the markers the
/// upload paths already write.
abstract final class DataFreshnessService {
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

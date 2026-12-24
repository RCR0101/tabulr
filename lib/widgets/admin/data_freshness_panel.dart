import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../constants/app_constants.dart';
import '../../services/data/acad_drives_service.dart';
import '../../models/data_freshness.dart';
import '../../services/ui/responsive_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import 'admin_workspace.dart';

export '../../models/data_freshness.dart' show FreshnessRow;

/// Shows when each dataset students depend on was last uploaded, and flags
/// anything not refreshed since this term began. Reads only the markers the
/// upload paths already write.
class DataFreshnessPanel extends StatefulWidget {
  const DataFreshnessPanel({super.key, this.rows, this.onOpen});

  /// Loaded once by the dashboard, which shares it with the to-do list.
  final Future<List<FreshnessRow>>? rows;

  /// Opens the place that fixes a row, for the campus tapped.
  final void Function(AdminPage page, String? campus)? onOpen;

  static Future<List<FreshnessRow>> load() => _DataFreshnessPanelState._load();

  @override
  State<DataFreshnessPanel> createState() => _DataFreshnessPanelState();
}

class _DataFreshnessPanelState extends State<DataFreshnessPanel> {
  bool _checking = false;

  /// Runs the weekly LMS and Bulletin check now; anything new appears under
  /// Upstream changes.
  Future<void> _checkNow() async {
    setState(() => _checking = true);
    try {
      final r = await FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
          .httpsCallable('check_upstream_now',
              options: HttpsCallableOptions(timeout: const Duration(minutes: 5)))
          .call();
      final added = ((r.data as Map)['added'] as List?) ?? const [];
      ToastService.showSuccess(added.isEmpty
          ? 'Nothing new on the LMS or the Bulletin page'
          : '${added.length} new. See Upstream changes');
    } catch (e) {
      ToastService.showError('Check failed: $e');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  late final Future<List<FreshnessRow>> _rows = widget.rows ?? _load();

  static DateTime? _cachedDrivesAt;
  static DateTime? _cachedMcpAt;
  static DateTime? _lastWorkerProbe;

  static Future<List<FreshnessRow>> _load() async {
    final db = FirebaseFirestore.instance;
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

  @override
  Widget build(BuildContext context) {
    return AdminSection(
      title: 'Data freshness',
      subtitle: 'Green is this term, amber is last term, red was never uploaded. Tap one to update it.',
      trailing: TextButton.icon(
        icon: _checking
            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.sync_rounded, size: 18),
        label: const Text('Check now'),
        onPressed: _checking ? null : _checkNow,
      ),
      child: FutureBuilder<List<FreshnessRow>>(
        future: _rows,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(AppDesign.spacingMd),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final now = DateTime.now();
          return Column(
            children: [for (final row in snap.data!) _row(context, row, now)],
          );
        },
      ),
    );
  }

  Widget _row(BuildContext context, FreshnessRow row, DateTime now) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          SizedBox(
            width: ResponsiveService.isMobile(context) ? 150 : 280,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(row.label, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                if (row.howTo != null)
                  Text(row.howTo!, style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
              ],
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final e in row.stamps.entries)
                  _chip(context, row, e.key, e.value, now),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(BuildContext context, FreshnessRow row, String? campusId, DateTime? at, DateTime now) {
    final campus = CampusConstants.labels[campusId];
    final state = freshnessOf(at, now);
    final color = switch (state) {
      // success() is the theme's secondary, which is grey in some themes.
      Freshness.current => Color.lerp(Colors.green, Theme.of(context).colorScheme.primary, 0.2)!,
      Freshness.stale => AppDesign.warning(context),
      Freshness.missing => AppDesign.danger(context),
    };
    final when = at == null
        ? 'Never'
        : MaterialLocalizations.of(context).formatShortDate(at.toLocal());
    final word = switch (state) {
      Freshness.current => when,
      Freshness.stale => 'Last term · $when',
      Freshness.missing => 'Never',
    };
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        campus == null ? word : '$campus · $word',
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
    final open = widget.onOpen;
    final page = row.page;
    if (open == null || page == null) return chip;
    return AppTappable(
      borderRadius: AppDesign.cardBorderRadius(context),
      onTap: () => open(page, campusId),
      child: chip,
    );
  }
}

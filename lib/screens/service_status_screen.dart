import '../widgets/common/app_notice.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/data_freshness.dart';
import '../services/data/campus_service.dart';
import '../services/data/data_freshness_service.dart';
import '../services/ui/toast_service.dart';
import '../widgets/app_destinations.dart';
import 'bug_report_screen.dart';

class ServiceStatusScreen extends StatefulWidget {
  const ServiceStatusScreen({super.key});
  @override
  State<ServiceStatusScreen> createState() => _ServiceStatusState();
}

class _ServiceStatusState extends State<ServiceStatusScreen> {
  final campus = CampusService.currentCampus;
  final signedIn = isSignedIn();
  late Future<List<StudentCheck>> checks = probe();
  DateTime? completed;
  Future<List<StudentCheck>> probe() async {
    try {
      return await DataFreshnessService.checkCampus(
        campus.code,
        signedIn: signedIn,
      );
    } finally {
      completed = DateTime.now();
    }
  }

  String stamp(DateTime value) {
    final local = value.toLocal();
    return '${MaterialLocalizations.of(context).formatShortDate(local)} · ${TimeOfDay.fromDateTime(local).format(context)}';
  }

  String detail(StudentCheck s) {
    if (!s.reached) return 'Couldn’t verify from this device';
    if (s.stamp == null) return 'Reachable · Update date unavailable';
    final old = freshnessOf(s.stamp, DateTime.now()) == Freshness.stale;
    return '${old ? 'Before this term' : 'Updated'} · ${stamp(s.stamp!)}';
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppDesign.appBar(
      context,
      title: 'Service status',
      actions: [
        PageInfoHelper.infoButton(context, PageInfoHelper.serviceStatus),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: FutureBuilder<List<StudentCheck>>(
          future: checks,
          builder: (context, data) {
            final previous = data.data ?? const <StudentCheck>[];
            final unverified = previous.where((s) => !s.reached);
            final results = [
              ...unverified,
              ...previous.where((s) => s.reached),
            ];
            final busy = data.connectionState != ConnectionState.done;
            final missingDates =
                results.where((s) => s.reached && s.stamp == null).length;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'BITS ${campus.displayName}',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                Text(
                  'Tabulr ${AppMeta.version} · ${signedIn ? "Signed in" : "Guest"}',
                ),
                const SizedBox(height: 16),
                if (completed != null)
                  Text('Last checked · ${stamp(completed!)}'),
                if (!busy &&
                    (data.hasError ||
                        results.isEmpty ||
                        unverified.isNotEmpty ||
                        missingDates > 0))
                  AppNotice(
                    data.hasError || results.isEmpty
                        ? 'Checks failed on this device. Check your connection and try again.'
                        : unverified.isNotEmpty
                        ? 'Couldn’t verify ${unverified.length} here. Network or access restrictions may be the cause.'
                        : 'All services responded. Update dates are missing for $missingDates.',
                    tone: NoticeTone.warning,
                  ),
                if (busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: LinearProgressIndicator(),
                  ),
                for (final row in results)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      !row.reached
                          ? Icons.cloud_off_outlined
                          : row.stamp == null
                          ? Icons.help_outline
                          : freshnessOf(row.stamp, DateTime.now()) ==
                              Freshness.stale
                          ? Icons.history
                          : Icons.check_circle_outline,
                    ),
                    title: Text(row.label),
                    subtitle: Text(detail(row)),
                  ),
                if (!signedIn) const Text('Sign in to check Acad Drives.'),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed:
                          busy
                              ? null
                              : () => setState(() {
                                checks = probe();
                              }),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Check again'),
                    ),
                    TextButton(
                      onPressed:
                          busy
                              ? null
                              : () => ToastService.copy(
                                [
                                  'Tabulr ${AppMeta.version} · ${campus.displayName}',
                                  for (final row in results)
                                    '${row.label} · ${detail(row)}',
                                ].join('\n'),
                                'Copied service checks without account details',
                              ),
                      child: const Text('Copy diagnostics'),
                    ),
                    if (signedIn)
                      TextButton(
                        onPressed:
                            () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) => const BugReportScreen(),
                              ),
                            ),
                        child: const Text('Report a problem'),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

import 'package:flutter/material.dart';
import '../services/core/erp_availability.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// True opens a new sign-in tab. False uses the student's existing ERP tab.
/// Dismissing the dialog cancels pairing.
Future<bool?> showErpSetup(
  BuildContext context, {
  required String campus,
  required String semester,
  required int courses,
}) {
  final nav = Navigator.of(context);
  return AppDialog.adaptive<bool>(
    context: context,
    title: 'Connect to ERP',
    subtitle: '$campus · $semester',
    icon: Icons.link,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Check section status for $courses ${courses == 1 ? 'course' : 'courses'} '
          'every 15 minutes, including your backups.',
        ),
        const SizedBox(height: 14),
        const Text(
          '1. Sign in to ERP and open Browse Course Catalog in a separate tab.',
        ),
        const SizedBox(height: 6),
        const Text(
          '2. At the subject list, click Tabulr ERP reader in your browser’s Extensions menu.',
        ),
        const SizedBox(height: 14),
        Text(
          'Only course codes, campus and semester go to the reader. '
          'Results stay in this browser. You still register in ERP.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => nav.pop(),
      ),
      AppButton(
        label: 'Use open tab',
        variant: AppButtonVariant.secondary,
        onTap: () => nav.pop(false),
      ),
      AppButton(
        label: 'Open ERP',
        icon: Icons.open_in_new,
        onTap: () => nav.pop(true),
      ),
    ],
  );
}

class ErpPanel extends StatelessWidget {
  const ErpPanel({super.key, required this.data, required this.toggle});
  final ErpAvailability data;
  final VoidCallback toggle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final waiting = data.state == 'waiting' || data.state == 'wrongTab';
    final checking = data.state == 'checking';
    final connected = data.state == 'connected';
    final missing = data.state == 'missing';
    final byCourse = <String, List<MapEntry<String, String>>>{};
    for (final entry in data.sections.entries) {
      final split = entry.key.lastIndexOf(' ');
      if (split < 1) continue;
      final course = entry.key.substring(0, split);
      (byCourse[course] ??= []).add(
        MapEntry(entry.key.substring(split + 1), entry.value),
      );
    }
    final button = switch (data.state) {
      'missing' => 'Check again',
      'ended' => 'Reconnect to ERP',
      'waiting' || 'wrongTab' => 'Cancel setup',
      _ => data.active ? 'Disconnect from ERP' : 'Connect to ERP',
    };
    final heading = switch (data.state) {
      'missing' => 'Reader not detected',
      'busy' => 'Connected in another tab',
      'invalid' => 'Check your timetable',
      'ended' => 'ERP disconnected',
      'wrongTab' => 'Open the subject list',
      'waiting' => 'Waiting for the reader',
      'checking' => 'Checking ${data.current ?? 'sections'}…',
      'connected' => 'ERP connected',
      _ => null,
    };
    final note = switch (data.state) {
      'missing' =>
        'In Chrome or Edge, unzip the reader and go to Extensions → Manage extensions. '
            'Turn on Developer mode, choose Load unpacked and select the reader folder. '
            'If already installed, reload the reader and refresh this page.',
      'busy' => 'Disconnect from your other Registration tab first.',
      'invalid' =>
        'Choose a semester and up to 40 standard course codes including backups.',
      'ended' =>
        'Check your ERP sign-in, then reconnect from the catalog subject list.',
      'waiting' || 'wrongTab' =>
        'In ERP, go to NavBar → Navigator → Self Service → Class Search / Browse Catalog '
            '→ Browse Course Catalog. Select Birla Institute of Tech & Sci. '
            'At the subject list, click Extensions → Tabulr ERP reader within 10 minutes.',
      'connected' => 'Keep the catalog tab open. Use another tab to register.',
      _ => null,
    };
    String time(DateTime date) => TimeOfDay.fromDateTime(date).format(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (heading != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      connected
                          ? Icons.check_circle_outline
                          : waiting || checking
                          ? Icons.schedule
                          : Icons.info_outline,
                      size: 17,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(heading, style: theme.textTheme.titleSmall),
                    ),
                  ],
                ),
                if (checking && data.total > 0) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: data.processed / data.total),
                  const SizedBox(height: 4),
                  Text(
                    '${data.processed} of ${data.total} checked',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
                if (note != null) ...[
                  const SizedBox(height: 5),
                  Text(note, style: theme.textTheme.bodySmall),
                ],
                if (missing && Uri.base.host == 'localhost')
                  const Text(
                    'For localhost use build/erp-reader-local on port 8080.',
                  ),
                if (connected && (data.checked != null || data.next != null))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      [
                        if (data.checked case final stamp?)
                          'Checked ${time(stamp)}',
                        if (data.next case final next?) 'Next ${time(next)}',
                      ].join(' · '),
                      style: theme.textTheme.labelMedium,
                    ),
                  ),
                if (data.skipped.isNotEmpty)
                  Text(
                    'Unverified · ${data.skipped.join(', ')}',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        OutlinedButton.icon(
          icon: Icon(data.active ? Icons.link_off : Icons.link, size: 18),
          onPressed: toggle,
          label: Text(button),
        ),
        if (data.sections.isNotEmpty)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Sections (${data.sections.length})',
              style: theme.textTheme.labelLarge,
            ),
            children: [
              for (final course in byCourse.entries) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(course.key, style: theme.textTheme.titleSmall),
                  ),
                ),
                for (final row in course.value)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 48,
                          child: Text(
                            row.key,
                            style: theme.textTheme.labelLarge,
                          ),
                        ),
                        Expanded(
                          child: Text(
                            row.value,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              Text(
                'For exact counts, open Class Details in another ERP tab and click the reader there.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        const SizedBox(height: 8),
      ],
    );
  }
}

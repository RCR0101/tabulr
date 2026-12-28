import 'package:flutter/material.dart';
import '../services/data/student_plan_sync.dart';

class PlanSyncStatus extends StatelessWidget {
  const PlanSyncStatus(this.record, {super.key, required this.label});
  final PlanRecord? record;
  final String label;

  @override
  Widget build(BuildContext context) {
    final plan = record;
    if (plan == null) return Text('$label · This device only');
    return ValueListenableBuilder(
      valueListenable: plan.state,
      builder: (context, state, _) {
        final (icon, detail) = switch (state) {
          PlanSyncState.checking => (Icons.cloud_queue, 'Checking…'),
          PlanSyncState.synced => (Icons.cloud_done_outlined, 'Synced'),
          PlanSyncState.pending => (Icons.cloud_upload_outlined, 'Syncing…'),
          PlanSyncState.offline => (Icons.cloud_off_outlined, 'Sync pending'),
          PlanSyncState.failed => (Icons.error_outline, 'Couldn’t sync'),
        };
        return Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(icon, size: 17, color: Theme.of(context).colorScheme.primary),
          Text('$label · $detail', style: Theme.of(context).textTheme.bodyMedium),
          if (state == PlanSyncState.failed || state == PlanSyncState.offline)
            TextButton(onPressed: () async {
              await plan.flush();
              await plan.read();
            }, child: const Text('Retry')),
        ]);
      },
    );
  }
}

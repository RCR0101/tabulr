import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../services/data/data_freshness_service.dart';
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

  late final Future<List<FreshnessRow>> _rows = widget.rows ?? DataFreshnessService.load();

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

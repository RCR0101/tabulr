import '../../utils/error_messages.dart';
import '../common/hover_nudge.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/data_freshness_service.dart';
import '../../models/data_freshness.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import 'admin_workspace.dart';
import '../common/tabulr_mark.dart';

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
      final added = await AdminService.checkUpstreamNow();
      ToastService.showSuccess(
        added.isEmpty
            ? 'Nothing new on the LMS or the Bulletin page'
            : '${added.length} new. See Upstream changes',
      );
    } catch (e) {
      ToastService.showError('Check failed. ${getUserFriendlyError('$e')}');
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  late final Future<List<FreshnessRow>> _rows = widget.rows ?? DataFreshnessService.load();

  @override
  Widget build(BuildContext context) {
    return AdminSection(
      title: 'Data freshness',
      subtitle: 'Latest recorded updates',
      trailing: Tooltip(
        message: 'Check upstream sources',
        child: TextButton.icon(
          icon:
              _checking
                  ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                  : const Icon(Icons.sync_rounded, size: 18),
          label: Text(MediaQuery.sizeOf(context).width < 640 ? 'Check' : 'Check upstream sources'),
          onPressed: _checking ? null : _checkNow,
        ),
      ),
      child: FutureBuilder<List<FreshnessRow>>(
        future: _rows,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Padding(
              padding: EdgeInsets.all(AppDesign.spacingMd),
              child: Center(child: TileLoader()),
            );
          }
          final now = DateTime.now();
          final rows = snap.data!;
          return LayoutBuilder(
            builder: (context, constraints) {
              final twoCol = constraints.maxWidth >= 700;
              if (!twoCol) {
                return Column(
                  spacing: AppDesign.spacingMd,
                  children: [for (final row in rows) _row(context, row, now)],
                );
              }
              return Column(
                spacing: AppDesign.spacingMd,
                children: [
                  for (var i = 0; i < rows.length; i += 2)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: AppDesign.spacingLg,
                      children: [
                        Expanded(child: _row(context, rows[i], now)),
                        Expanded(
                          child:
                              i + 1 < rows.length
                                  ? _row(context, rows[i + 1], now)
                                  : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  /// The dataset, then a cell per campus. One campus-wide date sits beside
  /// its name instead.
  Widget _row(BuildContext context, FreshnessRow row, DateTime now) {
    final text = Theme.of(context).textTheme;
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(row.label, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
        if (row.howTo != null)
          Text(row.howTo!, style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
      ],
    );
    final cells = [for (final e in row.stamps.entries) _cell(context, row, e.key, e.value, now)];
    if (cells.length == 1) {
      return Row(
        children: [
          Expanded(child: name),
          const SizedBox(width: AppDesign.spacingSm),
          Expanded(child: cells.single),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        name,
        const SizedBox(height: 6),
        LayoutBuilder(
          builder:
              (context, box) =>
                  box.maxWidth < MediaQuery.textScalerOf(context).scale(390)
                      ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 6,
                        children: cells,
                      )
                      : Row(
                        spacing: 6,
                        children: [for (final cell in cells) Expanded(child: cell)],
                      ),
        ),
      ],
    );
  }

  Widget _cell(
    BuildContext context,
    FreshnessRow row,
    String? campusId,
    DateTime? at,
    DateTime now,
  ) {
    final campus = CampusConstants.labels[campusId];
    final text = Theme.of(context).textTheme;
    final state = freshnessOf(at, now);
    final color = switch (state) {
      // success() is the theme's secondary, which is grey in some themes.
      Freshness.current => Color.lerp(Colors.green, Theme.of(context).colorScheme.primary, 0.2)!,
      Freshness.stale => AppDesign.warning(context),
      Freshness.missing => AppDesign.danger(context),
    };
    final when =
        at == null
            ? 'No update recorded'
            : MaterialLocalizations.of(context).formatShortMonthDay(at.toLocal());
    final cell = Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (campus != null)
            Text(
              campus,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: text.bodySmall?.copyWith(color: AppDesign.muted(context)),
            ),
          Row(
            children: [
              Icon(
                switch (state) {
                  Freshness.current => Icons.check_circle_rounded,
                  Freshness.stale => Icons.history_rounded,
                  Freshness.missing => Icons.error_rounded,
                },
                size: 14,
                color: color,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  when,
                  semanticsLabel: state == Freshness.stale ? '$when, last term' : when,
                  style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              if (row.page != null && widget.onOpen != null)
                HoverNudge(child: const Icon(Icons.chevron_right, size: 14)),
            ],
          ),
        ],
      ),
    );
    final open = widget.onOpen;
    final page = row.page;
    if (open == null || page == null) return cell;
    return AppTappable(
      borderRadius: AppDesign.innerBorderRadius(context),
      onTap: () => open(page, campusId),
      child: cell,
    );
  }
}

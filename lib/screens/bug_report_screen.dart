import 'package:flutter/material.dart';
import '../services/data/device_preferences.dart';
import '../models/bug_report.dart';
import '../utils/datetime_utils.dart';
import '../services/data/auth_service.dart';
import '../services/data/bug_report_service.dart';
import '../services/ui/page_leave_warning_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import '../widgets/bug_status_chip.dart';
import '../widgets/bug_thread.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dropdown.dart';

class BugReportScreen extends StatefulWidget {
  const BugReportScreen({super.key});

  @override
  State<BugReportScreen> createState() => _BugReportScreenState();
}

class _BugReportScreenState extends State<BugReportScreen> {
  final BugReportService _service = BugReportService();
  final AuthService _auth = AuthService();
  final TextEditingController _descController = TextEditingController();

  String? _category;
  String? _subCategory;
  bool _submitting = false;

  // Client-side pagination over the user's (capped) report stream.
  static const int _pageSize = 5;
  int _page = 0;

  /// Reports whose conversation is expanded. Threads are mounted only while
  /// open so the screen doesn't hold a listener per row.
  final Set<String> _openThreads = {};

  static const _leaveSource = 'bugReport';

  /// When each report's conversation was last opened on this device.
  DevicePreferences? _prefs;

  bool _hasNewReply(BugReport r) =>
      r.hasUnreadForUser &&
      r.lastAdminReplyAt!.millisecondsSinceEpoch >
          (_prefs?.lastRead(r.id) ?? 0);

  void _toggleThread(BugReport r) {
    // On closing too: a reply may have come while it was open.
    if (r.lastAdminReplyAt case final at?) {
      _prefs?.markRead(r.id, at).ignore();
    }
    setState(() {
      if (!_openThreads.remove(r.id)) _openThreads.add(r.id);
    });
  }

  // Cached so form rebuilds don't re-subscribe and flash the loading state.
  Stream<List<BugReport>>? _reportsStream;

  @override
  void initState() {
    super.initState();
    if (_auth.isAuthenticated) {
      _reportsStream = _service.myReports();
    }
    _descController.addListener(
      () => PageLeaveWarningService().setUnsaved(
        _leaveSource,
        _descController.text.isNotEmpty,
      ),
    );
    DevicePreferences.open().then((prefs) {
      if (mounted) setState(() => _prefs = prefs);
    }).ignore();
  }

  @override
  void dispose() {
    PageLeaveWarningService().clear(_leaveSource);
    _descController.dispose();
    super.dispose();
  }

  List<String> get _subOptions =>
      _category == null ? const [] : (bugReportTaxonomy[_category] ?? const []);

  Future<void> _submit() async {
    final desc = _descController.text.trim();
    if (_category == null || _subCategory == null) {
      ToastService.showError('Please pick a category and sub-category');
      return;
    }
    if (desc.isEmpty) {
      ToastService.showError('Please describe the issue');
      return;
    }

    setState(() => _submitting = true);
    final ok = await _service.submitReport(
      category: _category!,
      subCategory: _subCategory!,
      description: desc,
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    if (ok) {
      setState(() {
        _category = null;
        _subCategory = null;
        _descController.clear();
        _page = 0;
      });
      ToastService.showSuccess('Report sent. Thank you');
    } else {
      ToastService.showError(
        'Could not send your report. Check that you are signed in.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.bug_report_outlined,
          title: 'Report a Problem',
          subtitle: 'Reports and replies',
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.bugReport)],
        centerTitle: false,
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            children: [
              _buildForm(context),
              const SizedBox(height: AppDesign.spacingLg),
              _buildPastReports(context),
              const SizedBox(height: AppDesign.spacingXl),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildForm(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (!_auth.isAuthenticated) {
      return Container(
        padding: const EdgeInsets.all(AppDesign.spacingLg),
        decoration: AppDesign.cardDecoration(context),
        child: Row(
          children: [
            Icon(Icons.lock_outline, color: AppDesign.muted(context)),
            const SizedBox(width: AppDesign.spacingMd),
            Expanded(
              child: Text(
                'Sign in with Google to report a problem and see replies.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ],
        ),
      );
    }

    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'New report',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: AppDesign.spacingLg),
          AppDropdown<String>(
            value: _category,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(context, label: 'Category'),
            items:
                bugReportTaxonomy.keys
                    .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                    .toList(),
            onChanged:
                (v) => setState(() {
                  _category = v;
                  _subCategory = null; // reset dependent field
                }),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          AppDropdown<String>(
            value: _subCategory,
            isExpanded: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Sub-category',
              hint: _category == null ? 'Category first' : null,
            ),
            items:
                _subOptions
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
            onChanged:
                _category == null
                    ? null
                    : (v) => setState(() => _subCategory = v),
          ),
          const SizedBox(height: AppDesign.spacingMd),
          TextField(
            controller: _descController,
            maxLines: 5,
            minLines: 3,
            maxLength: 1000,
            textInputAction: TextInputAction.newline,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Description',
              hint: 'What did you do, and what went wrong?',
            ),
          ),
          const SizedBox(height: AppDesign.spacingSm),
          LayoutBuilder(
            builder: (context, box) {
              final privacy = Text(
                'Only you and the Tabulr team can see your reports.',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              );
              final submit = AppButton(
                label: 'Submit report',
                icon: Icons.send_rounded,
                isLoading: _submitting,
                onTap: _submitting ? null : _submit,
              );
              return box.maxWidth <
                      450 * MediaQuery.textScalerOf(context).scale(1)
                  ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [privacy, submit],
                  )
                  : Row(
                    spacing: 16,
                    children: [Expanded(child: privacy), submit],
                  );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPastReports(BuildContext context) {
    if (!_auth.isAuthenticated) return const SizedBox.shrink();

    return StreamBuilder<List<BugReport>>(
      stream: _reportsStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const GenericListSkeleton(count: 3);
        }
        if (snapshot.hasError) {
          return const Padding(
            padding: EdgeInsets.only(top: AppDesign.spacingLg),
            child: EmptyStateWidget(
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load your reports",
              subtitle:
                  'They are safe. Check your connection and open this page again.',
            ),
          );
        }
        final reports = snapshot.data ?? const <BugReport>[];
        if (reports.isEmpty) {
          return const Padding(
            padding: EdgeInsets.only(top: AppDesign.spacingLg),
            child: EmptyStateWidget(
              icon: Icons.inbox_outlined,
              title: 'No reports yet',
              subtitle: 'Problems you report will show up here.',
            ),
          );
        }

        final pageCount = (reports.length + _pageSize - 1) ~/ _pageSize;
        final page = _page.clamp(0, pageCount - 1);
        final start = page * _pageSize;
        final pageItems = reports.sublist(
          start,
          (start + _pageSize).clamp(0, reports.length),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(
                left: AppDesign.spacingXs,
                bottom: AppDesign.spacingSm,
              ),
              child: Text(
                'Your reports (${reports.length})',
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
            ...pageItems.map((r) => _reportCard(context, r)),
            if (pageCount > 1) _paginationBar(context, page, pageCount),
          ],
        );
      },
    );
  }

  Widget _reportCard(BuildContext context, BugReport r) {
    final scheme = Theme.of(context).colorScheme;
    final open = _openThreads.contains(r.id);
    return Container(
      // Or a half-typed reply moves to whichever report takes this place.
      key: ValueKey(r.id),
      margin: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${r.category} · ${r.subCategory}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: AppDesign.spacingSm),
              BugStatusChip(status: r.status, small: true),
            ],
          ),
          const SizedBox(height: AppDesign.spacingXs),
          Text(r.description, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: AppDesign.spacingSm),
          Row(
            children: [
              Text(
                formatRelativeDate(r.createdAt),
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              const Spacer(),
              if (_hasNewReply(r) && !open) ...[
                Text(
                  'New reply',
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: AppDesign.spacingSm),
              ],
              TextButton.icon(
                onPressed: () => _toggleThread(r),
                icon: Icon(
                  open ? Icons.expand_less : Icons.forum_outlined,
                  size: 18,
                ),
                label: Text(open ? 'Hide' : 'Conversation'),
              ),
            ],
          ),
          if (open) ...[
            Divider(color: scheme.outline.withValues(alpha: 0.2)),
            const SizedBox(height: AppDesign.spacingSm),
            BugThread(reportId: r.id, asAdmin: false),
          ],
        ],
      ),
    );
  }

  Widget _paginationBar(BuildContext context, int page, int pageCount) {
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingSm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            onPressed: page > 0 ? () => setState(() => _page = page - 1) : null,
            icon: const Icon(Icons.chevron_left),
            tooltip: 'Previous',
          ),
          Text(
            'Page ${page + 1} of $pageCount',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          IconButton(
            onPressed:
                page < pageCount - 1
                    ? () => setState(() => _page = page + 1)
                    : null,
            icon: const Icon(Icons.chevron_right),
            tooltip: 'Next',
          ),
        ],
      ),
    );
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../models/acad_resource_type.dart';
import '../../services/data/acad_drives_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/admin/admin_workspace.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/tabulr_surface.dart';
import '../../widgets/common/app_tappable.dart';

typedef _Doc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// The queue of drive links students submitted from Acad Drives. Approving
/// one adds it to the crawler's registry; the next
/// `scripts/acad-drives` sync picks it up.
class DriveSubmissionsScreen extends StatefulWidget {
  const DriveSubmissionsScreen({super.key});

  @override
  State<DriveSubmissionsScreen> createState() => _DriveSubmissionsScreenState();
}

class _DriveSubmissionsScreenState extends State<DriveSubmissionsScreen> {
  final _service = AcadDrivesService();
  late final _stream = _service.pendingSubmissions();
  late final _reportsStream = _service.openReports();
  final Set<String> _busy = {};
  int _tab = 0;
  bool _selecting = false;
  final _selected = <String>{};

  void _finishSelecting() {
    _selecting = false;
    _selected.clear();
  }

  /// During a batch operation, no single card can be acted on.
  bool _working = false;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.add_link_rounded,
          title: 'Drive Submissions',
          subtitle: 'Review new drives and broken-file reports',
        ),
        centerTitle: false,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppDesign.spacingMd,
              AppDesign.spacingMd,
              AppDesign.spacingMd,
              0,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Submissions')),
                  ButtonSegment(value: 1, label: Text('File Reports')),
                ],
                selected: {_tab},
                onSelectionChanged:
                    _working
                        ? null
                        : (s) => setState(() {
                          _tab = s.first;
                          _finishSelecting();
                        }),
              ),
            ),
          ),
          Expanded(child: _tab == 0 ? _buildSubmissions() : _buildReports()),
        ],
      ),
    );
  }

  Widget _buildSubmissions() => _queue(
    key: 'submissions',
    stream: _stream,
    failed: 'Could not load submissions',
    emptyIcon: Icons.inbox_outlined,
    emptyTitle: 'Nothing to review',
    emptySubtitle: 'New drive links from students show up here.',
    noun: 'submission',
    rejectLabel: 'Reject selected',
    onRejectAll:
        (docs) => _forAll(
          docs,
          title: 'Reject ${docs.length} selected ${docs.length == 1 ? 'drive' : 'drives'}?',
          message: 'None of these drives will be added to Acad Drives.',
          confirmLabel: 'Reject selected',
          isDangerous: true,
          done: 'Rejected',
          act: (doc) async {
            await _service.rejectSubmission(doc.reference);
            return true;
          },
        ),
    approveLabel: 'Approve selected',
    onApproveAll:
        (docs) => _forAll(
          docs,
          title: 'Approve ${docs.length} selected ${docs.length == 1 ? 'drive' : 'drives'}?',
          message:
              'Each drive keeps the title its student gave it, and syncs on '
              'the next crawler run. One whose name is already taken stays here '
              'for you to rename.',
          confirmLabel: 'Approve selected',
          done: 'Approved',
          act: (doc) async {
            final name = (doc.data()['title'] ?? '').toString().trim();
            return name.isNotEmpty && await _service.approveSubmission(doc, name: name);
          },
        ),
    card: _card,
  );

  Widget _buildReports() => _queue(
    key: 'reports',
    stream: _reportsStream,
    failed: 'Could not load reports',
    emptyIcon: Icons.check_circle_outline,
    emptyTitle: 'No open file reports',
    emptySubtitle: 'Student reports of broken or misfiled files appear here.',
    noun: 'report',
    rejectLabel: 'Dismiss selected',
    onRejectAll: (docs) => _resolveAll(docs, 'dismissed'),
    approveLabel: 'Mark selected fixed',
    onApproveAll: (docs) => _resolveAll(docs, 'fixed'),
    card: _reportCard,
  );

  Future<void> _resolveAll(List<_Doc> docs, String status) => _forAll(
    docs,
    title: 'Mark ${docs.length} selected ${docs.length == 1 ? 'report' : 'reports'} as $status?',
    message: 'They leave this list.',
    confirmLabel: 'Mark selected',
    done: 'Closed',
    act: (doc) async {
      await _service.resolveReport(doc.reference, status: status);
      return true;
    },
  );

  /// Runs [act] on every document one at a time, so two drives with the same
  /// name can't both pass the name check. It returns false to leave one behind.
  Future<void> _forAll(
    List<_Doc> docs, {
    required String title,
    required String message,
    required String confirmLabel,
    required String done,
    required Future<bool> Function(_Doc doc) act,
    bool isDangerous = false,
  }) async {
    final ok = await AppDialog.confirm(
      context: context,
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      isDangerous: isDangerous,
    );
    if (!ok || !mounted) return;
    setState(() => _working = true);
    var n = 0;
    var failed = 0;
    for (final doc in docs) {
      try {
        if (await act(doc)) n++;
      } catch (_) {
        failed++;
      }
    }
    if (mounted) {
      setState(() {
        _working = false;
        _finishSelecting();
      });
    }
    final left = docs.length - n;
    if (left == 0) {
      ToastService.showSuccess('$done $n');
    } else {
      ToastService.showWarning(
        '$done $n of ${docs.length}. '
        '${failed > 0 ? '$failed failed; try those again.' : '$left need a different name.'}',
      );
    }
  }

  Widget _queue({
    required String key,
    required Stream<List<_Doc>> stream,
    required String failed,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
    required String noun,
    required String rejectLabel,
    required void Function(List<_Doc>) onRejectAll,
    required String approveLabel,
    required void Function(List<_Doc>) onApproveAll,
    required Widget Function(BuildContext, _Doc) card,
  }) => StreamBuilder<List<_Doc>>(
    key: ValueKey(key),
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) {
        return const GenericListSkeleton();
      }
      if (snapshot.hasError) {
        return Center(
          child: EmptyStateWidget(
            icon: Icons.error_outline,
            title: failed,
            subtitle: 'Check your admin access and try again.',
          ),
        );
      }
      final docs = snapshot.data ?? const <_Doc>[];
      if (docs.isEmpty) {
        return Center(
          child: EmptyStateWidget(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle),
        );
      }
      final selected = docs.where((d) => _selected.contains(d.id)).toList();
      final disabled = _working || selected.isEmpty;
      return SingleChildScrollView(
        child: AdminWorkspace(
          child: ReviewQueue(
            selecting: _selecting,
            onSelect:
                _working || _busy.isNotEmpty
                    ? null
                    : () => setState(() {
                      if (_selecting) {
                        _finishSelecting();
                      } else {
                        _selecting = true;
                      }
                    }),
            onSelectAll:
                _working
                    ? null
                    : () => setState(() {
                      _selected.clear();
                      if (selected.length != docs.length) {
                        _selected.addAll(docs.map((d) => d.id));
                      }
                    }),
            allSelected: selected.length == docs.length,
            title:
                _selecting
                    ? '${selected.length} of ${docs.length} selected'
                    : '${docs.length} $noun${docs.length == 1 ? '' : 's'} to review',
            rejectLabel: rejectLabel,
            onRejectAll: disabled ? null : () => onRejectAll(selected),
            approveLabel: approveLabel,
            onApproveAll: disabled ? null : () => onApproveAll(selected),
            cards: [for (final doc in docs) card(context, doc)],
          ),
        ),
      );
    },
  );

  Widget _selectCard(_Doc doc, String name) => CheckboxListTile(
    value: _selected.contains(doc.id),
    title: Text('Select $name'),
    controlAffinity: ListTileControlAffinity.leading,
    contentPadding: EdgeInsets.zero,
    onChanged:
        _working
            ? null
            : (checked) => setState(() {
              if (checked == true) {
                _selected.add(doc.id);
              } else {
                _selected.remove(doc.id);
              }
            }),
  );

  Widget _reportCard(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final d = doc.data();
    final reportedAt = (d['reportedAt'] as Timestamp?)?.toDate();
    final busy = _working || _busy.contains(doc.id);
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final note = (d['note'] ?? '').toString().trim();

    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (d['fileName'] ?? d['fileId'] ?? 'Unknown file').toString(),
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            [
              (d['reason'] ?? 'other').toString().replaceAll('_', ' '),
              if (d['courseCode'] != null) d['courseCode'].toString(),
              if (d['reportedBy'] != null) d['reportedBy'].toString(),
              if (reportedAt != null) MaterialLocalizations.of(context).formatShortDate(reportedAt),
            ].join('  ·  '),
            style: muted,
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: AppDesign.spacingSm),
            Text(note, style: text.bodyMedium),
          ],
          const SizedBox(height: AppDesign.spacingSm),
          if (_selecting)
            _selectCard(doc, "report")
          else
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : () => _resolveReport(doc, 'dismissed'),
                  child: const Text('Dismiss'),
                ),
                const SizedBox(width: AppDesign.spacingSm),
                FilledButton(
                  onPressed: busy ? null : () => _resolveReport(doc, 'fixed'),
                  child: const Text('Mark Fixed'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _resolveReport(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
    String status,
  ) async {
    setState(() => _busy.add(doc.id));
    try {
      await _service.resolveReport(doc.reference, status: status);
      ToastService.showSuccess('Report marked $status');
    } catch (e) {
      ToastService.showError('Could not update report: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(doc.id));
    }
  }

  Widget _card(BuildContext context, QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final d = doc.data();
    final link = (d['driveLink'] ?? '').toString();
    final type =
        d['resourceType'] == null ? null : AcadResourceType.fromKey(d['resourceType'] as String);
    final submittedAt = (d['submittedAt'] as Timestamp?)?.toDate();
    final busy = _working || _busy.contains(doc.id);
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            (d['title'] ?? '').toString(),
            style: text.titleSmall?.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            [
              'by ${d['contributorName']}',
              d['submittedBy'],
              if (submittedAt != null)
                MaterialLocalizations.of(context).formatShortDate(submittedAt),
            ].join('  ·  '),
            style: muted,
          ),
          const SizedBox(height: AppDesign.spacingSm),
          AppTappable(
            borderRadius: AppDesign.borderRadiusSm,
            onTap: () {
              final uri = Uri.tryParse(link);
              if (uri != null && (uri.isScheme('https') || uri.isScheme('http'))) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
            child: Text(
              link,
              style: text.bodyMedium?.copyWith(color: scheme.primary),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (d['courseCode'] != null || type != null) ...[
            const SizedBox(height: AppDesign.spacingSm),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (d['courseCode'] != null) Chip(label: Text('Course: ${d['courseCode']}')),
                if (type != null) Chip(label: Text(type.label)),
              ],
            ),
          ],
          const SizedBox(height: AppDesign.spacingSm),
          if (_selecting)
            _selectCard(doc, "submission")
          else
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(
                  onPressed: busy ? null : () => _reject(doc),
                  child: const Text('Reject'),
                ),
                const SizedBox(width: AppDesign.spacingSm),
                FilledButton(
                  onPressed: busy ? null : () => _approve(doc),
                  child: const Text('Approve'),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Future<void> _approve(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final name = await AppDialog.input(
      context: context,
      title: 'Name this drive',
      initialValue: (doc.data()['title'] ?? '').toString(),
      hint: 'Public drive name',
      confirmLabel: 'Approve',
    );
    if (name == null || name.trim().isEmpty) return;
    setState(() => _busy.add(doc.id));
    try {
      final added = await _service.approveSubmission(doc, name: name);
      if (added) {
        ToastService.showSuccess('Added "$name". It syncs on the next crawler run.');
      } else {
        ToastService.showError('A drive called "$name" already exists. Pick another name.');
      }
    } catch (e) {
      ToastService.showError('Could not approve: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(doc.id));
    }
  }

  Future<void> _reject(QueryDocumentSnapshot<Map<String, dynamic>> doc) async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Reject this drive?',
      message: '“${doc.data()['title']}” will leave the queue without being added to Acad Drives.',
      confirmLabel: 'Reject',
      isDangerous: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _busy.add(doc.id));
    try {
      await _service.rejectSubmission(doc.reference);
    } catch (e) {
      ToastService.showError('Could not reject: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(doc.id));
    }
  }
}

/// A review queue with explicit selection before bulk actions, then the cards
/// in as many columns as fit.
class ReviewQueue extends StatelessWidget {
  const ReviewQueue({
    super.key,
    required this.title,
    required this.rejectLabel,
    required this.onRejectAll,
    required this.approveLabel,
    required this.onApproveAll,
    required this.cards,
    required this.onSelect,
    this.selecting = false,
    this.onSelectAll,
    this.allSelected = false,
  });

  final String title;
  final String rejectLabel;
  final VoidCallback? onRejectAll;
  final String approveLabel;
  final VoidCallback? onApproveAll;
  final List<Widget> cards;
  final VoidCallback? onSelect;
  final bool selecting;
  final VoidCallback? onSelectAll;
  final bool allSelected;

  static const double _minCardWidth = 340;

  @override
  Widget build(BuildContext context) {
    const gap = AppDesign.spacingMd;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: gap,
          runSpacing: AppDesign.spacingSm,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            TextButton(onPressed: onSelect, child: Text(selecting ? 'Cancel' : 'Select')),
            if (selecting)
              Wrap(
                spacing: AppDesign.spacingSm,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: onSelectAll,
                    child: Text(allSelected ? 'Clear selection' : 'Select all'),
                  ),
                  OutlinedButton.icon(
                    onPressed: onRejectAll,
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: Text(rejectLabel),
                  ),
                  FilledButton.icon(
                    onPressed: onApproveAll,
                    icon: const Icon(Icons.done_all_rounded, size: 18),
                    label: Text(approveLabel),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: gap),
        LayoutBuilder(
          builder: (context, box) {
            final columns = ((box.maxWidth + gap) ~/ (_minCardWidth + gap)).clamp(1, 3);
            return Column(
              spacing: gap,
              children: [
                for (var i = 0; i < cards.length; i += columns)
                  Row(
                    spacing: gap,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var c = i; c < i + columns; c++)
                        Expanded(child: c < cards.length ? cards[c] : const SizedBox.shrink()),
                    ],
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

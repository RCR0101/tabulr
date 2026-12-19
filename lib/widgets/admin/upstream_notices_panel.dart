import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_constants.dart';
import '../../services/data/auth_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_dialog.dart';
import 'admin_workspace.dart';
import 'timetable_changes_review.dart';

/// What the scheduled checks found upstream and no admin has dealt with yet:
/// LMS timetable-change and seating posts, a new Bulletin, new faculty on the
/// BITS website. Seating and roster notices arrive parsed and can be applied
/// here in one step; timetable changes open a per-row review
/// ([TimetableChangesReview]). Hidden entirely when the queue is empty.
class UpstreamNoticesPanel extends StatefulWidget {
  const UpstreamNoticesPanel({super.key});

  @override
  State<UpstreamNoticesPanel> createState() => _UpstreamNoticesPanelState();
}

class _UpstreamNoticesPanelState extends State<UpstreamNoticesPanel> {
  // Held, not rebuilt: the admin screen rebuilds on every upload progress tick.
  late final _stream = FirebaseFirestore.instance
      .collection('upstream_notices')
      .where('status', isEqualTo: 'new')
      .snapshots();
  final Set<String> _busy = {};

  FirebaseFunctions get _functions =>
      FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion);

  Future<void> _close(DocumentReference ref, String status) => ref.update({
        'status': status,
        'handledBy': AuthService().userEmail,
        'handledAt': FieldValue.serverTimestamp(),
      });

  /// Seating replaces the campus's exam seating; a roster adds new faculty
  /// through the same rebuild as Professor Schedules.
  Future<void> _apply(QueryDocumentSnapshot<Map<String, dynamic>> d) async {
    final kind = d.data()['kind'];
    final ok = await AppDialog.confirm(
      context: context,
      title: kind == 'seating' ? 'Replace exam seating?' : 'Add the new faculty?',
      message: kind == 'seating'
          ? "Hyderabad's exam seating is replaced with this PDF: ${d.data()['preview'] ?? ''}."
          : 'They are added to Professor Chambers with their email and phone; '
              'chambers and names already on file are kept.',
      confirmLabel: 'Apply',
    );
    if (!ok || !mounted) return;
    setState(() => _busy.add(d.id));
    try {
      if (kind == 'seating') {
        final r = await _functions
            .httpsCallable('apply_seating_notice',
                options: HttpsCallableOptions(timeout: const Duration(minutes: 5)))
            .call({'noticeId': d.id});
        ToastService.showSuccess('Seating updated: ${(r.data as Map)['preview']}');
      } else {
        final r = await _functions
            .httpsCallable('rebuildProfessorSchedules',
                options: HttpsCallableOptions(timeout: const Duration(minutes: 9)))
            .call({'campusCode': 'hyderabad', 'usePending': true});
        await _close(d.reference, 'done');
        final respelled = ((r.data as Map)['respelled'] as List?)?.cast<Object>() ?? const [];
        if (respelled.isNotEmpty && mounted) {
          AppDialog.adaptive(
            context: context,
            title: 'Matched by spelling — please check',
            content: Text(respelled.join('\n')),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('OK'))],
          );
        } else {
          ToastService.showSuccess('New faculty added');
        }
      }
    } catch (e) {
      ToastService.showError('Could not apply: $e');
    } finally {
      if (mounted) setState(() => _busy.remove(d.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        final docs = [...?snap.data?.docs]
          ..sort((a, b) => '${b.data()['postedAt']}'.compareTo('${a.data()['postedAt']}'));
        if (docs.isEmpty) return const SizedBox.shrink();
        return Padding(
          // Its own gap below: nothing is drawn, gap included, when it is empty.
          padding: const EdgeInsets.only(bottom: AppDesign.spacingMd),
          child: AdminSection(
            title: 'Upstream changes',
            subtitle: '${docs.length} new since you last looked. Apply them, then mark done.',
            trailing: Icon(Icons.campaign_rounded, size: 19, color: AppDesign.warning(context)),
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, d) in docs.indexed) ...[
                  if (i > 0) Divider(height: 1, color: AppDesign.dividerColor(context)),
                  UpstreamNoticeRow(
                    data: d.data(),
                    busy: _busy.contains(d.id),
                    onClose: (status) => _close(d.reference, status),
                    onApply: () => _apply(d),
                    onReview: () => AppDialog.adaptive(
                      context: context,
                      title: '${d.data()['title']}',
                      maxWidth: 720,
                      content: TimetableChangesReview(noticeId: d.id),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

/// One notice: what it is on the left, what to do about it on the right, and
/// the buttons underneath where there is no room beside.
class UpstreamNoticeRow extends StatelessWidget {
  const UpstreamNoticeRow({
    super.key,
    required this.data,
    required this.onClose,
    required this.onApply,
    required this.onReview,
    this.busy = false,
  });

  final Map<String, dynamic> data;
  final bool busy;
  final void Function(String status) onClose;
  final VoidCallback onApply;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final kind = data['kind'];
    final review = kind == 'timetable_changes';
    final apply = (kind == 'seating' && data['applicable'] == true) || kind == 'roster';
    final attachments = data['attachments'] as List? ?? const [];

    final about = Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.1),
            borderRadius: AppDesign.innerBorderRadius(context),
          ),
          child: Icon(
            switch (kind) {
              'timetable_changes' => Icons.edit_calendar_rounded,
              'seating' => Icons.event_seat_rounded,
              'roster' => Icons.school_rounded,
              _ => Icons.description_outlined,
            },
            size: 18,
            color: scheme.primary,
          ),
        ),
        const SizedBox(width: AppDesign.spacingSm + 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${data['title']}',
                  style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              if (data['preview'] != null) ...[
                const SizedBox(height: AppDesign.spacingXxs),
                Text('${data['preview']}',
                    style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
              ],
              if (attachments.isNotEmpty) ...[
                const SizedBox(height: AppDesign.spacingXs),
                Wrap(
                  spacing: AppDesign.spacingSm + 4,
                  runSpacing: AppDesign.spacingXs,
                  children: [
                    for (final a in attachments)
                      InkWell(
                        onTap: () => launchUrl(Uri.parse('${a['url']}'),
                            mode: LaunchMode.externalApplication),
                        child: Text('${a['name']}',
                            style: text.bodySmall?.copyWith(color: scheme.primary)),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: AppDesign.spacingSm,
      runSpacing: AppDesign.spacingSm,
      alignment: WrapAlignment.end,
      children: [
        TextButton(
          onPressed: busy ? null : () => onClose('dismissed'),
          child: const Text('Dismiss'),
        ),
        if (!apply)
          OutlinedButton(
            onPressed: busy ? null : () => onClose('done'),
            child: const Text('Done'),
          ),
        if (review) FilledButton(onPressed: onReview, child: const Text('Review')),
        if (apply)
          FilledButton(
            onPressed: busy ? null : onApply,
            child: Text(busy ? 'Applying…' : 'Apply'),
          ),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppDesign.spacingMd,
        vertical: AppDesign.spacingSm + 4,
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 620
            ? Row(
                children: [
                  Expanded(child: about),
                  const SizedBox(width: AppDesign.spacingMd),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  about,
                  const SizedBox(height: AppDesign.spacingSm),
                  actions,
                ],
              ),
      ),
    );
  }
}

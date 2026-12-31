import '../services/data/student_features.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/data/shared_links.dart';
import 'shared_links.dart';
import '../services/data/availability.dart';
import '../services/ui/native_share.dart';
import '../services/ui/toast_service.dart';
import '../utils/datetime_utils.dart';
import 'common/app_dialog.dart';

/// Returns true only for explicit full timetable sharing.
Future<bool?> chooseShare(BuildContext context, Timetable week) =>
    AppDialog.open<bool>(context: context, builder: (_) => _SharingOptions(week));

class _SharingOptions extends StatefulWidget {
  const _SharingOptions(this.week);
  final Timetable week;
  @override
  State<_SharingOptions> createState() => _SharingState();
}

class _SharingState extends State<_SharingOptions> with WatchStudentFeatures {
  final days = DayOfWeek.values.toSet();
  final links = <SharedLink>[];
  int duration = 7;
  bool busy = false;
  bool full = false;

  Future<void> change([SharedLink? link]) async {
    setState(() => busy = true);
    try {
      if (link == null) {
        // The server allows 30 days by its own clock; this device's may be ahead.
        final until = DateTime.now().add(
          duration == 30
              ? const Duration(days: 29, hours: 12)
              : Duration(days: duration),
        );
        final code = await Availability.publish(widget.week, days, until);
        links.insert(0, SharedLink(LinkKind.availability, code, 'Availability only', expires: until));
      } else {
        await link.revoke();
        links.remove(link);
      }
    } catch (_) {
      ToastService.showError('Couldn’t update the link. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialogFrame(
    title: 'Share your week',
    content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (!StudentFeature.sharing.enabled)
        const Text('New shares are temporarily paused.')
      else ...[
      RadioGroup<bool>(groupValue: full, onChanged: busy ? (_) {} : (v) => setState(() => full = v!),
        child: const Column(children: [
          RadioListTile(value: false, title: Text('Availability only'),
              subtitle: Text('Busy hours only. No name, courses, rooms or instructors.')),
          RadioListTile(value: true, title: Text('Full timetable'),
              subtitle: Text('Include your name and all sections. Signed-in students can copy this plan.')),
        ])),
      if (!full) ...[
        const Text('Share class times on these days. Other days appear busy. Personal events are excluded.'),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 8, children: [
          for (final day in DayOfWeek.values) FilterChip(
            label: Text(getDayName(day).substring(0,3)), selected: days.contains(day),
            onSelected: busy ? null : (v) => setState(() => v ? days.add(day) : days.remove(day))),
        ]),
        const SizedBox(height: 12),
        Wrap(spacing: 6, runSpacing: 8, children: [
          for (final n in [1,7,30]) ChoiceChip(label: Text(n == 1 ? '24 hours' : '$n days'),
            selected: duration == n, onSelected: busy ? null : (_) => setState(() => duration = n)),
        ]),
        const SizedBox(height: 8),
        const Text('Signed-in students can open this snapshot until expiry. Manage links from any signed-in device.'),
        for (final link in links) Builder(builder: (_) {
          final url = link.url;
          final end = link.expires!;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Divider(),
            Text('Expires ${end.toString().substring(0,16)} · ${link.id.substring(2,8)}'),
            Wrap(children: [
              TextButton(onPressed: () => shareText(url), child: const Text('Share')),
              TextButton(onPressed: () => ToastService.copy(url, 'Availability link copied'),
                  child: const Text('Copy')),
              TextButton(onPressed: busy ? null : () => change(link), child: const Text('Revoke')),
            ]),
          ]);
        }),
      ],
      ],
      TextButton.icon(
        icon: const Icon(Icons.link_rounded),
        onPressed: busy ? null : () async {
          await showSharedLinks(context, [widget.week]);
          if (mounted) setState(links.clear);
        },
        label: const Text('Manage shared links'),
      ),
      if (busy) const LinearProgressIndicator(),
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
      if (StudentFeature.sharing.enabled) FilledButton(onPressed: busy ? null : full ? () => Navigator.pop(context,true)
          : days.isEmpty ? null : () => change(),
          child: Text(full ? 'Share full week' : 'Link for signed-in students')),
    ],
  );
}

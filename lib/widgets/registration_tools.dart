import 'dart:math';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/registration.dart';
import '../services/ui/toast_service.dart';
import 'common/app_dialog.dart';
import 'common/app_notice.dart';
import 'week_print.dart';

Future<List<String>?> editFallbacks(
  BuildContext context,
  Registration session,
  SelectedSection item,
) {
  final order = session.chain(item);
  final all = session.backups(item);
  return AppDialog.panel<List<String>>(
    context: context,
    title: 'Backups · ${Registration.id(item)}',
    maxWidth: 560,
    maxHeight: 580,
    builder:
        (ctx) => StatefulBuilder(
          builder: (ctx, update) {
            final sorted = [
              for (final id in order) all.firstWhere((s) => s.sectionId == id),
              ...all.where((s) => !order.contains(s.sectionId)),
            ];
            return Column(
              children: [
                const Text(
                  'Tap in preference order. Repairs protect locks and minimise other moves first. Unranked sections remain available.',
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final section in sorted)
                        Builder(
                          builder: (_) {
                            final id = section.sectionId;
                            final rank = order.indexOf(id);
                            final full = session.closed.contains(
                              '${item.courseCode} $id',
                            );
                            return ListTile(
                              leading:
                                  rank < 0
                                      ? const Icon(Icons.add_circle_outline)
                                      : CircleAvatar(
                                        radius: 15,
                                        child: Text('${rank + 1}'),
                                      ),
                              title: Text('$id${full ? " · Full" : ""}'),
                              subtitle: Text(
                                [
                                  TimeSlotInfo.compactSchedule(
                                    section.schedule,
                                  ),
                                  section.instructor,
                                ].where((s) => s.isNotEmpty).join(' · '),
                              ),
                              trailing:
                                  rank <= 0
                                      ? null
                                      : IconButton(
                                        tooltip: 'Move $id up',
                                        icon: const Icon(Icons.arrow_upward),
                                        onPressed:
                                            () => update(() {
                                              order.removeAt(rank);
                                              order.insert(rank - 1, id);
                                            }),
                                      ),
                              onTap:
                                  () => update(() {
                                    if (!order.remove(id)) order.add(id);
                                  }),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => update(order.clear),
                      child: const Text('Clear order'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, order),
                      child: const Text('Save backups'),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
  );
}

Future<void> reviewRegistration(BuildContext context, Registration session) {
  final groups = session.comparison;
  final swaps = session.swaps;
  final report = [
    session.week.name,
    '${session.locked.length} / ${session.active.length} selected',
    ...swaps,
    for (final e in groups.entries)
      if (e.value.isNotEmpty) '${e.key} · ${e.value.join(", ")}',
  ].join('\n');
  return AppDialog.adaptive<void>(
    context: context,
    title: 'Review selection',
    subtitle:
        'Compare your Selected marks with the starting plan. Verify these against ERP.',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (swaps.isNotEmpty) ...[
          Text(
            'Changed sections',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final swap in swaps) Text(swap),
          const Divider(),
        ],
        for (final e in groups.entries)
          if (e.value.isNotEmpty) ...[
            Text(
              '${e.key} · ${e.value.length}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            SelectableText(e.value.join('   ·   ')),
            const SizedBox(height: 12),
          ],
        TextButton.icon(
          onPressed: () => ToastService.copy(report, 'Copied selection review'),
          icon: const Icon(Icons.copy),
          label: const Text('Copy review'),
        ),
      ],
    ),
  );
}

/// An isolated copy. No editor commands, storage writes or companion updates.
class RegistrationPractice extends StatefulWidget {
  const RegistrationPractice({super.key, required this.source});
  final Registration source;
  @override
  State<RegistrationPractice> createState() => _PracticeState();
}

class _PracticeState extends State<RegistrationPractice> {
  late Registration trial = widget.source.practice();
  final random = Random();
  int repairs = 0;
  @override
  Widget build(BuildContext context) {
    final rows = trial.week.selectedSections;
    final pending =
        rows.where((s) => trial.status(Registration.id(s)) == 'open').toList();
    bool capped = false;
    final choices = trial.options(limited: () => capped = true);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Practice only. Try closing sections, selecting backups and recovering without changing your real week.',
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: rows.isEmpty ? 0 : trial.locked.length / rows.length,
        ),
        Text(
          '${trial.locked.length}/${rows.length} selected · $repairs ${repairs == 1 ? "repair" : "repairs"}',
        ),
        Wrap(
          children: [
            TextButton.icon(
              icon: const Icon(Icons.shuffle),
              label: const Text('Random closure'),
              onPressed:
                  pending.isEmpty || trial.blocked.isNotEmpty
                      ? null
                      : () => setState(() {
                        trial.mark(
                          Registration.id(
                            pending[random.nextInt(pending.length)],
                          ),
                          'full',
                        );
                      }),
            ),
            TextButton(
              onPressed:
                  () => setState(() {
                    trial = widget.source.practice();
                    repairs = 0;
                  }),
              child: const Text('Start over'),
            ),
          ],
        ),
        Expanded(
          child: ListView(
            children: [
              if (trial.locked.length == rows.length)
                const AppNotice(
                  'Practice complete. All sections selected.',
                  tone: NoticeTone.success,
                ),
              if (trial.blocked.isNotEmpty) ...[
                Text('Full · ${trial.blocked.join(", ")}'),
                if (capped)
                  const AppNotice(
                    'Search limit reached. More weeks may fit.',
                  ),
                if (choices.isEmpty)
                  AppNotice(
                    trial.explainFailure() ??
                        'No other week fits. Reopen a section or start over.',
                    tone: NoticeTone.warning,
                  ),
                for (final plan in choices.take(3))
                  ListTile(
                    title: Text(plan.changes.map((c) => c.summary).join('\n')),
                    subtitle: Text(
                      '${plan.collateralChanges.length} other ${plan.collateralChanges.length == 1 ? 'move' : 'moves'}',
                    ),
                    trailing: const Icon(Icons.arrow_forward),
                    onTap:
                        () => setState(() {
                          rows
                            ..clear()
                            ..addAll(plan.newSections);
                          repairs++;
                        }),
                  ),
              ],
              Center(
                child: WeekPrint(
                  sections: rows,
                  compareWith: widget.source.week.selectedSections,
                  dayLetters: true,
                ),
              ),
              for (final s in rows)
                Builder(
                  builder: (_) {
                    final id = Registration.id(s);
                    final state = trial.status(id);
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(id),
                      trailing:
                          state == 'open'
                              ? Wrap(
                                children: [
                                  IconButton(
                                    tooltip: 'Practise selecting $id',
                                    icon: const Icon(
                                      Icons.check_circle_outline,
                                    ),
                                    onPressed:
                                        () => setState(
                                          () => trial.mark(id, 'registered'),
                                        ),
                                  ),
                                  IconButton(
                                    tooltip: 'Practise closing $id',
                                    icon: const Icon(Icons.block),
                                    onPressed:
                                        () => setState(
                                          () => trial.mark(id, 'full'),
                                        ),
                                  ),
                                ],
                              )
                              : TextButton(
                                onPressed:
                                    () =>
                                        setState(() => trial.mark(id, 'open')),
                                child: Text(
                                  state == 'full' ? 'Reopen' : 'Unlock',
                                ),
                              ),
                    );
                  },
                ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Exit practice'),
        ),
      ],
      ),
    );
  }
}

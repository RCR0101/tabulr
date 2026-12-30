import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/registration.dart';
import '../services/ui/toast_service.dart';
import 'common/app_dialog.dart';
import '../utils/course_search.dart';
import 'common/app_search_field.dart';

typedef Backups = ({List<String> sections, List<String> courses});

/// Ranks what to take if [item] fills up: other sections, then other courses.
/// [shortlist] is offered before anything is searched for.
Future<Backups?> editFallbacks(
  BuildContext context,
  Registration session,
  SelectedSection item, {
  Set<String> shortlist = const {},
}) => AppDialog.panel<Backups>(
  context: context,
  title: 'Backups · ${Registration.id(item)}',
  maxWidth: 560,
  maxHeight: 640,
  builder: (_) => _BackupEditor(session, item, shortlist),
);

class _BackupEditor extends StatefulWidget {
  const _BackupEditor(this.session, this.item, this.shortlist);
  final Registration session;
  final SelectedSection item;
  final Set<String> shortlist;
  @override
  State<_BackupEditor> createState() => _BackupEditorState();
}

class _BackupEditorState extends State<_BackupEditor> {
  late final session = widget.session;
  late final item = widget.item;
  late final order = session.chain(item);
  late final all = session.backups(item);
  late final courses = [...?session.courseBackups[item.courseCode]];
  late final _byCode = {
    for (final c in session.week.availableCourses) c.courseCode: c,
  };
  final _fits = <String, HotSwap>{};
  String _query = '';

  HotSwap _fit(String code) =>
      _fits[code] ??= session.courseSwap(item.courseCode, code);

  /// Courses to offer: the shortlist, or what was searched for.
  List<String> get _offered {
    final taken = {
      for (final s in session.week.selectedSections) s.courseCode,
      ...courses,
    };
    final q = _query.trim();
    return [
      for (final c in session.week.availableCourses)
        if (c.sections.isNotEmpty &&
            !taken.contains(c.courseCode) &&
            (q.isEmpty
                ? widget.shortlist.contains(c.courseCode)
                : courseMatches(c.courseCode, c.courseTitle, q)))
          c.courseCode,
    ].take(8).toList();
  }

  Widget _tile(
    List<String> ranked,
    String id, {
    required String title,
    required String subtitle,
  }) {
    final rank = ranked.indexOf(id);
    return ListTile(
      key: ValueKey(id),
      leading:
          rank < 0
              ? const Icon(Icons.add_circle_outline)
              : CircleAvatar(radius: 15, child: Text('${rank + 1}')),
      title: Text(title),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing:
          rank <= 0
              ? null
              : IconButton(
                tooltip: 'Move $id up',
                icon: const Icon(Icons.arrow_upward),
                onPressed:
                    () => setState(() {
                      ranked.removeAt(rank);
                      ranked.insert(rank - 1, id);
                    }),
              ),
      onTap:
          () => setState(() {
            if (!ranked.remove(id)) ranked.add(id);
          }),
    );
  }

  Widget _course(String code) {
    final swap = _fit(code);
    return _tile(
      courses,
      code,
      title: [code, if (_byCode[code] case final c?) c.courseTitle].join(' · '),
      subtitle: swap.plan == null ? swap.why! : 'Fits · ${swap.detail}',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sorted = [
      // A backup can leave the timetable after it was chosen.
      for (final id in order) ...all.where((s) => s.sectionId == id),
      ...all.where((s) => !order.contains(s.sectionId)),
    ];
    final offered = _offered;
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Text(text, style: theme.textTheme.titleSmall),
    );
    return Column(
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Tap in the order you want them. If this section fills up, they are waiting in Registration, one tap each.',
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              heading('Other sections'),
              if (sorted.isEmpty)
                const ListTile(title: Text('This is the only section with a time.')),
              for (final section in sorted)
                _tile(
                  order,
                  section.sectionId,
                  title:
                      '${section.sectionId}${session.closed.contains('${item.courseCode} ${section.sectionId}') ? " · Full" : ""}',
                  subtitle: [
                    TimeSlotInfo.compactSchedule(section.schedule),
                    section.instructor,
                  ].where((s) => s.isNotEmpty).join(' · '),
                ),
              heading('Other courses, if no section is left'),
              for (final code in courses) _course(code),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                child: AppSearchField(
                  hint: 'Add a course by code or name',
                  dense: true,
                  onChanged: (q) => setState(() => _query = q),
                ),
              ),
              if (_query.trim().isEmpty && offered.isNotEmpty)
                heading('From your shortlist'),
              for (final code in offered) _course(code),
              if (_query.trim().isNotEmpty && offered.isEmpty)
                const ListTile(title: Text('No other course matches.')),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed:
                  () => setState(() {
                    order.clear();
                    courses.clear();
                  }),
              child: const Text('Clear order'),
            ),
            FilledButton(
              onPressed:
                  () => Navigator.pop(context, (
                    sections: order,
                    courses: courses,
                  )),
              child: const Text('Save backups'),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }
}

/// The student's own backups for each full section, in their order. Without
/// [onSwap] it only shows what would work.
class HotSwapList extends StatelessWidget {
  const HotSwapList(this.swaps, {super.key, this.onSwap});
  final Map<String, List<HotSwap>> swaps;
  final void Function(String id, HotSwap swap)? onSwap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: id, value: list) in swaps.entries)
          if (list.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 4),
              child: Text(
                'Your backups for $id',
                style: theme.textTheme.titleMedium,
              ),
            ),
            for (final (i, swap) in list.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    SizedBox(width: 24, child: Text('${i + 1}')),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(swap.label, style: theme.textTheme.titleSmall),
                          if (swap.detail.isNotEmpty)
                            Text(
                              swap.detail,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (swap.plan != null && onSwap != null) ...[
                      const SizedBox(width: 8),
                      if (swap == list.firstWhere((s) => s.plan != null))
                        FilledButton(
                          onPressed: () => onSwap!(id, swap),
                          child: Text(
                            'Swap',
                            semanticsLabel: 'Swap to ${swap.label}',
                          ),
                        )
                      else
                        OutlinedButton(
                          onPressed: () => onSwap!(id, swap),
                          child: Text(
                            'Swap',
                            semanticsLabel: 'Swap to ${swap.label}',
                          ),
                        ),
                    ],
                  ],
                ),
              ),
          ],
      ],
    );
  }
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

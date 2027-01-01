import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/week_options.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// A kind of class a chosen course has and this timetable doesn't: its lab, say.
typedef MissingPart = ({Course course, SectionType type});

String partName(SectionType type) => switch (type) {
  SectionType.L => 'lecture',
  SectionType.T => 'tutorial',
  SectionType.P => 'lab',
};

/// "2 labs and 1 tutorial".
String countParts(Iterable<MissingPart> parts) {
  final counts = [
    for (final type in SectionType.values)
      if (parts.where((p) => p.type == type).length case final n when n > 0)
        '$n ${partName(type)}${n == 1 ? '' : 's'}',
  ];
  return counts.length < 2
      ? counts.join()
      : '${counts.take(counts.length - 1).join(', ')} and ${counts.last}';
}

/// 8 AM ones last: few people want them.
List<Section> _choices(MissingPart part) {
  final all = [
    for (final s in part.course.sections)
      if (s.type == part.type && !s.isUnscheduled) s,
  ];
  bool early(Section s) => s.schedule.any((e) => e.hours.contains(1));
  return [
    for (final s in all) if (!early(s)) s,
    for (final s in all) if (early(s)) s,
  ];
}

/// One section for each of [parts] with no two at the same hour, or null when
/// there is no such set. The part with fewest choices goes first.
List<SelectedSection>? fillParts(
  List<SelectedSection> chosen,
  List<MissingPart> parts,
) {
  final order = [...parts]
    ..sort((a, b) => _choices(a).length.compareTo(_choices(b).length));
  List<SelectedSection>? from(int i, Set<(DayOfWeek, int)> taken) {
    if (i == order.length) return const [];
    for (final s in _choices(order[i])) {
      final slots = WeekShape.slotsOf(s);
      if (slots.any(taken.contains)) continue;
      if (from(i + 1, {...taken, ...slots}) case final rest?) {
        return [
          SelectedSection(
            courseCode: order[i].course.courseCode,
            sectionId: s.sectionId,
            section: s,
          ),
          ...rest,
        ];
      }
    }
    return null;
  }

  return from(0, {for (final s in chosen) ...WeekShape.slotsOf(s.section)});
}

/// Above a week that still needs a lab or tutorial. It stays until they are in:
/// a small triangle on each class was not enough.
class MissingPartsBar extends StatelessWidget {
  const MissingPartsBar({super.key, required this.parts, required this.onPick});

  final List<MissingPart> parts;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final color = AppDesign.warning(context);
    return Material(
      color: color.withValues(alpha: .1),
      borderRadius: AppDesign.cardBorderRadius(context),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 6, 4),
        child: Row(
          children: [
            Icon(Icons.playlist_add_rounded, size: 20, color: color),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Still to pick: ${countParts(parts)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
            FilledButton(onPressed: onPick, child: const Text('Pick')),
          ],
        ),
      ),
    );
  }
}

/// Every missing part with its sections, those that fit first. Returns what was
/// picked, or null.
Future<List<SelectedSection>?> pickMissingParts(
  BuildContext context, {
  required List<SelectedSection> chosen,
  required List<MissingPart> parts,
}) => AppDialog.open<List<SelectedSection>>(
  context: context,
  maxWidth: 560,
  builder: (_) => _PartPicker(chosen: chosen, parts: parts),
);

class _PartPicker extends StatefulWidget {
  const _PartPicker({required this.chosen, required this.parts});

  final List<SelectedSection> chosen;
  final List<MissingPart> parts;

  @override
  State<_PartPicker> createState() => _PartPickerState();
}

class _PartPickerState extends State<_PartPicker> {
  final _picked = <MissingPart, SelectedSection>{};

  /// What is at each hour, other than [part]'s own pick.
  Map<(DayOfWeek, int), String> _takenBut(MissingPart part) => {
    for (final s in [
      ...widget.chosen,
      for (final e in _picked.entries)
        if (e.key != part) e.value,
    ])
      for (final slot in WeekShape.slotsOf(s.section)) slot: '${s.courseCode} ${s.sectionId}',
  };

  Widget _part(MissingPart part) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final taken = _takenBut(part);
    String? clash(Section s) =>
        WeekShape.slotsOf(s).map((slot) => taken[slot]).nonNulls.firstOrNull;
    final sections = _choices(part);
    final fits = [for (final s in sections) if (clash(s) == null) s];
    final code = part.course.courseCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Text('$code ${partName(part.type)}', style: theme.textTheme.titleSmall),
        if (part.course.courseTitle != code)
          Text(
            part.course.courseTitle,
            style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        for (final s in [...fits, ...sections.where((s) => !fits.contains(s))])
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            enabled: clash(s) == null,
            value: _picked[part]?.sectionId == s.sectionId,
            onChanged: (on) => setState(() {
              _stuck = false;
              if (on == true) {
                _picked[part] = SelectedSection(courseCode: code, sectionId: s.sectionId, section: s);
              } else {
                _picked.remove(part);
              }
            }),
            title: Text(
              '${s.sectionId} · ${TimeSlotInfo.compactSchedule(s.schedule, longDays: true)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text([
              if (s.instructor.isNotEmpty) s.instructor,
              if (clash(s) case final other?) 'Clashes with $other',
            ].join(' · ')),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final left = [for (final p in widget.parts) if (!_picked.containsKey(p)) p];
    return AppDialogFrame(
      title: 'Pick the rest',
      subtitle: left.isEmpty ? 'All picked' : 'Still to pick: ${countParts(left)}',
      icon: Icons.playlist_add_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (left.isNotEmpty)
            AppDialogOption(
              icon: Icons.auto_awesome_outlined,
              title: 'Pick them for me',
              subtitle: 'The first set with no clashes. You can change any of it.',
              onTap: () {
                final filled = fillParts([...widget.chosen, ..._picked.values], left);
                setState(() {
                  for (final s in filled ?? const <SelectedSection>[]) {
                    _picked[left.firstWhere((p) =>
                        p.course.courseCode == s.courseCode && p.type == s.section.type)] = s;
                  }
                  _stuck = filled == null;
                });
              },
            ),
          if (_stuck)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'No set fits around the classes you have. Try Generate, which can move those too.',
                style: TextStyle(color: AppDesign.danger(context)),
              ),
            ),
          for (final part in widget.parts) _part(part),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: _picked.isEmpty ? 'Add' : 'Add ${_picked.length}',
          onTap: _picked.isEmpty ? null : () => Navigator.pop(context, _picked.values.toList()),
        ),
      ],
    );
  }

  bool _stuck = false;
}

import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/week_options.dart';
import '../services/ui/responsive_service.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/app_tappable.dart';
import 'timetable/course_palette.dart';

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

/// One kind of class at a time, each time once with its sections beside it: 19
/// labs at the same hour are one choice of time. Returns what was picked, or
/// null.
Future<List<SelectedSection>?> pickMissingParts(
  BuildContext context, {
  required List<SelectedSection> chosen,
  required List<MissingPart> parts,
}) {
  // The pop-up is above the page, where the student's own colours are not.
  final palette = CoursePalette.forSections(context, chosen);
  return AppDialog.open<List<SelectedSection>>(
    context: context,
    maxWidth: 860,
    builder: (_) => _PartPicker(chosen: chosen, parts: parts, palette: palette),
  );
}

class _PartPicker extends StatefulWidget {
  const _PartPicker({required this.chosen, required this.parts, required this.palette});

  final List<SelectedSection> chosen;
  final List<MissingPart> parts;
  final CoursePalette palette;

  @override
  State<_PartPicker> createState() => _PartPickerState();
}

class _PartPickerState extends State<_PartPicker> {
  final _picked = <MissingPart, SelectedSection>{};
  late final _rows = {for (final p in widget.parts) p: GlobalKey()};
  late MissingPart? _open = widget.parts.firstOrNull;
  bool _stuck = false;

  /// What is at each hour, other than [part]'s own pick.
  Map<(DayOfWeek, int), String> _takenBut(MissingPart part) => {
    for (final s in [
      ...widget.chosen,
      for (final e in _picked.entries)
        if (e.key != part) e.value,
    ])
      for (final slot in WeekShape.slotsOf(s.section)) slot: '${s.courseCode} ${s.sectionId}',
  };

  /// [part]'s sections by when they meet, in the order of the week.
  List<({List<Section> sections, String? clash})> _times(MissingPart part) {
    final taken = _takenBut(part);
    final groups = <String, List<Section>>{};
    int start(Section s) => WeekShape.slotsOf(s)
        .map((slot) => slot.$1.index * 20 + slot.$2)
        .reduce((a, b) => a < b ? a : b);
    final sections = _choices(part)..sort((a, b) => start(a).compareTo(start(b)));
    for (final s in sections) {
      (groups[TimeSlotInfo.compactSchedule(s.schedule)] ??= []).add(s);
    }
    return [
      for (final g in groups.values)
        (
          sections: g..sort((a, b) => _number(a).compareTo(_number(b))),
          clash: WeekShape.slotsOf(g.first).map((slot) => taken[slot]).nonNulls.firstOrNull,
        ),
    ];
  }

  /// P2 before P10.
  static int _number(Section s) =>
      int.tryParse(s.sectionId.replaceAll(RegExp(r'\D'), '')) ?? 0;

  void _pick(MissingPart part, Section s) {
    final first = !_picked.containsKey(part);
    setState(() {
      _stuck = false;
      if (_picked[part]?.sectionId == s.sectionId) {
        _picked.remove(part);
        return;
      }
      _picked[part] = SelectedSection(
        courseCode: part.course.courseCode,
        sectionId: s.sectionId,
        section: s,
      );
      // On to the next one, but not away from a second thought.
      if (first) {
        _open = widget.parts.where((p) => !_picked.containsKey(p)).firstOrNull ?? _open;
      }
    });
    if (first) _reveal();
  }

  /// On a phone the next class opens under the ones above it closing.
  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final row = _rows[_open]?.currentContext;
    if (!mounted || row == null || Scrollable.maybeOf(row) == null) return;
    Scrollable.ensureVisible(
      row,
      duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : AppDesign.motionStandard,
      curve: AppDesign.curveStandard,
    );
  });

  void _pickRest(List<MissingPart> left) {
    final filled = fillParts([...widget.chosen, ..._picked.values], left);
    setState(() {
      for (final s in filled ?? const <SelectedSection>[]) {
        _picked[left.firstWhere((p) =>
            p.course.courseCode == s.courseCode && p.type == s.section.type)] = s;
      }
      _stuck = filled == null;
    });
  }

  String _name(MissingPart part) => '${part.course.courseCode} ${partName(part.type)}';

  /// A class to pick and what was picked for it.
  Widget _row(MissingPart part, {required bool folds}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final pick = _picked[part];
    final open = _open == part;
    final none = pick == null && _times(part).every((t) => t.clash != null);
    final status = pick != null
        ? '${pick.sectionId} · ${TimeSlotInfo.compactSchedule(pick.section.schedule, longDays: true)}'
        : none
        ? 'Nothing fits'
        : 'Not picked';
    return Padding(
      key: _rows[part],
      padding: const EdgeInsets.only(bottom: 4),
      child: Semantics(
        button: true,
        selected: open,
        label: '${_name(part)}, $status',
        excludeSemantics: true,
        onTap: () => setState(() => _open = folds && open ? null : part),
        child: AppTappable(
          onTap: () => setState(() => _open = folds && open ? null : part),
          borderRadius: AppDesign.buttonBorderRadius(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: open ? scheme.onSurface.withValues(alpha: .09) : null,
              borderRadius: AppDesign.buttonBorderRadius(context),
            ),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    color: widget.palette.colorFor(part.course.courseCode),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name(part), style: theme.textTheme.titleSmall),
                      Text(
                        status,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: pick != null
                              ? scheme.onSurfaceVariant
                              : none
                              ? AppDesign.danger(context)
                              : AppDesign.warning(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (pick != null) Icon(Icons.check_rounded, size: 18, color: AppDesign.success(context)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(MissingPart part, Section s) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final on = _picked[part]?.sectionId == s.sectionId;
    final color = widget.palette.colorFor(part.course.courseCode);
    final room = roomOf(s.room);
    final who = s.instructor.isEmpty ? 'No instructor listed' : s.instructor;
    return Semantics(
      button: true,
      selected: on,
      label: [
        s.sectionId,
        TimeSlotInfo.compactSchedule(s.schedule, longDays: true),
        who,
        if (room.isNotEmpty) room,
      ].join(', '),
      excludeSemantics: true,
      onTap: () => _pick(part, s),
      child: AppTappable(
        onTap: () => _pick(part, s),
        behavior: HitTestBehavior.opaque,
        borderRadius: AppDesign.innerBorderRadius(context),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            color: on ? color.withValues(alpha: .2) : null,
            borderRadius: AppDesign.innerBorderRadius(context),
            border: Border.all(color: on ? color : Colors.transparent, width: 1.5),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              SizedBox(
                width: MediaQuery.textScalerOf(context).scale(34),
                child: Text(s.sectionId, style: theme.textTheme.titleSmall),
              ),
              Expanded(child: Text(who, style: theme.textTheme.bodyMedium)),
              if (room.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  room,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: on ? scheme.onSurface : scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _when(Section s, {bool faded = false}) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SizedBox(
      width: MediaQuery.textScalerOf(context).scale(112),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in s.schedule) ...[
              Text(
                [for (final d in e.days) getDayName(d, abbreviated: true)].join(' '),
                style: faded ? quiet : theme.textTheme.titleSmall,
              ),
              Text(TimeSlotInfo.getHourRangeName(e.hours), style: quiet),
            ],
          ],
        ),
      ),
    );
  }

  Widget _choicesFor(MissingPart part) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final times = _times(part);
    final line = Divider(height: 9, thickness: 1, color: AppDesign.dividerColor(context));
    return LayoutBuilder(
      builder: (context, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final t in times)
            if (t.clash == null) ...[
              line,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _when(t.sections.first),
                  Expanded(
                    child: _columns(
                      // Two to a line where there are many and their names are short.
                      box.maxWidth >= 480 * MediaQuery.textScalerOf(context).scale(1) &&
                              t.sections.length > 3 &&
                              t.sections.every((s) => s.instructor.length < 60)
                          ? 2
                          : 1,
                      [for (final s in t.sections) _section(part, s)],
                    ),
                  ),
                ],
              ),
            ],
          for (final t in times)
            if (t.clash case final other?) ...[
              line,
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _when(t.sections.first, faded: true),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Clashes with $other', style: quiet?.copyWith(color: AppDesign.danger(context))),
                          for (final s in t.sections)
                            Text(
                              [s.sectionId, s.instructor, roomOf(s.room)].where((t) => t.isNotEmpty).join(' · '),
                              style: quiet,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
        ],
      ),
    );
  }

  static Widget _columns(int n, List<Widget> items) => Column(
    children: [
      for (var i = 0; i < items.length; i += n)
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var j = i; j < i + n; j++)
              Expanded(child: j < items.length ? items[j] : const SizedBox()),
          ],
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = widget.parts;
    final left = [for (final p in parts) if (!_picked.containsKey(p)) p];
    final phone = ResponsiveService.isMobile(context);
    final open = _open;
    final stuck = _stuck
        ? Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'No set fits around the classes you have. Try Generate, which can move those too.',
              style: TextStyle(color: AppDesign.danger(context)),
            ),
          )
        : null;
    final body = phone
        ? SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stuck != null) stuck,
                for (final p in parts) ...[
                  _row(p, folds: true),
                  if (p == open)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 0, 0, 12),
                      child: _choicesFor(p),
                    ),
                ],
              ],
            ),
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 250,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(14, 0, 10, 14),
                  child: Column(children: [for (final p in parts) _row(p, folds: false)]),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  // Each class starts from its top.
                  key: ValueKey(open),
                  padding: const EdgeInsets.fromLTRB(12, 4, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (stuck != null) stuck,
                      if (open != null) ...[
                        Text(_name(open), style: theme.textTheme.titleMedium),
                        if (open.course.courseTitle != open.course.courseCode)
                          Text(
                            open.course.courseTitle,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        const SizedBox(height: 6),
                        _choicesFor(open),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
    final frame = AppDialogFrame.panel(
      title: 'Pick the rest',
      subtitle: '${_picked.length} of ${parts.length} picked',
      icon: Icons.playlist_add_rounded,
      content: Column(
        children: [
          Expanded(child: body),
          DecoratedBox(
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerLow,
              border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: phone ? 16 : 24, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: left.isEmpty
                          ? null
                          : TextButton.icon(
                              onPressed: () => _pickRest(left),
                              icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                              label: Text(_picked.isEmpty ? 'Pick them for me' : 'Pick the others for me'),
                            ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AppButton(
                    label: _picked.isEmpty ? 'Add' : 'Add ${_picked.length}',
                    onTap: _picked.isEmpty ? null : () => Navigator.pop(context, _picked.values.toList()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return phone
        ? FractionallySizedBox(heightFactor: .92, child: frame)
        : SizedBox(width: 860, height: 600, child: frame);
  }
}

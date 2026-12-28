import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../models/elective_pool.dart';
import '../../models/timetable.dart';
import '../../utils/branch_constants.dart';
import '../../utils/course_code.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_menu_choice.dart';
import '../common/app_search_field.dart';
import 'course_palette.dart';

typedef HourMatch = ({Course course, Section section});

enum _Group {
  all('All', 'All courses'),
  huel('HUEL', 'Humanities electives'),
  del('DEL', 'Discipline electives'),
  opel('OPEL', 'Open electives'),
  cdc('CDC', 'Compulsory courses');

  const _Group(this.label, this.description);
  final String label, description;

  bool includes(ElectivePools pools, String code) => switch (this) {
    _Group.all => true,
    _Group.cdc => pools.cdcs.contains(code),
    _Group.del => pools.contains(ElectivePool.discipline, code),
    _Group.huel => pools.contains(ElectivePool.humanities, code),
    _Group.opel => pools.contains(ElectivePool.open, code),
  };
}

class FreeHourPicker extends StatefulWidget {
  const FreeHourPicker({super.key, required this.day, required this.hour, required this.matches,
    required this.selections, required this.avoided, required this.branches, required this.loadPools,
    required this.onPick, required this.onPreference, this.onEvent});

  final DayOfWeek day;
  final int hour;
  final List<HourMatch> matches;
  final List<SelectedSection> selections;
  final bool avoided;
  final List<String> branches;
  final Future<ElectivePools> Function(List<String>) loadPools;
  final ValueChanged<HourMatch> onPick;
  final VoidCallback onPreference;
  final VoidCallback? onEvent;

  @override
  State<FreeHourPicker> createState() => _FreeHourPickerState();
}

class _FreeHourPickerState extends State<FreeHourPicker> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  _Group _group = _Group.all;
  ElectivePools _pools = ElectivePools.empty;
  late List<String> _branches = widget.branches;
  int _request = 0;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    if (_branches.isNotEmpty) _load(_branches);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load(List<String> branches) async {
    final token = ++_request;
    setState(() {
      _branches = branches;
      _group = _Group.all;
      _pools = ElectivePools.empty;
      _loading = true;
    });
    ElectivePools result;
    try {
      final pools = await widget.loadPools(branches);
      Set<String> codes(Set<String> values) => values.map(normalizeCourseCode).toSet();
      result = ElectivePools(cdcs: codes(pools.cdcs), dels: codes(pools.dels), huels: codes(pools.huels));
    } catch (_) {
      result = ElectivePools.empty;
    }
    if (!mounted || token != _request) return;
    setState(() { _pools = result; _loading = false; });
  }

  void _filter(_Group group) {
    setState(() => _group = group);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final time = TimeSlotInfo.getHourSlotName(widget.hour).replaceAll('-', '–');
    return Row(children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(getDayName(widget.day), style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
        Text(time, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.primary)),
      ])),
      IconButton.filledTonal(
        isSelected: widget.avoided,
        style: IconButton.styleFrom(
          backgroundColor: widget.avoided ? scheme.primary : scheme.secondaryContainer,
          foregroundColor: widget.avoided ? scheme.onPrimary : scheme.onSecondaryContainer,
        ),
        tooltip: widget.avoided ? 'Remove time preference' : 'Prefer this hour free',
        icon: const Icon(Icons.block_outlined, size: 20),
        selectedIcon: const Icon(Icons.block_rounded, size: 20),
        onPressed: widget.onPreference,
      ),
      if (widget.onEvent != null) IconButton.filledTonal(
        tooltip: 'Add weekly event', icon: const Icon(Icons.event_available_outlined, size: 20),
        onPressed: widget.onEvent,
      ),
      const CloseButton(),
    ]);
  }

  Widget _branchMenu(BuildContext context) {
    final theme = Theme.of(context);
    final radius = AppDesign.inputBorderRadius(context, dense: true);
    final choices = [
      if (widget.branches.length > 1) widget.branches,
      for (final code in branchCodeToName.keys) [code],
    ];
    return PopupMenuButton<List<String>>(
      tooltip: 'Filter by branch',
      position: PopupMenuPosition.under,
      clipBehavior: Clip.antiAlias,
      borderRadius: radius,
      onSelected: _load,
      itemBuilder: (_) => [
        for (final codes in choices) AppMenuChoice(
          value: codes, selected: codes.join() == _branches.join(),
          label: codes.length > 1 ? 'My branches · ${codes.join(" + ")}' :
              '${codes.first} · ${branchCodeToName[codes.first]}',
        ),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44, maxWidth: 124),
        decoration: BoxDecoration(borderRadius: radius, border: Border.all(color: theme.colorScheme.outlineVariant)),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: Text(_branches.isEmpty ? 'Branch' : _branches.join(' + '),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.labelLarge)),
          const Icon(Icons.expand_more_rounded, size: 18),
        ]),
      ),
    );
  }

  Widget _filters(BuildContext context, Map<_Group,int> counts) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (_loading) return const LinearProgressIndicator(minHeight: 2);
    if (_pools.isEmpty) {
      return _branches.isEmpty
          ? Text('Choose a branch to see HUEL, DEL, OPEL and CDC filters.',
              style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant))
          : Row(children: [
              const Expanded(child: Text('Branch filters unavailable')),
              TextButton(onPressed: () => _load(_branches), child: const Text('Retry')),
            ]);
    }
    return LayoutBuilder(builder: (_, box) {
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final stacked = box.maxWidth < 455 * scale;
      final width = (box.maxWidth - 8) / _Group.values.length;
      return Material(
        color: scheme.surfaceContainerHigh,
        borderRadius: AppDesign.buttonBorderRadius(context),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.all(4),
          child: Row(children: [
            for (final group in _Group.values) Semantics(
              selected: _group == group,
              child: Tooltip(message: group.description, child: Material(
                color: group == _group ? scheme.primary : Colors.transparent,
                borderRadius: AppDesign.innerBorderRadius(context),
                clipBehavior: Clip.antiAlias,
                child: InkWell(onTap: () => _filter(group), child: Container(
                  width: width.clamp(52 * scale, double.infinity),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Flex(
                    direction: stacked ? Axis.vertical : Axis.horizontal,
                    mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(group.label, style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700, color: _group == group ? scheme.onPrimary : scheme.onSurface)),
                      if (!stacked) const SizedBox(width: 6),
                      Text('${counts[group]}', style: theme.textTheme.labelSmall?.copyWith(
                        color: _group == group ? scheme.onPrimary : scheme.onSurfaceVariant)),
                    ],
                  ),
                )),
              )),
            ),
          ]),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final terms = _search.text.toUpperCase().split(RegExp(r'\s+')).where((term) => term.isNotEmpty).toList();
    final courses = <String, List<HourMatch>>{};
    for (final item in widget.matches) {
      final c = item.course, s = item.section;
      final key = normalizeCourseCode(c.courseCode);
      if (terms.isNotEmpty) {
        final fields = '$key ${c.courseTitle} ${s.sectionId} ${s.instructor} ${s.room}'.toUpperCase();
        if (!terms.every(fields.contains)) continue;
      }
      (courses[key] ??= []).add(item);
    }
    final counts = {for (final group in _Group.values)
      group: courses.keys.where((code) => group.includes(_pools, code)).length};
    final results = courses.entries.where((e) => _group.includes(_pools, e.key)).toList();
    final palette = CoursePalette.forSections(context, widget.selections);
    final spacing = MediaQuery.sizeOf(context).width < 600 ? 16.0 : 22.0;
    return SizedBox(height: 620, child: Padding(
      padding: EdgeInsets.fromLTRB(spacing, 14, spacing, 0),
      child: Column(children: [
        _header(context),
        const SizedBox(height: 14),
        Expanded(child: CustomScrollView(
          controller: _scroll,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(children: [
                Expanded(child: AppSearchField(controller: _search, dense: true,
                  hint: 'Course, section or instructor', onChanged: (_) => _filter(_group))),
                const SizedBox(width: 8),
                _branchMenu(context),
              ]),
            )),
            PinnedHeaderSliver(child: ColoredBox(color: Theme.of(context).colorScheme.surface,
              child: Padding(padding: const EdgeInsets.only(bottom: 10), child: _filters(context, counts)))),
            if (results.isEmpty) SliverToBoxAdapter(child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Column(children: [
                Icon(Icons.event_busy_outlined, size: 32, color: Theme.of(context).colorScheme.onSurfaceVariant),
                const SizedBox(height: 10),
                Text(widget.matches.isEmpty ? 'No clash-free sections this hour' : 'No matching sections'),
                if (_group != _Group.all || terms.isNotEmpty)
                  TextButton(onPressed: () { _search.clear(); _filter(_Group.all); }, child: const Text('Clear filters')),
              ]),
            )),
            SliverList.builder(itemCount: results.length, itemBuilder: (_, index) {
              final result = results[index];
              final labels = [if (!_pools.isEmpty && _group == _Group.all)
                for (final group in _Group.values.skip(1))
                  if (group.includes(_pools, result.key)) group.label];
              return _course(context, result.value, labels.join(' · '),
                  palette.previewColorFor(result.value.first.course.courseCode));
            }),
            const SliverToBoxAdapter(child: SizedBox(height: 12)),
          ],
        )),
      ]),
    ));
  }

  Widget _course(BuildContext context, List<HourMatch> items, String label, Color accent) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final course = items.first.course;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        borderRadius: AppDesign.cardBorderRadius(context),
        child: Column(children: [
          Padding(padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: Row(children: [
              Container(width: 5, height: 36, decoration: BoxDecoration(
                color: accent, borderRadius: AppDesign.pillBorderRadius)),
              const SizedBox(width: 10),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(course.courseCode, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                Text(course.courseTitle, style: theme.textTheme.bodyMedium),
              ])),
              if (label.isNotEmpty) Padding(padding: const EdgeInsets.only(left: 8),
                child: Text(label, style: theme.textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant))),
            ])),
          for (final (index, item) in items.indexed) ...[
            if (index != 0) Divider(height: 1, indent: 12, endIndent: 12, color: scheme.outlineVariant),
            _section(context, item),
          ],
        ]),
      ),
    );
  }

  Widget _section(BuildContext context, HourMatch item) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final section = item.section;
    final old = widget.selections.where((s) => s.courseCode == item.course.courseCode &&
        s.section.type == section.type).firstOrNull;
    final action = old == null ? 'Add ${section.sectionId}' : 'Swap ${old.sectionId} for ${section.sectionId}';
    final regular = section.schedule.every((e) => e.hours.length == 1 && e.hours.first == widget.hour);
    final schedule = TimeSlotInfo.compactSchedule(section.schedule, longDays: true);
    final who = [section.instructor, section.room].where((s) => s.trim().isNotEmpty).join(' · ');
    final days = section.days;
    return Semantics(button: true, label: '$action · $schedule', child: InkWell(
      onTap: () => widget.onPick(item),
      child: Padding(padding: const EdgeInsets.fromLTRB(14, 6, 10, 10),
        child: Row(children: [
          Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: BoxDecoration(color: scheme.surfaceContainerHigh,
              borderRadius: AppDesign.innerBorderRadius(context)),
            child: Text(section.sectionId, style: theme.textTheme.labelLarge)),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (who.isNotEmpty) Text(who, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
            if (regular) Tooltip(message: schedule, child: ExcludeSemantics(child: Wrap(
              spacing: 3, runSpacing: 3,
              children: [
                for (final d in DayOfWeek.values) Container(
                  margin: const EdgeInsets.only(top: 4), alignment: Alignment.center, width: 22, height: 20,
                  decoration: BoxDecoration(color: days.contains(d) ? scheme.primaryContainer : null,
                    borderRadius: AppDesign.innerBorderRadius(context)),
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(d.name,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: days.contains(d) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant))),
                ),
              ],
            ))) else Text(schedule, style: theme.textTheme.bodySmall),
          ])),
          Tooltip(message: action, child: Padding(padding: const EdgeInsets.all(8),
            child: Icon(old == null ? Icons.add_rounded : Icons.swap_horiz_rounded,
              color: scheme.primary, size: 21))),
        ]),
      ),
    ));
  }
}

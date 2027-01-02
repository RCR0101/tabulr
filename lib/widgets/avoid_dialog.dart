import 'package:flutter/material.dart';

import '../models/course.dart';
import '../services/ui/responsive_service.dart';
import '../utils/name_utils.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/app_search_field.dart';
import 'week_hours_picker.dart';

typedef Avoided = ({Set<String> instructors, Set<WeekHour> hours});

/// By course, then by name in small letters: the booklet writes one person in
/// several ways. [sections] are the ones they teach there.
typedef Teachers = Map<String, Map<String, ({String name, Set<String> sections})>>;

Teachers teachersOf(Iterable<(String code, Iterable<Section> sections)> courses) {
  final out = <String, Map<String, ({String name, Set<String> sections})>>{};
  for (final (code, sections) in courses) {
    for (final s in sections) {
      for (final name in s.instructor.split(',').map((n) => n.trim())) {
        if (name.isEmpty || isPlaceholderName(name)) continue;
        ((out[code] ??= {})[name.toLowerCase()] ??= (name: name, sections: {})).sections.add(s.sectionId);
      }
    }
  }
  return {
    for (final MapEntry(:key, :value) in out.entries)
      key: Map.fromEntries(value.entries.toList()..sort((a, b) => a.key.compareTo(b.key))),
  };
}

/// Instructors and hours to avoid, for the generator and for backups. Leave out
/// [people] or [hours] to ask only for the other. Null if closed.
Future<Avoided?> pickAvoided(
  BuildContext context, {
  required String title,
  required String subtitle,
  required IconData icon,
  Teachers? people,
  Iterable<String> instructors = const [],
  Set<WeekHour>? hours,
  Map<WeekHour, Color> busy = const {},
  String hoursNote = 'Turn off the hours to avoid.',
}) => AppDialog.open<Avoided>(
  context: context,
  maxWidth: 560,
  builder: (_) => _AvoidDialog(
    title: title,
    subtitle: subtitle,
    icon: icon,
    people: people,
    instructors: instructors,
    hours: hours,
    busy: busy,
    hoursNote: hoursNote,
  ),
);

class _AvoidDialog extends StatefulWidget {
  const _AvoidDialog({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.people,
    required this.instructors,
    required this.hours,
    required this.busy,
    required this.hoursNote,
  });

  final String title, subtitle, hoursNote;
  final IconData icon;
  final Teachers? people;
  final Iterable<String> instructors;
  final Set<WeekHour>? hours;
  final Map<WeekHour, Color> busy;

  @override
  State<_AvoidDialog> createState() => _AvoidDialogState();
}

class _AvoidDialogState extends State<_AvoidDialog> {
  /// As written in the booklet, by the same in small letters.
  late final _names = {for (final n in widget.instructors) n.toLowerCase(): n};
  late var _closed = {...?widget.hours};
  late bool _times = widget.people == null;
  String _query = '';

  Widget _chips(Iterable<(String key, String name, String sections)> people) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (key, name, sections) in people)
        FilterChip(
          label: Text.rich(
            TextSpan(
              text: titleCaseName(name),
              children: [
                TextSpan(
                  text: '  $sections',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          selected: _names.containsKey(key),
          onSelected: (on) => setState(() => on ? _names[key] = name : _names.remove(key)),
        ),
    ],
  );

  List<Widget> _hours() => [
    Text(widget.hoursNote),
    const SizedBox(height: 10),
    WeekHoursPicker(
      touch: !ResponsiveService.isDesktop(context),
      closed: _closed,
      busy: widget.busy,
      onChanged: (closed) => setState(() => _closed = closed),
    ),
    if (_closed.isNotEmpty)
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _closed = {}),
          child: const Text('Turn all on'),
        ),
      ),
  ];

  List<Widget> _instructors() {
    final theme = Theme.of(context);
    final courses = widget.people!;
    final q = _query.trim().toLowerCase();
    // One chip for someone who teaches two of the courses.
    final found = <String, (String, String)>{};
    if (q.isNotEmpty) {
      for (final MapEntry(key: code, value: people) in courses.entries) {
        for (final MapEntry(:key, value: p) in people.entries) {
          if (!key.contains(q)) continue;
          final here = '$code ${p.sections.join(' ')}';
          final before = found[key];
          found[key] = (p.name, before == null ? here : '${before.$2}, $here');
        }
      }
    }
    return [
      if (_names.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final MapEntry(:key, value: name) in _names.entries)
              InputChip(
                label: Text(titleCaseName(name)),
                onDeleted: () => setState(() => _names.remove(key)),
                deleteButtonTooltipMessage: 'Stop avoiding ${titleCaseName(name)}',
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      if (courses.isEmpty)
        const Text('Your courses have no instructors listed yet.')
      else
        AppSearchField(
          hint: 'Instructor name',
          dense: true,
          onChanged: (q) => setState(() => _query = q),
        ),
      const SizedBox(height: 8),
      if (q.isNotEmpty)
        found.isEmpty
            ? const Text('Nobody by that name teaches your courses.')
            : _chips([for (final MapEntry(:key, :value) in found.entries) (key, value.$1, value.$2)])
      else
        for (final MapEntry(key: code, value: people) in courses.entries)
          ExpansionTile(
            key: PageStorageKey(code),
            initiallyExpanded: courses.length == 1,
            shape: const Border(),
            tilePadding: EdgeInsets.zero,
            childrenPadding: const EdgeInsets.only(bottom: 12),
            expandedAlignment: Alignment.centerLeft,
            dense: true,
            title: Text(code, style: theme.textTheme.titleSmall),
            subtitle: Text(
              '${people.length} ${people.length == 1 ? 'instructor' : 'instructors'}'
              '${switch (people.keys.where(_names.containsKey).length) {
                0 => '',
                final n => ' · $n avoided',
              }}',
            ),
            children: [
              _chips([
                for (final MapEntry(:key, value: p) in people.entries) (key, p.name, p.sections.join(' ')),
              ]),
            ],
          ),
    ];
  }

  @override
  Widget build(BuildContext context) => AppDialogFrame(
    title: widget.title,
    subtitle: widget.subtitle,
    icon: widget.icon,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.people != null && widget.hours != null) ...[
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(value: false, label: Text(_names.isEmpty ? 'Instructors' : 'Instructors · ${_names.length}')),
              ButtonSegment(value: true, label: Text(_closed.isEmpty ? 'Times' : 'Times · ${_closed.length}')),
            ],
            selected: {_times},
            onSelectionChanged: (s) => setState(() {
              _times = s.single;
              _query = '';
            }),
          ),
          const SizedBox(height: 14),
        ],
        ..._times ? _hours() : _instructors(),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => Navigator.pop(context),
      ),
      AppButton(
        label: 'Save',
        onTap: () => Navigator.pop(context, (instructors: _names.values.toSet(), hours: _closed)),
      ),
    ],
  );
}

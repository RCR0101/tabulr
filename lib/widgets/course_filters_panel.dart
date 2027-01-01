import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/elective_pool.dart';
import '../services/data/config_service.dart';
import '../utils/course_filters.dart';
import '../utils/course_utils.dart' show wholeOrDecimal;
import '../utils/datetime_utils.dart';
import 'week_hours_picker.dart';

/// Every filter of the course browser, in the place of its list. Each change
/// counts at once; the button at the foot says how many courses are left.
class CourseFiltersPanel extends StatelessWidget {
  const CourseFiltersPanel({
    super.key,
    required this.filters,
    required this.onChanged,
    required this.count,
    required this.onDone,
    required this.amounts,
    required this.amountLabel,
    required this.hasBranch,
    this.onAddBranch,
    this.busy = const {},
    this.touch = false,
  });

  final CourseFilters filters;
  final ValueChanged<CourseFilters> onChanged;

  /// Courses that match.
  final int count;
  final VoidCallback onDone;

  /// The units there are to choose from, and what they are called.
  final List<double> amounts;
  final String amountLabel;

  /// Which electives a course counts as depends on the degree.
  final bool hasBranch;
  final VoidCallback? onAddBranch;
  final Map<(DayOfWeek, int), Color> busy;
  final bool touch;

  static Set<(DayOfWeek, int)> _hours(bool Function(int hour) test, [List<DayOfWeek> days = DayOfWeek.values]) => {
    for (final day in days)
      for (var h = 1; h <= 12; h++)
        if (test(h)) (day, h),
  };

  /// Hours turned off in one tap. The two halves of a day replace each other,
  /// but leave hours turned off one by one.
  static final _shortcuts = <(String, Set<(DayOfWeek, int)>, Set<(DayOfWeek, int)>)>[
    ('No 8 AM', _hours((h) => h == 1), const {}),
    ('No Saturday', _hours((_) => true, [DayOfWeek.S]), const {}),
    ('Mornings only', _hours((h) => h > 4), _hours((h) => h <= 4)),
    ('Afternoons only', _hours((h) => h <= 4), _hours((h) => h > 4)),
  ];

  /// What [closed] is called where there is a word for it.
  static String describe(Set<(DayOfWeek, int)> closed) {
    for (final (name, hours, _) in _shortcuts) {
      if (closed.length == hours.length && closed.containsAll(hours)) return name;
    }
    return '${closed.length} ${closed.length == 1 ? 'hour' : 'hours'} off';
  }

  Future<void> _pickDate(BuildContext context, {required bool midSem}) async {
    final config = ConfigService();
    final first = midSem ? config.midsemStart : config.endsemStart;
    final last = midSem ? config.midsemEnd : config.endsemEnd;
    final current = midSem ? filters.midSemDate : filters.endSemDate;
    final date = await showDatePicker(
      context: context,
      helpText: midSem ? 'Midsem date' : 'Compre date',
      // One picked before the dates were moved can fall outside them, which
      // showDatePicker refuses.
      initialDate: current != null && !current.isBefore(first) && !current.isAfter(last) ? current : first,
      firstDate: first,
      lastDate: last,
    );
    if (date == null || !context.mounted) return;
    onChanged(midSem
        ? filters.copyWith(midSemDate: () => date)
        : filters.copyWith(endSemDate: () => date));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = TextStyle(fontSize: 12, color: theme.colorScheme.onSurfaceVariant);
    final closed = filters.closedHours;

    Widget heading(String text, {Widget? trailing}) => Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
    Widget chips(List<Widget> children) => Wrap(spacing: 6, runSpacing: 6, children: children);
    Widget chip(String label, bool on, ValueChanged<bool>? onSelected) => FilterChip(
      label: Text(label),
      labelPadding: const EdgeInsets.symmetric(horizontal: 3),
      showCheckmark: false,
      disabledColor: theme.colorScheme.onSurface.withValues(alpha: .05),
      visualDensity: touch ? null : VisualDensity.compact,
      selected: on,
      onSelected: onSelected,
    );
    Set<T> flip<T>(Set<T> from, T value) => from.contains(value) ? from.difference({value}) : {...from, value};
    Widget examDate(String label, DateTime? date, {required bool midSem}) => InputChip(
      label: Text(date == null ? label : '$label ${formatDayMonth(date)}'),
      selected: date != null,
      showCheckmark: false,
      avatar: date == null ? const Icon(Icons.calendar_today_outlined, size: 15) : null,
      onPressed: () => _pickDate(context, midSem: midSem),
      onDeleted: date == null
          ? null
          : () => onChanged(midSem
              ? filters.copyWith(midSemDate: () => null)
              : filters.copyWith(endSemDate: () => null)),
      deleteButtonTooltipMessage: 'Any $label date',
    );
    Widget option(String title, String? detail, bool value, ValueChanged<bool> onChanged) => SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
      subtitle: detail == null ? null : Text(detail, style: quiet),
      value: value,
      onChanged: onChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                option('Fits my week', 'No clash in class hours or exams', filters.fitsWeek,
                    (v) => onChanged(filters.copyWith(fitsWeek: v))),
                heading(
                  'Hours that work',
                  trailing: TextButton(
                    onPressed: () => onChanged(filters.copyWith(
                      closedHours: closed.isEmpty ? _hours((_) => true) : const {},
                    )),
                    child: Text(closed.isEmpty ? 'Turn all off' : 'Turn all on'),
                  ),
                ),
                WeekHoursPicker(
                  closed: closed,
                  busy: busy,
                  touch: touch,
                  onChanged: (next) => onChanged(filters.copyWith(closedHours: next)),
                ),
                const SizedBox(height: 8),
                chips([
                  for (final (name, hours, instead) in _shortcuts)
                    chip(name, closed.containsAll(hours), (on) => onChanged(filters.copyWith(
                      closedHours: on
                          ? (closed.containsAll(instead) ? closed.difference(instead) : closed).union(hours)
                          : closed.difference(hours),
                    ))),
                ]),
                heading('Type'),
                chips([
                  for (final pool in ElectivePool.values)
                    chip('${pool.short} · ${pool.label}', filters.electivePools.contains(pool),
                        hasBranch
                            ? (_) => onChanged(filters.copyWith(electivePools: flip(filters.electivePools, pool)))
                            : null),
                ]),
                if (!hasBranch)
                  Row(
                    children: [
                      Expanded(child: Text(onAddBranch == null ? 'Sign in and add your branch to use these' : 'Depends on your branch', style: quiet)),
                      if (onAddBranch case final add?)
                        TextButton(onPressed: add, child: const Text('Add it in Profile')),
                    ],
                  ),
                if (amounts.length > 1) ...[
                  heading(amountLabel),
                  chips([
                    for (final amount in amounts)
                      chip('${wholeOrDecimal(amount)}', filters.units.contains(amount),
                          (_) => onChanged(filters.copyWith(units: flip(filters.units, amount)))),
                  ]),
                ],
                heading('Exam on'),
                chips([
                  examDate('Midsem', filters.midSemDate, midSem: true),
                  examDate('Compre', filters.endSemDate, midSem: false),
                ]),
                const SizedBox(height: 8),
                option('Show courses with no sections', null, filters.includeSectionless,
                    (v) => onChanged(filters.copyWith(includeSectionless: v))),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
          child: Row(
            spacing: 8,
            children: [
              if (filters.count > 0)
                TextButton(
                  onPressed: () => onChanged(const CourseFilters()),
                  child: const Text('Clear'),
                ),
              Expanded(
                child: FilledButton(
                  onPressed: onDone,
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
                  child: Text(switch (count) {
                    0 => 'No courses match',
                    1 => 'Show 1 course',
                    _ => 'Show $count courses',
                  }),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

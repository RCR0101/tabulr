import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../utils/datetime_utils.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// Picks a day and some of its hours. Hours in [taken] are already on the list.
class SlotPickerDialog extends StatefulWidget {
  const SlotPickerDialog({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    this.taken = const {},
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Map<DayOfWeek, Set<int>> taken;

  @override
  State<SlotPickerDialog> createState() => _SlotPickerDialogState();
}

class _SlotPickerDialogState extends State<SlotPickerDialog> {
  static const _hourCount = 10;

  DayOfWeek _day = DayOfWeek.values.first;
  final Set<int> _hours = {};

  Set<int> get _taken => widget.taken[_day] ?? const {};

  @override
  Widget build(BuildContext context) {
    final label = Theme.of(context).textTheme.titleSmall;
    final free = [
      for (var h = 1; h <= _hourCount; h++)
        if (!_taken.contains(h)) h,
    ];
    final all = free.isNotEmpty && _hours.containsAll(free);
    return AppDialogFrame(
      title: widget.title,
      subtitle: widget.subtitle,
      icon: widget.icon,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Day', style: label),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final day in DayOfWeek.values)
                ChoiceChip(
                  label: Text(getDayName(day)),
                  selected: _day == day,
                  showCheckmark: false,
                  onSelected:
                      (_) => setState(() {
                        _day = day;
                        _hours.removeWhere(_taken.contains);
                      }),
                ),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(child: Text('Classes starting at', style: label)),
              if (free.isNotEmpty)
                TextButton(
                  onPressed:
                      () => setState(
                        () => all ? _hours.clear() : _hours.addAll(free),
                      ),
                  child: Text(all ? 'Clear' : 'Whole day'),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var hour = 1; hour <= _hourCount; hour++)
                FilterChip(
                  label: Text(_start(hour)),
                  tooltip: _taken.contains(hour) ? 'Already on your list' : null,
                  selected: _hours.contains(hour) || _taken.contains(hour),
                  showCheckmark: false,
                  onSelected:
                      _taken.contains(hour)
                          ? null
                          : (on) => setState(
                            () => on ? _hours.add(hour) : _hours.remove(hour),
                          ),
                ),
            ],
          ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: 'Add',
          onTap:
              _hours.isEmpty
                  ? null
                  : () => Navigator.pop(context, (
                    day: _day,
                    hours: _hours.toList()..sort(),
                  )),
        ),
      ],
    );
  }

  /// Slot 1 is 8 am.
  static String _start(int slot) {
    final hour = slot + 7;
    return '${hour > 12 ? hour - 12 : hour} ${hour < 12 ? 'am' : 'pm'}';
  }
}

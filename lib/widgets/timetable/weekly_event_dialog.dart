import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/calendar_event.dart';
import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';

/// Calendar events reserve whole hours. The final selected slot is inclusive.
class FreeSlotRange {
  const FreeSlotRange(this.first, this.last);
  final int first;
  final int last;

  int get duration => last - first + 1;
  TimeOfDay get start => _hourToTimeOfDay(first);
  TimeOfDay get end => _hourToTimeOfDay(last + 1);
  String get label =>
      '${CalendarEvent.formatTime(start)} – ${CalendarEvent.formatTime(end)}';

  static TimeOfDay _hourToTimeOfDay(int hour) {
    final time = ScheduleConstants.hourToTime[hour];
    if (time != null) return TimeOfDay(hour: time[0], minute: time[1]);
    return TimeOfDay(hour: 7 + hour, minute: 0);
  }
}

Future<String?> showWeeklyEventDialog(
  BuildContext context, {
  required String dayLabel,
  required FreeSlotRange range,
  String title = 'Add event',
}) {
  final timeRange = range.label;

  final form = GlobalKey<FormState>();
  final navigator = Navigator.of(context);
  var input = '';
  void submit() {
    if (form.currentState?.validate() == true) {
      navigator.pop(input);
    }
  }

  return AppDialog.adaptive<String>(
    context: context,
    title: title,
    icon: Icons.calendar_month,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.primaryContainer.withValues(alpha: 0.3),
            borderRadius: AppDesign.cardBorderRadius(context),
          ),
          child: Row(
            children: [
              Icon(
                Icons.schedule,
                size: 16,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: DefaultTextStyle.merge(
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  child: Wrap(
                    spacing: 6,
                    children: [Text(dayLabel), Text(timeRange)],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Form(
          key: form,
          child: TextFormField(
            validator: (_) => input.isEmpty ? 'Enter an event title.' : null,
            onChanged: (value) => input = value.trim(),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            autofocus: true,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Event title',
              hint: 'Study session',
            ),
            onFieldSubmitted: (_) => submit(),
          ),
        ),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => navigator.pop(),
      ),
      AppButton(
        label: 'Add to Calendar',
        icon: Icons.calendar_month,
        onTap: submit,
      ),
    ],
  );
}

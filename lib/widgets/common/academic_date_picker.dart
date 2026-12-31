import 'package:flutter/material.dart';

/// Keeps the selected day and month readable beside the native picker buttons
/// on narrow phones, preserving the user's text scaling and input modes.
Widget academicDatePicker(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
  final compact = MediaQuery.sizeOf(context).width < 400 * scale;
  final picker = theme.datePickerTheme;
  return DatePickerTheme(
    data: picker.copyWith(
      headerHeadlineStyle: compact ? theme.textTheme.titleMedium : null,
      toggleButtonTextStyle:
          compact
              ? theme.textTheme.labelSmall?.copyWith(
                fontSize: 10,
                letterSpacing: -.2,
              )
              : null,
      // The default Tabulr highlight otherwise paints today's number in
      // primary over a primary circle when today is also the selected day.
      todayForegroundColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) {
          return theme.colorScheme.onPrimary;
        }
        return picker.todayForegroundColor?.resolve(states);
      }),
    ),
    child: child!,
  );
}

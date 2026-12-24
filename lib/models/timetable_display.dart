/// Row height of the timetable grid. Columns always divide the available width.
enum TimetableSize {
  compact,
  medium,
  large,
  extraLarge,

  /// Row height comes from the viewport so every hour is visible.
  fit,
}

enum TimetableLayout {
  horizontal, // Days on Y-axis, hours on X-axis
  vertical, // Hours on Y-axis, days on X-axis (default)
  agenda, // Chronological list grouped by day — the mobile-friendly view
  day, // One day at a time, opening on today — phones only
}

extension TimetableSizeLabel on TimetableSize {
  String get label => switch (this) {
    TimetableSize.compact => 'Compact',
    TimetableSize.medium => 'Medium',
    TimetableSize.large => 'Large',
    TimetableSize.extraLarge => 'Extra Large',
    TimetableSize.fit => 'Fit to screen',
  };

  /// Fixed row height in logical pixels. [TimetableSize.fit] has none — it is
  /// measured against the viewport instead — so callers must handle null.
  double? get fixedRowHeight => switch (this) {
    TimetableSize.compact => 64.0,
    TimetableSize.medium => 84.0,
    TimetableSize.large => 106.0,
    TimetableSize.extraLarge => 132.0,
    TimetableSize.fit => null,
  };
}

extension TimetableLayoutLabel on TimetableLayout {
  String get label => switch (this) {
    TimetableLayout.vertical => 'Week',
    TimetableLayout.horizontal => 'Day rows',
    TimetableLayout.agenda => 'Agenda',
    TimetableLayout.day => 'Day',
  };
}

import 'package:flutter/material.dart';

import '../services/data/course_data_service.dart';
import '../utils/datetime_utils.dart';

/// Which booklet the courses on screen came from, on one line. Nothing until
/// that is known.
class TimetableSourceLine extends StatelessWidget {
  const TimetableSourceLine({super.key, required this.source});

  final TimetableSource? source;

  @override
  Widget build(BuildContext context) {
    final source = this.source;
    if (source == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final day = formatDayMonth(source.uploadedAt.toLocal());
    final file = source.file;
    return Tooltip(
      message:
          '${file ?? 'Timetable'}, uploaded ${formatDayMonthYear(source.uploadedAt.toLocal())}',
      excludeFromSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The name gives way first: a cut-off date says nothing.
          if (file != null)
            Flexible(
              child: Text(file, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          Text(file == null ? 'Uploaded $day' : ' · $day', style: style, maxLines: 1),
        ],
      ),
    );
  }
}

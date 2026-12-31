import '../common/hover_nudge.dart';
import '../../services/data/student_features.dart';
import '../common/app_action_row.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/acad_resource_type.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import 'drive_style.dart';

/// One of your exams coming up, opening the course's past papers.
class ExamPapersRow extends StatelessWidget {
  const ExamPapersRow({
    super.key,
    required this.code,
    required this.exam,
    required this.date,
    required this.today,
    required this.papers,
    required this.onOpen,
    required this.onSave,
  });

  final String code;
  final String exam;
  final DateTime date;
  final DateTime today;

  /// "21 past papers · 2016–2024", or null for none.
  final String? papers;
  final VoidCallback onOpen;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final radius = AppDesign.cardBorderRadius(context);
    final hue = driveTypeColor(AcadResourceType.pyq, context);
    final days =
        DateTime.utc(date.year, date.month, date.day)
            .difference(DateTime.utc(today.year, today.month, today.day))
            .inDays;
    final when = switch (days) {
      0 => 'today',
      1 => 'tomorrow',
      _ => 'in $days days',
    };
    return Material(
      color: AppDesign.cardColor(context),
      borderRadius: radius,
      child: AppActionRow(
        borderRadius: radius,
        onTap: onOpen,
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        child: Row(
          children: [
            Icon(Icons.event_note_rounded, color: hue, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$code · ${acadExamLabel(exam)} $when',
                    style: text.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${_shortDate(date)} · ${papers ?? 'No past papers yet'}',
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (kIsWeb && StudentFeature.zip.enabled && papers != null)
              IconButton(
                onPressed: onSave,
                icon: const Icon(Icons.download_rounded, size: 20),
                tooltip: 'Save the ${acadExamLabel(exam)} papers for offline',
              ),
            Text(
              'See papers',
              style: text.labelLarge?.copyWith(
                color: hue,
                fontWeight: FontWeight.w700,
              ),
            ),
            HoverNudge(child: Icon(Icons.chevron_right_rounded, color: hue)),
          ],
        ),
      ),
    );
  }
}

/// "Fri 12 Dec".
String _shortDate(DateTime d) =>
    '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][d.weekday - 1]} '
    '${d.day} ${monthAbbrev(d.month)}';

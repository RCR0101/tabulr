import 'common/hover_nudge.dart';
import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import 'common/app_tappable.dart';
import 'common/tabulr_mark.dart';

/// Banner listing the clashes in the current timetable, collapsed to one line
/// by default.
class ClashWarningsWidget extends StatelessWidget {
  final List<ClashWarning> warnings;

  /// Height cap for the detail list; past this it scrolls rather than pushing
  /// the timetable grid off screen.
  static const double _maxListHeight = 180;

  const ClashWarningsWidget({
    super.key,
    required this.warnings,
    this.onShow,
  });

  /// Goes to the clash that was pressed.
  final ValueChanged<ClashWarning>? onShow;

  static bool _isExam(ClashType type) =>
      type == ClashType.midSemExam ||
      type == ClashType.endSemExam ||
      type == ClashType.classAndExam;

  static bool _isClass(ClashType type) =>
      type == ClashType.regularClass || type == ClashType.classAndExam;

  static String _count(int n, String noun) => '$n $noun${n == 1 ? '' : 'es'}';

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) return const SizedBox.shrink();

    final examCount = warnings.where((w) => _isExam(w.type)).length;
    final classCount = warnings.where((w) => _isClass(w.type)).length;
    final hasError = warnings.any((w) => w.severity == ClashSeverity.error);
    final accent =
        hasError ? AppDesign.danger(context) : AppDesign.warning(context);

    // Exams first: moving a section can't fix those.
    final ordered = [
      ...warnings.where((w) => _isExam(w.type)),
      ...warnings.where((w) => !_isExam(w.type)),
    ];

    final String summary;
    if (examCount > 0 && classCount > 0) {
      summary = 'This timetable has ${_count(examCount, 'exam clash')} '
          'and ${_count(classCount, 'class clash')}';
    } else if (examCount > 0) {
      summary = 'This timetable has ${_count(examCount, 'exam clash')}';
    } else {
      summary = 'This timetable has ${_count(classCount, 'class clash')}';
    }

    return ExpansionTile(
      // The default shapes draw dividers and square corners inside the rounded
      // card.
      shape: const Border(),
      collapsedShape: const Border(),
      backgroundColor: Colors.transparent,
      collapsedBackgroundColor: Colors.transparent,
      tilePadding: const EdgeInsets.symmetric(horizontal: 16),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      iconColor: accent,
      collapsedIconColor: accent,
      leading: classCount > 0
          ? const ClashMark()
          : Icon(hasError ? Icons.error : Icons.warning_amber_rounded,
              color: accent, size: 20),
      title: Text(
        summary,
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          color: accent,
        ),
      ),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: _maxListHeight),
          child: ListView.builder(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            itemCount: ordered.length,
            itemBuilder: (context, index) {
              final warning = ordered[index];
              final isClass = _isClass(warning.type);
              final row = Padding(
                padding: EdgeInsets.symmetric(vertical: onShow == null ? 5 : 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      isClass ? Icons.schedule_rounded : Icons.event_note_outlined,
                      size: 18,
                      color: warning.severity == ClashSeverity.error
                          ? AppDesign.danger(context)
                          : AppDesign.warning(context),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        // A class clash names its sections itself.
                        isClass
                            ? warning.message
                            : '${warning.message}: ${warning.conflictingCourses.join(', ')}',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                    if (onShow != null)
                      HoverNudge(child: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      )),
                  ],
                ),
              );
              return onShow == null
                  ? row
                  : Semantics(
                    button: true,
                    child: AppTappable(
                      onTap: () {
                        // A phone on its side needs the room to show it.
                        if (ResponsiveService.isShort(context)) {
                          ExpansibleController.of(context).collapse();
                        }
                        onShow!(warning);
                      },
                      borderRadius: AppDesign.chipBorderRadius(context),
                      child: row,
                    ),
                  );
            },
          ),
        ),
      ],
    );
  }
}

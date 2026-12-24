import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable_reconciliation.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

/// Tells the student what a course-data upload changed in their timetable: a
/// toast, with the full diff behind "Show details". When a course was taken off,
/// the details open by themselves.
class TimetableChangesNotice {
  const TimetableChangesNotice._();

  /// Pops a toast if [reconciliation] has anything to report. Safe to call with
  /// null or an empty report — it simply does nothing.
  static void notify(
    BuildContext context,
    TimetableReconciliation? reconciliation,
  ) {
    if (reconciliation == null || !reconciliation.hasChanges) return;

    if (reconciliation.droppedCourses.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) _show(context, reconciliation);
      });
      return;
    }

    final updated = reconciliation.updatedCount;
    final removed = reconciliation.removedCount;
    final String message;
    if (updated > 0 && removed > 0) {
      message = 'Course data was updated: ${_sections(updated)} changed and '
          '${_sections(removed)} no longer offered.';
    } else if (removed > 0) {
      message = '${_sections(removed)} in your timetable '
          '${removed == 1 ? 'is' : 'are'} no longer offered.';
    } else {
      message = 'Course data was updated: ${_sections(updated)} in your '
          'timetable changed.';
    }

    ToastService.showWarning(
      message,
      actionLabel: 'Show details',
      onAction: () => _show(context, reconciliation),
    );
  }

  static String _sections(int n) => n == 1 ? '1 section' : '$n sections';

  static void _show(
    BuildContext context,
    TimetableReconciliation reconciliation,
  ) {
    final dropped = reconciliation.droppedCourses.length;
    AppDialog.adaptive(
      context: context,
      title: switch (dropped) {
        0 => 'What changed',
        1 => '1 course removed',
        _ => '$dropped courses removed',
      },
      subtitle: dropped == 0
          ? 'Your sections were kept. Details were updated for you.'
          : 'Not offered this semester, so taken off your timetable.',
      icon: Icons.sync_rounded,
      content: _ChangesList(reconciliation: reconciliation),
      actions: [
        AppButton(
          label: 'Got it',
          onTap: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}

class _ChangesList extends StatelessWidget {
  const _ChangesList({required this.reconciliation});

  final TimetableReconciliation reconciliation;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final change in reconciliation.changes)
          _ChangeCard(change: change),
      ],
    );
  }
}

class _ChangeCard extends StatelessWidget {
  const _ChangeCard({required this.change});

  final SectionChange change;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      padding: const EdgeInsets.all(AppDesign.spacingSm + 2),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: AppDesign.innerBorderRadius(context),
        border: Border.all(
          color: (change.isRemoved ? scheme.error : scheme.outline)
              .withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${change.courseCode} · ${change.sectionId}',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (change.isRemoved)
                _pill(
                  context,
                  change.courseDropped ? 'Removed' : 'Section gone',
                  scheme.error,
                ),
            ],
          ),
          if (change.courseTitle.isNotEmpty &&
              change.courseTitle != change.courseCode) ...[
            const SizedBox(height: 2),
            Text(
              change.courseTitle,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (change.isRemoved)
            Text(
              change.courseDropped
                  ? 'Not in the current timetable. It was at '
                      '${_oldTiming(change)}.'
                  : 'The course still runs, but without this section. Pick '
                      'another one.',
              style: TextStyle(fontSize: 12, color: scheme.error),
            )
          else
            for (final field in change.changedFields)
              _fieldRow(context, field, change),
        ],
      ),
    );
  }

  Widget _fieldRow(BuildContext context, String field, SectionChange change) {
    final scheme = Theme.of(context).colorScheme;
    final (before, after) = _values(field, change);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 72,
            child: Text(
              field,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(
            child: Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                Text(
                  before.isEmpty ? '—' : before,
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    decoration: TextDecoration.lineThrough,
                  ),
                ),
                Icon(Icons.arrow_forward_rounded,
                    size: 13,
                    color: scheme.onSurface.withValues(alpha: 0.4)),
                Text(
                  after.isEmpty ? '—' : after,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _oldTiming(SectionChange change) {
    final timing = TimeSlotInfo.getFormattedSchedule(change.oldSection.schedule);
    return timing.isEmpty ? 'no set time' : timing;
  }

  (String, String) _values(String field, SectionChange change) {
    final old = change.oldSection;
    final fresh = change.newSection;
    switch (field) {
      case 'Room':
        return (old.room, fresh?.room ?? '');
      case 'Instructor':
        return (old.instructor, fresh?.instructor ?? '');
      case 'Timing':
        return (
          TimeSlotInfo.getFormattedSchedule(old.schedule),
          fresh == null ? '' : TimeSlotInfo.getFormattedSchedule(fresh.schedule),
        );
      default:
        return ('', '');
    }
  }

  Widget _pill(BuildContext context, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}

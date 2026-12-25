import 'package:flutter/material.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_tappable.dart';
import 'admin_form.dart';

/// The dates calendars and exports run on.
class SemesterDatesSection extends StatefulWidget {
  const SemesterDatesSection({super.key});

  @override
  State<SemesterDatesSection> createState() => _SemesterDatesSectionState();
}

class _SemesterDatesSectionState extends State<SemesterDatesSection> with AdminForm {
  late final Map<String, DateTime> _semesterDates = {
    ...ConfigService().semesterDates,
  };

  bool _savingDates = false;

  String? _datesResult;

  Future<void> _saveSemesterDates() async {
    // Sanity: each start must not be after its matching end.
    bool ordered(String a, String b) =>
        !_semesterDates[a]!.isAfter(_semesterDates[b]!);
    if (!ordered('semesterStart', 'semesterEnd') ||
        !ordered('midsemStart', 'midsemEnd') ||
        !ordered('endsemStart', 'endsemEnd')) {
      ToastService.showError(
        'Each start date must be on or before its end date',
      );
      return;
    }
    setStateIfMounted(() {
      _savingDates = true;
      _datesResult = null;
    });
    try {
      await ConfigService().saveSemesterDates(_semesterDates);
      setStateIfMounted(() => _datesResult = 'Semester dates saved');
      ToastService.showSuccess('Semester dates saved');
    } catch (e) {
      setStateIfMounted(() => _datesResult = 'Error: $e');
      ToastService.showError('Save failed');
    } finally {
      setStateIfMounted(() => _savingDates = false);
    }
  }

  Future<void> _pickSemesterDate(String key) async {
    final current = _semesterDates[key]!;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 2),
      lastDate: DateTime(current.year + 3),
    );
    if (picked != null) {
      setStateIfMounted(() {
        _semesterDates[key] = picked;
        _datesResult = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    String fmt(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

    return buildSection(
      title: 'Semester Dates',
      subtitle: 'Start, end, and exam windows used across calendars & exports',
      icon: Icons.date_range_rounded,
      children: [
        Text(
          'Drives the Calendar and exports. Applies to all users on next open.',
          style: TextStyle(
            fontSize: 12,
            color: scheme.onSurface.withValues(alpha: AppDesign.opacityLow),
          ),
        ),
        const SizedBox(height: AppDesign.spacingSm),
        for (final key in ConfigService.dateKeys)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDesign.spacingXs + 2),
            child: AppTappable(
              borderRadius: AppDesign.cardBorderRadius(context),
              onTap: _savingDates ? null : () => _pickSemesterDate(key),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingSm + 4,
                  vertical: AppDesign.spacingSm + 2,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
                  borderRadius: AppDesign.cardBorderRadius(context),
                  border: Border.all(
                    color: scheme.outline.withValues(alpha: 0.15),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        ConfigService.dateLabels[key] ?? key,
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurface.withValues(
                            alpha: AppDesign.opacityHigh,
                          ),
                        ),
                      ),
                    ),
                    Text(
                      fmt(_semesterDates[key]!),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: AppDesign.spacingSm),
                    Icon(
                      Icons.edit_calendar_rounded,
                      size: 16,
                      color: AppDesign.muted(context),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: AppDesign.spacingSm),
        AppButton(
          label: 'Save Dates',
          icon: Icons.check_rounded,
          onTap: !_savingDates ? _saveSemesterDates : null,
          isLoading: _savingDates,
          expand: true,
        ),
        if (_datesResult != null) buildResultBadge(_datesResult!),
      ],
    );
  }
}

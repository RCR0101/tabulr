import 'package:flutter/material.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_tappable.dart';
import 'admin_form.dart';

/// The dates calendars and exports run on.
class SemesterDatesSection extends StatefulWidget {
  const SemesterDatesSection({super.key, required this.config});

  /// The dates are the built-in ones until this is done.
  final Future<void> config;

  @override
  State<SemesterDatesSection> createState() => _SemesterDatesSectionState();
}

class _SemesterDatesSectionState extends State<SemesterDatesSection> with AdminForm {
  final Map<String, DateTime> _semesterDates = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    widget.config.catchError((_) {}).whenComplete(() => setStateIfMounted(() {
          _semesterDates.addAll(ConfigService().semesterDates);
          _loading = false;
        }));
  }

  static const _spans = [
    ('Semester', 'semesterStart', 'semesterEnd'),
    ('Mid-sems', 'midsemStart', 'midsemEnd'),
    ('End-sems', 'endsemStart', 'endsemEnd'),
  ];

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

  Widget _date(String key) {
    final scheme = Theme.of(context).colorScheme;
    final date = MaterialLocalizations.of(context).formatShortDate(_semesterDates[key]!);
    return Semantics(
      label: '${ConfigService.dateLabels[key]}, $date',
      excludeSemantics: true,
      button: true,
      child: AppTappable(
        borderRadius: AppDesign.innerBorderRadius(context),
        onTap: _savingDates ? null : () => _pickSemesterDate(key),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingSm),
          decoration: BoxDecoration(
            borderRadius: AppDesign.innerBorderRadius(context),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              date,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return buildSection(
      title: 'Semester Dates',
      subtitle: 'What the calendar and exports run on',
      icon: Icons.date_range_rounded,
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(AppDesign.spacingMd),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (!ConfigService().hasSavedDates)
            Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm + 4),
              child: Text(
                "The saved dates didn't load. These are stand-ins: reload the page before saving.",
                style: text.bodySmall?.copyWith(color: AppDesign.warning(context)),
              ),
            ),
          for (final (label, from, to) in _spans)
            Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
              child: Row(
                children: [
                  SizedBox(width: 76, child: Text(label, style: text.bodyMedium)),
                  Expanded(child: _date(from)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    child: Text('to', style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
                  ),
                  Expanded(child: _date(to)),
                ],
              ),
            ),
          const SizedBox(height: AppDesign.spacingXs),
          AppButton(
            label: 'Save Dates',
            icon: Icons.check_rounded,
            onTap: !_savingDates ? _saveSemesterDates : null,
            isLoading: _savingDates,
            expand: true,
          ),
          if (_datesResult != null) buildResultBadge(_datesResult!),
        ],
      ],
    );
  }
}

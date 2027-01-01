import '../common/academic_date_picker.dart';
import 'package:flutter/material.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_tappable.dart';
import 'admin_form.dart';
import '../common/app_notice.dart';
import '../../services/ui/secure_logger.dart';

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
    _load();
  }

  bool _failed = false;
  bool _firstSetup = false;
  bool _confirmed = false;

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await widget.config.catchError(
        SecureLogger.ignored('ADMIN', 'Settings unavailable'),
      );
      if (!mounted) return;
      final dates = await ConfigService().datesForEditing();
      setStateIfMounted(() {
        _failed = false;
        _firstSetup = dates == null;
        _confirmed = dates != null;
        _semesterDates
          ..clear()
          ..addAll(dates ?? ConfigService().semesterDates);
      });
    } catch (_) {
      setStateIfMounted(() {
        _failed = true;
        _confirmed = false;
      });
    } finally {
      setStateIfMounted(() => _loading = false);
    }
  }

  static const _spans = [
    ('Semester', 'semesterStart', 'semesterEnd'),
    ('Mid-sems', 'midsemStart', 'midsemEnd'),
    ('End-sems', 'endsemStart', 'endsemEnd'),
  ];

  bool _savingDates = false;

  String? _datesResult;

  Future<void> _saveSemesterDates() async {
    if (!_confirmed || _failed || _savingDates) return;
    // Sanity: each start must not be after its matching end.
    bool ordered(String a, String b) => !_semesterDates[a]!.isAfter(_semesterDates[b]!);
    if (!ordered('semesterStart', 'semesterEnd') ||
        !ordered('midsemStart', 'midsemEnd') ||
        !ordered('endsemStart', 'endsemEnd')) {
      ToastService.showError('Each start date must be on or before its end date');
      return;
    }
    setStateIfMounted(() {
      _savingDates = true;
      _datesResult = null;
    });
    try {
      await ConfigService().saveSemesterDates(_semesterDates);
      setStateIfMounted(() {
        _datesResult = 'Semester dates saved';
        _firstSetup = false;
      });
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
      builder: academicDatePicker,
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 2),
      lastDate: DateTime(current.year + 3),
    );
    if (picked != null) {
      setStateIfMounted(() {
        _semesterDates[key] = picked;
        if (_firstSetup) _confirmed = false;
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
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: scheme.primary),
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
          if (_failed)
            AppNotice.inline(
              'Could not verify the saved dates. Check your connection and retry.',
              tone: NoticeTone.warning,
              action: TextButton(onPressed: _load, child: const Text('Retry')),
            )
          else ...[
            if (_firstSetup)
              const AppNotice.inline(
                'No semester dates are saved yet. Review all six dates before publishing.',
              ),
            for (final (label, from, to) in _spans)
              Padding(
                padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
                child: LayoutBuilder(
                  builder: (context, box) {
                    if (box.maxWidth < MediaQuery.textScalerOf(context).scale(360)) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('$label start', style: text.bodySmall),
                          _date(from),
                          Text('$label end', style: text.bodySmall),
                          _date(to),
                        ],
                      );
                    }
                    return Row(
                      children: [
                        SizedBox(width: 84, child: Text(label, style: text.bodyMedium)),
                        Expanded(child: _date(from)),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 6),
                          child: Text('to'),
                        ),
                        Expanded(child: _date(to)),
                      ],
                    );
                  },
                ),
              ),
            if (_firstSetup)
              Material(
                type: MaterialType.transparency,
                child: CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('I checked all six dates'),
                  value: _confirmed,
                  onChanged:
                      _savingDates ? null : (value) => setState(() => _confirmed = value == true),
                ),
              ),
          ],
          const SizedBox(height: AppDesign.spacingXs),
          AppButton(
            label: 'Save Dates',
            icon: Icons.check_rounded,
            onTap: _confirmed && !_failed && !_savingDates ? _saveSemesterDates : null,
            isLoading: _savingDates,
            expand: true,
          ),
          if (_datesResult != null) buildResultBadge(_datesResult!),
        ],
      ],
    );
  }
}

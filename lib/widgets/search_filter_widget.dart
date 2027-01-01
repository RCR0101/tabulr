import 'package:flutter/material.dart';

import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/course_filters.dart';
import '../utils/course_utils.dart' show wholeOrDecimal;
import '../utils/datetime_utils.dart';
import '../utils/debouncer.dart';
import 'common/app_button_styles.dart';
import 'common/app_search_field.dart';
import 'common/sideways_row.dart';
import 'course_filters_panel.dart';

/// The course browser's search, the button for its filters, and the ones that
/// are on, each with a way off.
class SearchFilterWidget extends StatefulWidget {
  const SearchFilterWidget({
    super.key,
    required this.onSearchChanged,
    this.filters = const CourseFilters(),
    this.onToggleFilters,
    this.filtersOpen = false,
    this.initialQuery = '',
    this.searchFocus,
  });

  final void Function(String query, CourseFilters filters) onSearchChanged;
  final CourseFilters filters;
  final VoidCallback? onToggleFilters;
  final bool filtersOpen;
  final String initialQuery;
  final FocusNode? searchFocus;

  @override
  State<SearchFilterWidget> createState() => _SearchFilterWidgetState();
}

class _SearchFilterWidgetState extends State<SearchFilterWidget> {
  late final _search = TextEditingController(text: widget.initialQuery);
  final _debounce = Debouncer(duration: const Duration(milliseconds: 250));

  @override
  void dispose() {
    _search.dispose();
    _debounce.dispose();
    super.dispose();
  }

  void _send([CourseFilters? filters]) =>
      widget.onSearchChanged(_search.text, filters ?? widget.filters);

  void _clear() {
    final query = _search.text, filters = widget.filters;
    setState(_search.clear);
    _send(const CourseFilters());
    ToastService.showInfo('Filters cleared', actionLabel: 'Undo', onAction: () {
      if (!mounted || _search.text.isNotEmpty || widget.filters.count > 0) return;
      setState(() => _search.text = query);
      _send(filters);
    });
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.filters;
    final on = <(String, CourseFilters)>[
      if (f.fitsWeek) ('Fits my week', f.copyWith(fitsWeek: false)),
      if (f.closedHours.isNotEmpty)
        (CourseFiltersPanel.describe(f.closedHours), f.copyWith(closedHours: const {})),
      for (final pool in f.electivePools)
        (pool.short, f.copyWith(electivePools: f.electivePools.difference({pool}))),
      if (f.units.isNotEmpty)
        (
          '${[for (final u in f.units.toList()..sort()) wholeOrDecimal(u)].join(', ')} units',
          f.copyWith(units: const {}),
        ),
      if (f.midSemDate case final day?) ('Midsem ${formatDayMonth(day)}', f.copyWith(midSemDate: () => null)),
      if (f.endSemDate case final day?) ('Compre ${formatDayMonth(day)}', f.copyWith(endSemDate: () => null)),
      if (!f.includeSectionless) ('With sections', f.copyWith(includeSectionless: true)),
    ];
    return Padding(
      // A phone's caller already pads it.
      padding: ResponsiveService.isMobile(context)
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: Semantics(
                  label: 'Search courses',
                  textField: true,
                  child: AppSearchField(
                    controller: _search,
                    focusNode: widget.searchFocus,
                    hint: 'Course, code or instructor',
                    onChanged: (_) => _debounce.run(_send),
                    onClear: () {
                      _search.clear();
                      _send();
                    },
                  ),
                ),
              ),
              if (widget.onToggleFilters case final toggle?)
                OutlinedButton.icon(
                  onPressed: toggle,
                  style: AppButtonStyles.filter(context, active: widget.filtersOpen || on.isNotEmpty),
                  icon: Icon(widget.filtersOpen ? Icons.expand_less : Icons.tune_rounded, size: 16),
                  label: const Text('Filters', style: TextStyle(fontSize: 13)),
                ),
            ],
          ),
          // In the panel they are in full.
          if (on.isNotEmpty && !widget.filtersOpen)
            SidewaysRow.of(spacing: 6, [
              for (final (name, without) in on)
                InputChip(
                  label: Text(name),
                  visualDensity: VisualDensity.compact,
                  onDeleted: () => _send(without),
                  deleteButtonTooltipMessage: 'Remove $name',
                ),
              TextButton(
                style: AppButtonStyles.compact,
                onPressed: _clear,
                child: const Text('Clear'),
              ),
            ]),
        ],
      ),
    );
  }
}

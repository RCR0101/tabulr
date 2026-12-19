import 'package:flutter/material.dart';
import '../utils/debouncer.dart';
import 'common/app_search_field.dart';
import '../models/course.dart';
import '../models/elective_pool.dart';
import '../services/data/config_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';

class SearchFilterWidget extends StatefulWidget {
  final Function(String query, Map<String, dynamic> filters) onSearchChanged;

  /// Whether the elective-type chips have anything to filter against. The pools
  /// are derived from the student's branch, so a consumer that cannot resolve
  /// one leaves them out rather than showing chips that select nothing.
  final bool hasBranch;

  const SearchFilterWidget({
    super.key,
    required this.onSearchChanged,
    this.hasBranch = false,
  });

  @override
  State<SearchFilterWidget> createState() => _SearchFilterWidgetState();
}

class _SearchFilterWidgetState extends State<SearchFilterWidget> {
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _instructorController = TextEditingController();
  final TextEditingController _courseCodeController = TextEditingController();
  final TextEditingController _minCreditsController = TextEditingController();
  final TextEditingController _maxCreditsController = TextEditingController();
  DateTime? _selectedMidSemDate;
  DateTime? _selectedEndSemDate;
  int? _minCredits;
  int? _maxCredits;
  final List<DayOfWeek> _selectedDays = [];
  final List<int> _selectedHours = [];

  /// Elective pools to narrow to. Empty means no pool filter; several means
  /// their union, like the day and hour chips above.
  final Set<ElectivePool> _selectedPools = {};
  bool _showAdvancedFilters = false;

  /// Whether to include courses the timetable lists with no sections at all.
  ///
  /// Off by default: most are noise in a list whose purpose is picking
  /// sections (projects are always listed). They exist because the booklet prints a course in both semester tables and the copy
  /// for the term it is not offered in carries no rows — see dedupe_by_doc_id
  /// in functions-python/main.py. Kept behind a switch rather than dropped
  /// outright, because "is this course running at all?" is a real question.
  bool _includeSectionless = false;
  final _debounce = Debouncer(duration: const Duration(milliseconds: 250));

  void _updateSearchDebounced() {
    _debounce.run(_updateSearch);
  }

  void _updateSearch() {
    final filters = <String, dynamic>{
      'instructor': _instructorController.text,
      'courseCode': _courseCodeController.text,
      'midSemDate': _selectedMidSemDate,
      'endSemDate': _selectedEndSemDate,
      'minCredits': _minCredits,
      'maxCredits': _maxCredits,
      'days': _selectedDays,
      'hours': _selectedHours,
      'includeSectionless': _includeSectionless,
      'electivePools': _selectedPools,
    };

    widget.onSearchChanged(_searchController.text, filters);
  }

  /// Picks a mid-sem or compre date, restricted to that exam window.
  ///
  /// No exam is scheduled outside its window, so opening on the whole calendar
  /// year meant paging past ten empty months to reach the one week that can
  /// match. Cancelling still clears the filter, which is how it has always
  /// worked. [ConfigService] dates are admin-set, so this follows a rescheduled
  /// exam week without a release.
  Future<void> _pickExamDate({required bool midSem}) async {
    final config = ConfigService();
    final first = midSem ? config.midsemStart : config.endsemStart;
    final last = midSem ? config.midsemEnd : config.endsemEnd;
    final current = midSem ? _selectedMidSemDate : _selectedEndSemDate;
    final date = await showDatePicker(
      context: context,
      // A previously picked date can fall outside the window if the admin has
      // moved it since; showDatePicker asserts on that, so fall back.
      initialDate: (current != null &&
              !current.isBefore(first) &&
              !current.isAfter(last))
          ? current
          : first,
      firstDate: first,
      lastDate: last,
    );
    if (!mounted) return;
    setState(() {
      if (midSem) {
        _selectedMidSemDate = date;
      } else {
        _selectedEndSemDate = date;
      }
    });
    _updateSearch();
  }

  int get _activeFilterCount {
    var n = 0;
    if (_instructorController.text.isNotEmpty) n++;
    if (_courseCodeController.text.isNotEmpty) n++;
    if (_selectedMidSemDate != null) n++;
    if (_selectedEndSemDate != null) n++;
    if (_minCredits != null) n++;
    if (_maxCredits != null) n++;
    if (_selectedDays.isNotEmpty) n++;
    if (_selectedHours.isNotEmpty) n++;
    if (_selectedPools.isNotEmpty) n++;
    if (_includeSectionless) n++;
    return n;
  }

  /// Toggles a preset set of days on or off as one click.
  void _toggleDayPreset(List<DayOfWeek> preset) {
    final allSelected = preset.every(_selectedDays.contains);
    setState(() {
      if (allSelected) {
        _selectedDays.removeWhere(preset.contains);
      } else {
        for (final d in preset) {
          if (!_selectedDays.contains(d)) _selectedDays.add(d);
        }
      }
    });
    _updateSearch();
  }

  /// Toggles a preset range of hour slots on or off as one click.
  void _toggleHourPreset(List<int> preset) {
    final allSelected = preset.every(_selectedHours.contains);
    setState(() {
      if (allSelected) {
        _selectedHours.removeWhere(preset.contains);
      } else {
        for (final h in preset) {
          if (!_selectedHours.contains(h)) _selectedHours.add(h);
        }
      }
    });
    _updateSearch();
  }

  Widget _presetLink(String label, {required bool active, required VoidCallback onTap}) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: AppDesign.chipBorderRadius(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  String _shortHourLabel(int hour, String range) {
    final start = range.split('-').first.trim();
    final period = range.toUpperCase().contains('PM') ? 'PM' : 'AM';
    final displayStart = start.endsWith(':00')
        ? start.substring(0, start.length - 3)
        : start;
    // Handle slots that cross noon/AM-PM boundary explicitly (all 1..4 are AM, 5..12 are PM).
    final suffix = hour <= 4 ? 'AM' : period;
    return '$hour · $displayStart $suffix';
  }

  Widget _inlineClearButton({
    required TextEditingController controller,
    required String tooltip,
    VoidCallback? onCleared,
  }) {
    if (controller.text.isEmpty) return const SizedBox.shrink();
    return IconButton(
      tooltip: tooltip,
      visualDensity: VisualDensity.compact,
      iconSize: 16,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      icon: const Icon(Icons.close_rounded),
      onPressed: () {
        setState(() {
          controller.clear();
          onCleared?.call();
        });
        _updateSearch();
      },
    );
  }

  Widget _activeBadge(int count) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        '$count',
        style: AppDesign.tabular(
          TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: scheme.onPrimary,
            height: 1.3,
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, {Widget? trailing}) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            text.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
          ),
          // Expanded, so the presets wrap when "Clear" joins them instead of
          // running past the panel's edge.
          if (trailing != null)
            Expanded(
              child: Align(alignment: Alignment.centerRight, child: trailing),
            ),
        ],
      ),
    );
  }

  Widget _examDatePill({
    required bool midSem,
    required String label,
    required DateTime? value,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final active = value != null;
    final text = active ? '$label: ${value.day}/${value.month}' : label;
    return OutlinedButton.icon(
      onPressed: () => _pickExamDate(midSem: midSem),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        backgroundColor: active
            ? scheme.primaryContainer
            : scheme.surfaceContainerLow,
        foregroundColor: active
            ? scheme.onPrimaryContainer
            : scheme.onSurface,
        side: BorderSide(
          color: active
              ? scheme.primary.withValues(alpha: 0.5)
              : scheme.outline.withValues(alpha: 0.35),
        ),
      ),
      icon: Icon(
        Icons.calendar_today_rounded,
        size: 14,
        color: active ? scheme.primary : scheme.onSurfaceVariant,
      ),
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppDesign.tabular(const TextStyle(fontSize: 12.5)),
            ),
          ),
          if (active) ...[
            const SizedBox(width: 4),
            Tooltip(
              message: 'Clear $label',
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  setState(() {
                    if (midSem) {
                      _selectedMidSemDate = null;
                    } else {
                      _selectedEndSemDate = null;
                    }
                  });
                  _updateSearch();
                },
                child: const Padding(
                  padding: EdgeInsets.all(2),
                  child: Icon(Icons.close_rounded, size: 14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Whether anything is set that Clear would actually undo.
  bool get _hasActiveFilters =>
      _searchController.text.isNotEmpty || _activeFilterCount > 0;

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _instructorController.clear();
      _courseCodeController.clear();
      _minCreditsController.clear();
      _maxCreditsController.clear();
      _selectedMidSemDate = null;
      _selectedEndSemDate = null;
      _minCredits = null;
      _maxCredits = null;
      _selectedDays.clear();
      _selectedHours.clear();
      _selectedPools.clear();
      _includeSectionless = false;
    });
    _updateSearch();
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);
    final scheme = Theme.of(context).colorScheme;
    final activeCount = _activeFilterCount;

    const morningHours = [1, 2, 3, 4];
    const afternoonHours = [5, 6, 7, 8];
    const eveningHours = [9, 10, 11, 12];
    const no8AmHours = [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
    const mwfDays = [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F];
    const tthDays = [DayOfWeek.T, DayOfWeek.Th];

    final courseCodeField = TextField(
      controller: _courseCodeController,
      style: AppDesign.fieldText(context, size: 13),
      decoration: AppDesign.inputDecoration(
        context,
        label: 'Course code',
        hint: 'e.g. CS F211',
        dense: true,
        suffixIcon: _inlineClearButton(
          controller: _courseCodeController,
          tooltip: 'Clear course code',
        ),
      ),
      onChanged: (_) {
        setState(() {});
        _updateSearchDebounced();
      },
    );

    final instructorField = TextField(
      controller: _instructorController,
      style: AppDesign.fieldText(context, size: 13),
      decoration: AppDesign.inputDecoration(
        context,
        label: 'Instructor',
        hint: 'Any part of a name',
        dense: true,
        suffixIcon: _inlineClearButton(
          controller: _instructorController,
          tooltip: 'Clear instructor',
        ),
      ),
      onChanged: (_) {
        setState(() {});
        _updateSearchDebounced();
      },
    );

    final minUnitsField = TextField(
      controller: _minCreditsController,
      style: AppDesign.tabular(AppDesign.fieldText(context, size: 13)),
      decoration: AppDesign.inputDecoration(
        context,
        label: 'Min units',
        hint: '0',
        dense: true,
        suffixIcon: _inlineClearButton(
          controller: _minCreditsController,
          tooltip: 'Clear min units',
          onCleared: () => _minCredits = null,
        ),
      ),
      keyboardType: TextInputType.number,
      onChanged: (value) {
        setState(() => _minCredits = int.tryParse(value.trim()));
        _updateSearch();
      },
    );

    final maxUnitsField = TextField(
      controller: _maxCreditsController,
      style: AppDesign.tabular(AppDesign.fieldText(context, size: 13)),
      decoration: AppDesign.inputDecoration(
        context,
        label: 'Max units',
        hint: '5',
        dense: true,
        suffixIcon: _inlineClearButton(
          controller: _maxCreditsController,
          tooltip: 'Clear max units',
          onCleared: () => _maxCredits = null,
        ),
      ),
      keyboardType: TextInputType.number,
      onChanged: (value) {
        setState(() => _maxCredits = int.tryParse(value.trim()));
        _updateSearch();
      },
    );

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: isMobile && _showAdvancedFilters
            ? MediaQuery.sizeOf(context).height * 0.5
            : double.infinity,
      ),
      child: SingleChildScrollView(
      child: Container(
      // Flat on a phone. The caller already pads this into a column, so the
      // floating card put a shadowed edge across the screen a few pixels under
      // the buttons — a box inside a box, reading as a rendering artefact
      // rather than as structure.
      margin: isMobile ? EdgeInsets.zero : const EdgeInsets.all(8),
      padding: isMobile ? EdgeInsets.zero : const EdgeInsets.all(14),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: isMobile ? Colors.transparent : Theme.of(context).cardColor,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: isMobile
            ? null
            : Border.all(color: scheme.outline.withValues(alpha: 0.25)),
        boxShadow: isMobile
            ? null
            : [
                BoxShadow(
                  color: Theme.of(context).shadowColor.withValues(alpha: 0.16),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      // ListTiles paint ink/background on the nearest Material; provide a
      // transparent one above the decorated box so they stay visible.
      child: Material(
        color: Colors.transparent,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
            ResponsiveService.buildResponsive(
              context,
              mobile: Column(
                children: [
                  Semantics(
                    label: 'Search Courses',
                    textField: true,
                    child: AppSearchField(
                      controller: _searchController,
                      hint: 'Search courses, instructors...',
                      onChanged: (_) => _updateSearchDebounced(),
                      onClear: () {
                        _searchController.clear();
                        _updateSearch();
                      },
                    ),
                  ),
                  SizedBox(height: ResponsiveService.getAdaptiveSpacing(context, 8)),
                  Row(
                    children: [
                      TextButton.icon(
                        onPressed: () {
                          setState(() {
                            _showAdvancedFilters = !_showAdvancedFilters;
                          });
                        },
                        icon: Icon(
                          _showAdvancedFilters ? Icons.expand_less : Icons.tune_rounded,
                          size: 18,
                        ),
                        label: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _showAdvancedFilters ? 'Hide filters' : 'Filters',
                              style: const TextStyle(fontSize: 13),
                            ),
                            if (activeCount > 0) ...[
                              const SizedBox(width: 6),
                              _activeBadge(activeCount),
                            ],
                          ],
                        ),
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                      const Spacer(),
                      if (_hasActiveFilters)
                        TextButton.icon(
                          onPressed: _clearFilters,
                          icon: const Icon(Icons.clear_all_rounded, size: 16),
                          label: const Text('Clear',
                              style: TextStyle(fontSize: 13)),
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              desktop: Row(
              children: [
                Expanded(
                  child: Semantics(
                    label: 'Search Courses',
                    textField: true,
                    child: AppSearchField(
                      controller: _searchController,
                      hint: 'Search courses, instructors...',
                      onChanged: (_) => _updateSearchDebounced(),
                      onClear: () {
                        _searchController.clear();
                        _updateSearch();
                      },
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _showAdvancedFilters = !_showAdvancedFilters;
                    });
                  },
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                    backgroundColor: _showAdvancedFilters || activeCount > 0
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerLow,
                    foregroundColor: _showAdvancedFilters || activeCount > 0
                        ? scheme.onPrimaryContainer
                        : scheme.onSurface,
                    side: BorderSide(
                      color: _showAdvancedFilters || activeCount > 0
                          ? scheme.primary.withValues(alpha: 0.45)
                          : scheme.outline.withValues(alpha: 0.35),
                    ),
                  ),
                  icon: Icon(
                    _showAdvancedFilters ? Icons.expand_less : Icons.tune_rounded,
                    size: 16,
                  ),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Filters', style: TextStyle(fontSize: 13)),
                      if (activeCount > 0) ...[
                        const SizedBox(width: 6),
                        _activeBadge(activeCount),
                      ],
                    ],
                  ),
                ),
                if (_hasActiveFilters) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.clear_all_rounded, size: 20),
                    onPressed: _clearFilters,
                    tooltip: 'Clear Filters',
                    visualDensity: VisualDensity.compact,
                  ),
                ],
              ],
            ),
            ),
            AnimatedCrossFade(
              duration:
                  MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : AppDesign.animDurationNormal,
              crossFadeState: _showAdvancedFilters
                  ? CrossFadeState.showSecond
                  : CrossFadeState.showFirst,
              firstChild: const SizedBox.shrink(),
              sizeCurve: AppDesign.animCurve,
              secondChild: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLowest.withValues(alpha: 0.65),
                    borderRadius: AppDesign.cardBorderRadius(context),
                    border: Border.all(
                      color: scheme.outline.withValues(alpha: 0.25),
                    ),
                  ),
                  child: Material(
                    color: Colors.transparent,
                    // By the panel's own width, not the screen's: the editor's
                    // side panel is phone-narrow on a desktop, and four fields
                    // across it left no room for their placeholders.
                    child: LayoutBuilder(builder: (context, box) {
                    final narrow = box.maxWidth < 520;
                    return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.tune_rounded, size: 15, color: scheme.primary),
                          const SizedBox(width: 6),
                          Text(
                            'Advanced Filters',
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          if (activeCount > 0) ...[
                            const SizedBox(width: 8),
                            _activeBadge(activeCount),
                          ],
                          const Spacer(),
                          if (activeCount > 0)
                            TextButton(
                              onPressed: _clearFilters,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text('Clear all', style: TextStyle(fontSize: 12)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      const SizedBox(height: 12),

                      // Course Code & Instructor
                      _sectionLabel('Course & Instructor'),
                      if (narrow) ...[
                        courseCodeField,
                        const SizedBox(height: 8),
                        instructorField,
                      ] else
                        Row(
                          children: [
                            Expanded(child: courseCodeField),
                            const SizedBox(width: 8),
                            Expanded(child: instructorField),
                          ],
                        ),
                      const SizedBox(height: 12),

                      // Units & Exam Dates
                      if (narrow) ...[
                        _sectionLabel('Units'),
                        Row(
                          children: [
                            Expanded(child: minUnitsField),
                            const SizedBox(width: 8),
                            Expanded(child: maxUnitsField),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _sectionLabel('Exam Dates'),
                        Row(
                          children: [
                            Expanded(
                              child: _examDatePill(
                                midSem: true,
                                label: 'MidSem',
                                value: _selectedMidSemDate,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: _examDatePill(
                                midSem: false,
                                label: 'EndSem',
                                value: _selectedEndSemDate,
                              ),
                            ),
                          ],
                        ),
                      ] else
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sectionLabel('Units'),
                                  Row(
                                    children: [
                                      Expanded(child: minUnitsField),
                                      const SizedBox(width: 8),
                                      Expanded(child: maxUnitsField),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _sectionLabel('Exam Dates'),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _examDatePill(
                                          midSem: true,
                                          label: 'MidSem',
                                          value: _selectedMidSemDate,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _examDatePill(
                                          midSem: false,
                                          label: 'EndSem',
                                          value: _selectedEndSemDate,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      const SizedBox(height: 14),

                      // Elective pool filter. Hidden when the profile names no branch.
                      if (widget.hasBranch) ...[
                        _sectionLabel(
                          'Elective Type',
                          trailing: _selectedPools.isEmpty
                              ? null
                              : _presetLink(
                                  'Clear',
                                  active: true,
                                  onTap: () {
                                    setState(() => _selectedPools.clear());
                                    _updateSearch();
                                  },
                                ),
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: ElectivePool.values.map((pool) {
                            return FilterChip(
                              showCheckmark: false,
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(pool.icon, size: 14),
                              label: Text(
                                '${pool.short} · ${pool.label}',
                                style: const TextStyle(fontSize: 12),
                              ),
                              selected: _selectedPools.contains(pool),
                              onSelected: (selected) {
                                setState(() {
                                  if (selected) {
                                    _selectedPools.add(pool);
                                  } else {
                                    _selectedPools.remove(pool);
                                  }
                                });
                                _updateSearch();
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 12),
                      ],

                      // Days filter with quick MWF / TTh presets
                      _sectionLabel(
                        'Days',
                        trailing: Wrap(
                          spacing: 2,
                          alignment: WrapAlignment.end,
                          children: [
                            _presetLink(
                              'MWF',
                              active: mwfDays.every(_selectedDays.contains),
                              onTap: () => _toggleDayPreset(mwfDays),
                            ),
                            _presetLink(
                              'TTh',
                              active: tthDays.every(_selectedDays.contains),
                              onTap: () => _toggleDayPreset(tthDays),
                            ),
                            if (_selectedDays.isNotEmpty)
                              _presetLink(
                                'Clear',
                                active: true,
                                onTap: () {
                                  setState(() => _selectedDays.clear());
                                  _updateSearch();
                                },
                              ),
                          ],
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: DayOfWeek.values.map((day) {
                          return FilterChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              day.name,
                              style: const TextStyle(fontSize: 12),
                            ),
                            selected: _selectedDays.contains(day),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedDays.add(day);
                                } else {
                                  _selectedDays.remove(day);
                                }
                              });
                              _updateSearch();
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 12),

                      // Hours filter with quick Morning / Afternoon / Evening / No 8 AM presets
                      _sectionLabel(
                        'Hours',
                        trailing: Wrap(
                          spacing: 2,
                          alignment: WrapAlignment.end,
                          children: [
                            _presetLink(
                              'Morning',
                              active: morningHours.every(_selectedHours.contains),
                              onTap: () => _toggleHourPreset(morningHours),
                            ),
                            _presetLink(
                              'Afternoon',
                              active: afternoonHours.every(_selectedHours.contains),
                              onTap: () => _toggleHourPreset(afternoonHours),
                            ),
                            _presetLink(
                              'Evening',
                              active: eveningHours.every(_selectedHours.contains),
                              onTap: () => _toggleHourPreset(eveningHours),
                            ),
                            _presetLink(
                              'No 8 AM',
                              active: no8AmHours.every(_selectedHours.contains) &&
                                  !_selectedHours.contains(1),
                              onTap: () {
                                setState(() {
                                  if (no8AmHours.every(_selectedHours.contains) &&
                                      !_selectedHours.contains(1)) {
                                    _selectedHours.clear();
                                  } else {
                                    _selectedHours
                                      ..clear()
                                      ..addAll(no8AmHours);
                                  }
                                });
                                _updateSearch();
                              },
                            ),
                            if (_selectedHours.isNotEmpty)
                              _presetLink(
                                'Clear',
                                active: true,
                                onTap: () {
                                  setState(() => _selectedHours.clear());
                                  _updateSearch();
                                },
                              ),
                          ],
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: TimeSlotInfo.hourSlotNames.entries.map((entry) {
                          final hour = entry.key;
                          return FilterChip(
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              _shortHourLabel(hour, entry.value),
                              style: AppDesign.tabular(const TextStyle(fontSize: 11.5)),
                            ),
                            selected: _selectedHours.contains(hour),
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedHours.add(hour);
                                } else {
                                  _selectedHours.remove(hour);
                                }
                              });
                              _updateSearch();
                            },
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 10),
                      const Divider(height: 1),
                      SwitchListTile(
                        value: _includeSectionless,
                        onChanged: (v) {
                          setState(() => _includeSectionless = v);
                          _updateSearch();
                        },
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding: const EdgeInsets.only(left: 2, right: 0),
                        title: const Text(
                          'Show courses with no sections',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text(
                          'Most aren\'t running this term. Projects always show.',
                          style: TextStyle(
                            fontSize: 11,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  );
                  }),
                  ),
                ),
              ),
            ),
        ],
      ),
      ),
    ),
    ),
    );
  }

  @override
  void dispose() {
    _debounce.dispose();
    _searchController.dispose();
    _instructorController.dispose();
    _courseCodeController.dispose();
    _minCreditsController.dispose();
    _maxCreditsController.dispose();
    super.dispose();
  }
}
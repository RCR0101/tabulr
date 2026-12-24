import 'package:flutter/material.dart';
import '../../services/ui/secure_logger.dart';
import '../../utils/debouncer.dart';
import '../../models/course.dart';
import '../../services/data/admin_data_service.dart';
import '../../services/data/admin_service.dart';
import '../../services/data/campus_service.dart';
import '../../services/data/professor_service.dart';
import '../../services/data/student_batch.dart';
import '../../services/ui/toast_service.dart';
import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_search_field.dart';
import '../../widgets/common/shimmer_loading.dart';
import '../../widgets/common/app_dropdown.dart';
import '../../widgets/common/empty_state_widget.dart';

class CourseManagementScreen extends StatefulWidget {
  const CourseManagementScreen({super.key, @visibleForTesting this.isAdminForTest});

  final bool? isAdminForTest;

  @override
  State<CourseManagementScreen> createState() => _CourseManagementScreenState();
}

Widget _badge(BuildContext context, String label, Color color) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: AppDesign.chipBorderRadius(context),
      border: Border.all(color: color.withValues(alpha: 0.3)),
    ),
    child: Text(
      label,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
    ),
  );
}

class _CourseManagementScreenState extends State<CourseManagementScreen> {
  static const _campusIds = CampusConstants.ids;
  static const _campusLabels = CampusConstants.labels;

  final _crud = AdminDataService();
  final _searchController = TextEditingController();
  final _debounce = Debouncer(duration: const Duration(milliseconds: 400));
  List<Map<String, dynamic>> _courses = [];
  bool _loading = true;
  List<String> _professorNames = [];
  String _campusId = CampusService.campusId;

  /// Whose timetable is being edited: one curriculum's, or null for the shared
  /// one.
  int? _batch;
  bool _hasOwn = false;
  bool _switchingOwn = false;

  @override
  void initState() {
    super.initState();
    // Force one fresh read per screen visit; the debounced search
    // keystrokes afterwards are served from the cached rows.
    _loadCourses(force: true);
    _loadProfessorNames();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _debounce.dispose();
    super.dispose();
  }

  void _switchCampus() {
    final idx = (_campusIds.indexOf(_campusId) + 1) % _campusIds.length;
    setState(() => _campusId = _campusIds[idx]);
    _loadCourses();
  }

  /// Only the newest load may land, or one campus's rows could be edited under
  /// another.
  int _loadSeq = 0;

  Future<void> _loadCourses({bool force = false}) async {
    final seq = ++_loadSeq;
    setState(() => _loading = true);
    try {
      final q = _searchController.text.trim();
      final batch = _batch;
      final hasOwn =
          batch != null && await _crud.hasOwnTimetable(_campusId, batch);
      if (seq != _loadSeq) return;
      _hasOwn = hasOwn;
      final rows = batch != null && !hasOwn
          ? <Map<String, dynamic>>[]
          : await _crud.fetchCourses(
        _campusId,
        batch: batch,
        query: q.isEmpty ? null : q,
        forceRefresh: force,
      );
      if (seq != _loadSeq) return;
      _courses = rows;
    } catch (e) {
      if (seq != _loadSeq) return;
      ToastService.showError('Failed to load courses');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _loadProfessorNames() async {
    try {
      final profService = ProfessorService();
      await profService.loadProfessors();
      _professorNames =
          profService.cachedProfessors.map((p) => p.name).toSet().toList()..sort();
    } catch (e) {
      SecureLogger.warning('COURSE_ADMIN', 'Failed to load professor names', {
        'error': e.toString(),
      });
    }
  }

  Future<void> _setOwn(bool own) async {
    final batch = _batch!;
    final who = curriculumBatchLabels[batch];
    final ok = await AppDialog.confirm(
      context: context,
      title: own ? 'Make a separate timetable?' : 'Go back to the shared one?',
      message: own
          ? 'It starts as a copy of the shared ${_campusLabels[_campusId]} timetable. '
              'Students who joined in $who see it from their next visit. '
              'It lasts until this semester is archived.'
          : 'This deletes the separate timetable for $who, with every change made '
              'in it. Those students see the shared one from their next visit.',
      confirmLabel: own ? 'Make a copy' : 'Delete and go back',
      isDangerous: !own,
    );
    if (!ok || !mounted) return;
    setState(() => _switchingOwn = true);
    try {
      await (own
          ? _crud.startOwnTimetable(_campusId, batch)
          : _crud.removeOwnTimetable(_campusId, batch));
      await _loadCourses(force: true);
    } catch (e) {
      SecureLogger.error('COURSE_ADMIN', 'Curriculum timetable change failed', e);
      ToastService.showError('Couldn\'t change it. Check your connection and try again.');
    } finally {
      if (mounted) setState(() => _switchingOwn = false);
    }
  }

  void _onSearchChanged(String _) {
    _debounce.run(_loadCourses);
  }

  String _docId(String courseCode) =>
      courseCode.trim().replaceAll(RegExp(r'\s+'), '_');

  static const _dayLabels = DayConstants.singleChar;
  static const _dayValues = [
    'DayOfWeek.M',
    'DayOfWeek.T',
    'DayOfWeek.W',
    'DayOfWeek.Th',
    'DayOfWeek.F',
    'DayOfWeek.S',
  ];
  static const _hourLabels = ScheduleConstants.hourLabels;

  Widget _scheduleEditor(
    Map<String, dynamic> section,
    StateSetter setDialogState,
  ) {
    final schedule = (section['schedule'] as List?) ?? [];
    section['schedule'] = schedule;
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Schedule',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppDesign.muted(context),
                ),
              ),
              const Spacer(),
              InkWell(
              borderRadius: AppDesign.borderRadiusSm,
                onTap:
                    () => setDialogState(
                      () =>
                          schedule.add({'days': <String>[], 'hours': <int>[]}),
                    ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 14, color: scheme.primary),
                      const SizedBox(width: 2),
                      Text(
                        'Add',
                        style: TextStyle(fontSize: 11, color: scheme.primary),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          for (var ei = 0; ei < schedule.length; ei++)
            _scheduleEntryRow(schedule, ei, setDialogState),
        ],
      ),
    );
  }

  /// The ways a course is on offer, when the booklet prints more than one.
  /// Editing a variant rewrites the matching total above.
  Widget _variantEditor(
    BuildContext context,
    StateSetter setDialogState,
    List<Map<String, dynamic>> variants,
    List<int> comCodes,
    TextEditingController totalCtrl,
    TextEditingController hoursCtrl,
  ) {
    final scheme = Theme.of(context).colorScheme;

    void syncTotals() {
      for (final v in variants) {
        final credits = (v['credits'] as num?)?.toDouble() ?? 0;
        final hours = (v['credit_hours'] as num?)?.toDouble() ?? 0;
        if (credits > 0) totalCtrl.text = '${_unitsValue(credits)}';
        if (hours > 0) hoursCtrl.text = '${_unitsValue(hours)}';
      }
      comCodes
        ..clear()
        ..addAll(
          [for (final v in variants) ((v['com_code'] as num?)?.toInt() ?? 0)]
            ..sort(),
        );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Offered as',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                variants.isEmpty
                    ? 'one way — the totals above'
                    : '${variants.length} rows in the booklet',
                style: TextStyle(
                  fontSize: 11,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ),
            TextButton.icon(
              onPressed:
                  () => setDialogState(() {
                    variants.add({
                      'com_code': 0,
                      'credits': 0,
                      'credit_hours': 0,
                    });
                    syncTotals();
                  }),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add row'),
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            ),
          ],
        ),
        for (var i = 0; i < variants.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: '${variants[i]['com_code'] ?? 0}',
                    decoration: AppDesign.inputDecoration(
                      context,
                      label: 'com cod',
                      dense: true,
                    ),
                    keyboardType: TextInputType.number,
                    onChanged: (v) {
                      variants[i]['com_code'] = int.tryParse(v.trim()) ?? 0;
                      syncTotals();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: '${variants[i]['credits'] ?? 0}',
                    decoration: AppDesign.inputDecoration(
                      context,
                      label: 'units',
                      dense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) {
                      variants[i]['credits'] = double.tryParse(v.trim()) ?? 0;
                      syncTotals();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextFormField(
                    initialValue: '${variants[i]['credit_hours'] ?? 0}',
                    decoration: AppDesign.inputDecoration(
                      context,
                      label: 'credit hours',
                      dense: true,
                    ),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    onChanged: (v) {
                      variants[i]['credit_hours'] =
                          double.tryParse(v.trim()) ?? 0;
                      syncTotals();
                    },
                  ),
                ),
                IconButton(
                  tooltip: 'Remove this row',
                  icon: Icon(Icons.close, size: 16, color: scheme.error),
                  onPressed:
                      () => setDialogState(() {
                        variants.removeAt(i);
                        syncTotals();
                      }),
                ),
              ],
            ),
          ),
        if (variants.length == 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              'One row is the same as none — the client reads the totals above. '
              'Add the second way it is printed, or remove this.',
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
        const Divider(),
      ],
    );
  }

  Widget _scheduleEntryRow(
    List<dynamic> schedule,
    int ei,
    StateSetter setDialogState,
  ) {
    final entry = schedule[ei] as Map<String, dynamic>;
    final days = List<String>.from(entry['days'] ?? []);
    final hours = List<int>.from(
      (entry['hours'] ?? []).map(
        (h) => h is int ? h : int.tryParse(h.toString()) ?? 0,
      ),
    );
    final scheme = Theme.of(context).colorScheme;

    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.15),
        borderRadius: AppDesign.buttonBorderRadius(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                for (var di = 0; di < _dayLabels.length; di++)
                  Padding(
                    padding: const EdgeInsets.only(right: 2),
                    child: InkWell(
                      borderRadius: AppDesign.buttonBorderRadius(context),
                      onTap:
                          () => setDialogState(() {
                            final dv = _dayValues[di];
                            if (days.contains(dv)) {
                              days.remove(dv);
                            } else {
                              days.add(dv);
                            }
                            entry['days'] = days;
                          }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color:
                              days.contains(_dayValues[di])
                                  ? scheme.primary.withValues(alpha: 0.15)
                                  : Colors.transparent,
                          borderRadius: AppDesign.buttonBorderRadius(context),
                          border: Border.all(
                            color:
                                days.contains(_dayValues[di])
                                    ? scheme.primary.withValues(alpha: 0.5)
                                    : scheme.outline.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Text(
                          _dayLabels[di],
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color:
                                days.contains(_dayValues[di])
                                    ? scheme.primary
                                    : AppDesign.muted(context),
                          ),
                        ),
                      ),
                    ),
                  ),
                const Spacer(),
                InkWell(
                  onTap: () => setDialogState(() => schedule.removeAt(ei)),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: scheme.error.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 3,
              runSpacing: 3,
              children: [
                for (final h in _hourLabels.keys)
                  InkWell(
                    borderRadius: AppDesign.buttonBorderRadius(context),
                    onTap:
                        () => setDialogState(() {
                          if (hours.contains(h)) {
                            hours.remove(h);
                          } else {
                            hours.add(h);
                            hours.sort();
                          }
                          entry['hours'] = hours;
                        }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color:
                            hours.contains(h)
                                ? scheme.secondary.withValues(alpha: 0.15)
                                : Colors.transparent,
                        borderRadius: AppDesign.buttonBorderRadius(context),
                        border: Border.all(
                          color:
                              hours.contains(h)
                                  ? scheme.secondary.withValues(alpha: 0.5)
                                  : scheme.outline.withValues(alpha: 0.15),
                        ),
                      ),
                      child: Text(
                        _hourLabels[h]!,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color:
                              hours.contains(h)
                                  ? scheme.secondary
                                  : AppDesign.muted(context),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Whole units stay ints ("3", not "3.0") so Firestore data and every
  /// existing reader keep their shape; only true fractions store as doubles.
  static num _unitsValue(double v) => v == v.roundToDouble() ? v.toInt() : v;

  Future<void> _showCourseDialog({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final codeCtrl = TextEditingController(
      text: existing?['course_code']?.toString() ?? '',
    );
    final titleCtrl = TextEditingController(
      text: existing?['title']?.toString() ?? '',
    );
    final icCtrl = TextEditingController(
      text: existing?['instructor_in_charge']?.toString() ?? '',
    );
    final lecCtrl = TextEditingController(
      text: (existing?['lecture_credits'] ?? 0).toString(),
    );
    final pracCtrl = TextEditingController(
      text: (existing?['practical_credits'] ?? 0).toString(),
    );
    final totalCtrl = TextEditingController(
      text:
          (existing?['total_credits'] ??
                  existing?['credits'] ??
                  ((existing?['lecture_credits'] ?? 0) +
                      (existing?['practical_credits'] ?? 0)))
              .toString(),
    );

    final hoursCtrl = TextEditingController(
      text: (existing?['total_credit_hours'] ?? 0).toString(),
    );
    // Both ways the registrar prints this course. Empty means the ordinary
    // single-row case, where the two totals above say everything.
    final variants = <Map<String, dynamic>>[
      if (existing != null && existing['variants'] is List)
        for (final v in existing['variants'] as List)
          Map<String, dynamic>.from(v as Map),
    ];
    final comCodes = <int>[
      if (existing != null && existing['com_codes'] is List)
        for (final c in existing['com_codes'] as List) (c as num).toInt(),
    ];

    final sections = <Map<String, dynamic>>[];
    if (existing != null && existing['sections'] is List) {
      for (final s in existing['sections'] as List) {
        sections.add(Map<String, dynamic>.from(s as Map));
      }
    }

    ExamSchedule? midSem;
    ExamSchedule? endSem;
    if (existing?['mid_sem_exam'] != null) {
      try {
        midSem = ExamSchedule.fromJson(
          Map<String, dynamic>.from(existing!['mid_sem_exam'] as Map),
        );
      } catch (e) {
        SecureLogger.warning(
          'COURSE_ADMIN',
          'Failed to parse stored mid-sem exam',
          {'error': e.toString()},
        );
      }
    }
    if (existing?['end_sem_exam'] != null) {
      try {
        endSem = ExamSchedule.fromJson(
          Map<String, dynamic>.from(existing!['end_sem_exam'] as Map),
        );
      } catch (e) {
        SecureLogger.warning(
          'COURSE_ADMIN',
          'Failed to parse stored end-sem exam',
          {'error': e.toString()},
        );
      }
    }

    bool saving = false;

    await AppDialog.open<void>(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final scheme = Theme.of(ctx).colorScheme;
          final accent = scheme.primary;

          Widget field(
            String label,
            TextEditingController ctrl, {
            bool readOnly = false,
            TextInputType? keyboardType,
            List<String>? autocompleteOptions,
            ValueChanged<String>? onChanged,
          }) {
            if (autocompleteOptions != null && autocompleteOptions.isNotEmpty) {
              return Padding(
                padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
                child: Autocomplete<String>(
                  initialValue: ctrl.value,
                  optionsBuilder: (v) {
                    if (v.text.isEmpty) return const [];
                    final q = v.text.toLowerCase();
                    return autocompleteOptions
                        .where((n) => n.toLowerCase().contains(q))
                        .take(5);
                  },
                  onSelected: (v) => ctrl.text = v,
                  // Runs on every keystroke, so don't write the text or add a
                  // listener here: that resets the cursor and piles up
                  // listeners.
                  fieldViewBuilder: (_, textCtrl, focusNode, onSubmit) {
                    return TextField(
                      controller: textCtrl,
                      focusNode: focusNode,
                      onChanged: (v) => ctrl.text = v,
                      style: AppDesign.fieldText(context, size: 14),
                      decoration: AppDesign.inputDecoration(
                        ctx,
                        label: label,
                        hint: label,
                      ),
                    );
                  },
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
              child: TextField(
                controller: ctrl,
                readOnly: readOnly,
                keyboardType: keyboardType,
                onChanged: onChanged,
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  ctx,
                  label: label,
                  hint: label,
                ),
              ),
            );
          }

          Widget examPicker(
            String label,
            ExamSchedule? exam,
            ValueChanged<ExamSchedule?> onChanged,
            bool isMidSem,
          ) {
            final slots =
                isMidSem
                    ? [TimeSlot.MS1, TimeSlot.MS2, TimeSlot.MS3, TimeSlot.MS4]
                    : [TimeSlot.FN, TimeSlot.AN];
            return Padding(
              padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      if (exam != null)
                        IconButton(
                          icon: Icon(
                            Icons.clear_rounded,
                            size: 16,
                            color: scheme.error,
                          ),
                          onPressed:
                              () => setDialogState(() => onChanged(null)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
              borderRadius: AppDesign.borderRadiusSm,
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: exam?.date ?? DateTime.now(),
                              firstDate: DateTime(2024),
                              lastDate: DateTime(2030),
                            );
                            if (picked != null) {
                              setDialogState(
                                () => onChanged(
                                  ExamSchedule(
                                    date: picked,
                                    timeSlot: exam?.timeSlot ?? slots.first,
                                  ),
                                ),
                              );
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHighest.withValues(
                                alpha: 0.3,
                              ),
                              borderRadius: AppDesign.cardBorderRadius(context),
                              border: Border.all(
                                color: scheme.outline.withValues(alpha: 0.15),
                              ),
                            ),
                            child: Text(
                              exam != null
                                  ? '${exam.date.day}/${exam.date.month}/${exam.date.year}'
                                  : 'Pick date',
                              style: TextStyle(
                                fontSize: 13,
                                color:
                                    exam != null
                                        ? scheme.onSurface
                                        : scheme.onSurface.withValues(
                                          alpha: 0.38,
                                        ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      AppDropdown<TimeSlot>(
                        value: exam?.timeSlot ?? slots.first,
                        textStyle: TextStyle(fontSize: 13, color: scheme.onSurface),
                        items:
                            slots
                                .map(
                                  (s) => DropdownMenuItem(
                                    value: s,
                                    child: Text(
                                      '${s.name} (${TimeSlotInfo.getTimeSlotName(s, campus: _campusId)})',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                )
                                .toList(),
                        onChanged:
                            exam == null
                                ? null
                                : (v) {
                                  if (v != null) {
                                    setDialogState(
                                      () => onChanged(
                                        ExamSchedule(
                                          date: exam.date,
                                          timeSlot: v,
                                        ),
                                      ),
                                    );
                                  }
                                },
                      ),
                    ],
                  ),
                ],
              ),
            );
          }

          Widget sectionCard(int idx) {
            final s = sections[idx];
            final idCtrl = TextEditingController(
              text: s['sectionId']?.toString() ?? '',
            );
            final roomCtrl = TextEditingController(
              text: s['room']?.toString() ?? '',
            );
            final typeStr = s['type']?.toString() ?? 'SectionType.L';

            return Container(
              // Keyed to the section, so deleting one doesn't hand its
              // Autocomplete state (the instructor text) to the next card.
              key: ObjectKey(s),
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.2),
                borderRadius: AppDesign.cardBorderRadius(context),
                border: Border(
                  left: BorderSide(
                    color:
                        typeStr.contains('.P')
                            ? AppDesign.success(ctx)
                            : typeStr.contains('.T')
                            ? AppDesign.warning(ctx)
                            : AppDesign.info(ctx),
                    width: 3,
                  ),
                ),
              ),
              child: Material(
                type: MaterialType.transparency,
                child: Column(
                  children: [
                    Row(
                      children: [
                        SizedBox(
                          width: 60,
                          child: TextField(
                            controller: idCtrl,
                            style: AppDesign.fieldText(
                              context,
                              weight: FontWeight.w600,
                            ),
                            decoration: const InputDecoration(
                              hintText: 'L1',
                              isDense: true,
                              border: InputBorder.none,
                            ),
                            onChanged: (v) => s['sectionId'] = v,
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppDropdown<String>(
                          value: typeStr,
                          textStyle: TextStyle(fontSize: 12, color: scheme.onSurface),
                          items: const [
                            DropdownMenuItem(
                              value: 'SectionType.L',
                              child: Text('Lecture'),
                            ),
                            DropdownMenuItem(
                              value: 'SectionType.P',
                              child: Text('Practical'),
                            ),
                            DropdownMenuItem(
                              value: 'SectionType.T',
                              child: Text('Tutorial'),
                            ),
                          ],
                          onChanged: (v) => setDialogState(() => s['type'] = v),
                        ),
                        const Spacer(),
                        IconButton(
                          icon: Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: scheme.error,
                          ),
                          onPressed:
                              () => setDialogState(() => sections.removeAt(idx)),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(
                            minWidth: 28,
                            minHeight: 28,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Autocomplete<String>(
                      initialValue: TextEditingValue(
                        text: s['instructor']?.toString() ?? '',
                      ),
                      optionsBuilder: (v) {
                        if (v.text.isEmpty) return const [];
                        final q = v.text.toLowerCase();
                        return _professorNames
                            .where((n) => n.toLowerCase().contains(q))
                            .take(5);
                      },
                      onSelected: (v) => s['instructor'] = v,
                      // No writes or listeners here: see the note in field().
                      fieldViewBuilder: (_, tc, fn, __) {
                        return TextField(
                          controller: tc,
                          focusNode: fn,
                          onChanged: (v) => s['instructor'] = v,
                          style: AppDesign.fieldText(context, size: 14),
                          decoration: AppDesign.inputDecoration(
                            ctx,
                            hint: 'Instructor',
                            dense: true,
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: roomCtrl,
                      style: AppDesign.fieldText(context, size: 14),
                      decoration: AppDesign.inputDecoration(
                        ctx,
                        hint: 'Room',
                        dense: true,
                      ),
                      onChanged: (v) => s['room'] = v,
                    ),
                    _scheduleEditor(s, setDialogState),
                  ],
                ),
              ),
            );
          }

          return AppDialogFrame(
            title: isNew ? 'Add Course' : 'Edit Course',
            icon: isNew ? Icons.add_rounded : Icons.edit_rounded,
            content: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      field('Course Code', codeCtrl, readOnly: !isNew),
                      field('Course Title', titleCtrl),
                      field(
                        'Instructor-in-Charge',
                        icCtrl,
                        autocompleteOptions: _professorNames,
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: field(
                              'L',
                              lecCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) {
                                final l = double.tryParse(lecCtrl.text) ?? 0;
                                final p = double.tryParse(pracCtrl.text) ?? 0;
                                totalCtrl.text = '${_unitsValue(l + p)}';
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: field(
                              'P',
                              pracCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              onChanged: (_) {
                                final l = double.tryParse(lecCtrl.text) ?? 0;
                                final p = double.tryParse(pracCtrl.text) ?? 0;
                                totalCtrl.text = '${_unitsValue(l + p)}';
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: field(
                              'Total (U)',
                              totalCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Contact hours, not units x 3. 0 where the booklet
                          // publishes none.
                          Expanded(
                            child: field(
                              'CH',
                              hoursCtrl,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                            ),
                          ),
                        ],
                      ),
                      _variantEditor(
                        ctx,
                        setDialogState,
                        variants,
                        comCodes,
                        totalCtrl,
                        hoursCtrl,
                      ),
                      examPicker('Mid-Sem Exam', midSem, (v) {
                        midSem = v;
                      }, true),
                      examPicker('End-Sem Exam', endSem, (v) {
                        endSem = v;
                      }, false),
                      const Divider(),
                      Row(
                        children: [
                          Text(
                            'Sections',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: scheme.onSurface,
                            ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            icon: Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: accent,
                            ),
                            label: Text(
                              'Add',
                              style: TextStyle(fontSize: 12, color: accent),
                            ),
                            onPressed:
                                () => setDialogState(
                                  () => sections.add({
                                    'sectionId': '',
                                    'type': 'SectionType.L',
                                    'instructor': '',
                                    'room': '',
                                    'schedule': [],
                                  }),
                                ),
                          ),
                        ],
                      ),
                      for (var i = 0; i < sections.length; i++) sectionCard(i),
                    ],
                  ),
            actions: [
                    if (!isNew)
                      AppButton(
                        label: 'Delete',
                        icon: Icons.delete_outline_rounded,
                        variant: AppButtonVariant.danger,
                        onTap:
                            saving
                                ? null
                                : () async {
                                  final confirm = await AppDialog.confirm(
                                    context: ctx,
                                    title: 'Delete Course',
                                    message:
                                        'Delete ${codeCtrl.text}? This cannot be undone.',
                                    isDangerous: true,
                                  );
                                  if (confirm && ctx.mounted) {
                                    try {
                                      await _crud.deleteCourse(
                                        _campusId,
                                        existing['docId'],
                                        batch: _batch,
                                      );
                                      ToastService.showSuccess(
                                        'Course deleted',
                                      );
                                      if (ctx.mounted) {
                                        Navigator.pop(ctx);
                                      }
                                      _loadCourses();
                                    } catch (e) {
                                      ToastService.showError('Delete failed');
                                    }
                                  }
                                },
                      ),
                    AppButton(
                      label: 'Cancel',
                      variant: AppButtonVariant.ghost,
                      onTap: saving ? null : () => Navigator.pop(ctx),
                    ),
                    AppButton(
                      label: 'Save',
                      icon: Icons.check_rounded,
                      isLoading: saving,
                      onTap:
                          saving
                              ? null
                              : () async {
                                final code = codeCtrl.text.trim();
                                if (code.isEmpty) {
                                  ToastService.showError(
                                    'Course code is required',
                                  );
                                  return;
                                }
                                setDialogState(() => saving = true);
                                try {
                                  final docId =
                                      isNew ? _docId(code) : existing['docId'];
                                  final lec =
                                      double.tryParse(lecCtrl.text) ?? 0;
                                  final prac =
                                      double.tryParse(pracCtrl.text) ?? 0;
                                  final total =
                                      double.tryParse(totalCtrl.text) ??
                                      (lec + prac);
                                  final hours =
                                      double.tryParse(hoursCtrl.text) ?? 0;
                                  final ic = icCtrl.text.trim();
                                  await _crud.saveCourse(
                                    _campusId,
                                    batch: _batch,
                                    docId: docId,
                                    timetableData: {
                                      'sections': sections,
                                      'mid_sem_exam': midSem?.toJson(),
                                      'end_sem_exam': endSem?.toJson(),
                                      'lecture_credits': _unitsValue(lec),
                                      'practical_credits': _unitsValue(prac),
                                      // Persist U so the client shows the real
                                      // unit count, not a recomputed L + P.
                                      'total_credits': _unitsValue(total),
                                      'total_credit_hours': _unitsValue(hours),
                                      'com_codes': comCodes,
                                      // Left out for ordinary courses, matching
                                      // the uploader.
                                      if (variants.isNotEmpty)
                                        'variants': variants,
                                      if (ic.isNotEmpty)
                                        'instructor_in_charge': ic,
                                    },
                                    masterData: {
                                      'course_code': code,
                                      'title': titleCtrl.text.trim(),
                                      'credits': _unitsValue(total),
                                      'credit_hours': _unitsValue(hours),
                                      'type': 'Normal',
                                      if (ic.isNotEmpty)
                                        'instructor_in_charge': ic,
                                    },
                                  );
                                  ToastService.showSuccess('Course saved');
                                  if (ctx.mounted) Navigator.pop(ctx);
                                  _loadCourses();
                                } catch (e) {
                                  ToastService.showError('Save failed: $e');
                                } finally {
                                  if (ctx.mounted) {
                                    setDialogState(() => saving = false);
                                  }
                                }
                              },
                    ),
                  ],
          );
        },
      ),
    );

    codeCtrl.dispose();
    titleCtrl.dispose();
    icCtrl.dispose();
    lecCtrl.dispose();
    pracCtrl.dispose();
    totalCtrl.dispose();
    hoursCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!(widget.isAdminForTest ?? AdminService().isAdmin)) {
      return Scaffold(
        appBar: AppDesign.appBar(context, title: 'Course Management'),
        body: const Center(child: Text('Admin access required')),
      );
    }

    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;

    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Course Management'),
      floatingActionButton: _batch != null && !_hasOwn ? null : FloatingActionButton(
        elevation: 2,
        focusElevation: 2,
        hoverElevation: 3,
        backgroundColor: accent,
        onPressed: () => _showCourseDialog(),
        child: Icon(Icons.add_rounded, color: scheme.onPrimary),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(AppDesign.spacingMd),
            child: Row(
              children: [
                InkWell(
                  onTap: _switchCampus,
                  borderRadius: AppDesign.buttonBorderRadius(context),
                  child: _badge(context, _campusLabels[_campusId]!, accent),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppSearchField(
                    controller: _searchController,
                    hint: 'Search courses...',
                    onChanged: _onSearchChanged,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppDesign.spacingMd, 0, AppDesign.spacingMd, AppDesign.spacingSm),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('Students'),
                AppDropdown<int?>(
                  value: _batch,
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Everyone (shared)')),
                    for (final e in curriculumBatchLabels.entries)
                      DropdownMenuItem(value: e.key, child: Text('Joined ${e.value}')),
                  ],
                  onChanged: _switchingOwn
                      ? null
                      : (v) {
                          setState(() => _batch = v);
                          _loadCourses();
                        },
                ),
                if (_batch != null && _hasOwn)
                  AppButton(
                    label: 'Use the shared one',
                    variant: AppButtonVariant.ghost,
                    isLoading: _switchingOwn,
                    onTap: _switchingOwn ? null : () => _setOwn(false),
                  ),
              ],
            ),
            ),
          ),
          if (_loading)
            const Expanded(child: GenericListSkeleton())
          else if (_batch != null && !_hasOwn)
            Expanded(
              child: EmptyStateWidget(
                icon: Icons.groups_outlined,
                title: 'Using the shared timetable',
                subtitle: 'Students who joined in ${curriculumBatchLabels[_batch]} '
                    'see the same timetable as everyone else.',
                actionLabel: 'Make a separate timetable',
                actionIcon: Icons.copy_rounded,
                onAction: _switchingOwn ? null : () => _setOwn(true),
              ),
            )
          else if (_courses.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'No courses found',
                  style: TextStyle(color: AppDesign.muted(context)),
                ),
              ),
            )
          else
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDesign.spacingMd,
                ),
                itemCount: _courses.length,
                itemBuilder: (_, i) {
                  final c = _courses[i];
                  final code = c['course_code']?.toString() ?? '';
                  final title = c['title']?.toString() ?? '';
                  final secsList = (c['sections'] as List?) ?? [];
                  final lSec =
                      secsList
                          .where(
                            (s) => s['type']?.toString().contains('.L') ?? true,
                          )
                          .length;
                  final pSec =
                      secsList
                          .where(
                            (s) =>
                                s['type']?.toString().contains('.P') ?? false,
                          )
                          .length;
                  final tSec =
                      secsList
                          .where(
                            (s) =>
                                s['type']?.toString().contains('.T') ?? false,
                          )
                          .length;
                  final lec = c['lecture_credits'] ?? 0;
                  final prac = c['practical_credits'] ?? 0;
                  final total =
                      c['total_credits'] ?? c['credits'] ?? (lec + prac);

                  return Card(
                    elevation: 0,
                    surfaceTintColor: Colors.transparent,
                    margin: const EdgeInsets.only(bottom: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: AppDesign.cardBorderRadius(context),
                      side: BorderSide(
                        color: scheme.outline.withValues(alpha: 0.12),
                      ),
                    ),
                    child: InkWell(
                      borderRadius: AppDesign.cardBorderRadius(context),
                      onTap: () => _showCourseDialog(existing: c),
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(color: accent, width: 3),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  code,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: scheme.onSurface,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                if (lSec > 0)
                                  _badge(
                                    context,
                                    'L:$lSec sec',
                                    AppDesign.info(context),
                                  ),
                                if (tSec > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: _badge(
                                      context,
                                      'T:$tSec sec',
                                      AppDesign.warning(context),
                                    ),
                                  ),
                                if (pSec > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: _badge(
                                      context,
                                      'P:$pSec sec',
                                      AppDesign.success(context),
                                    ),
                                  ),
                                const Spacer(),
                                if (lec > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: _badge(
                                      context,
                                      'L:$lec',
                                      AppDesign.info(context),
                                    ),
                                  ),
                                if (prac > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(left: 4),
                                    child: _badge(
                                      context,
                                      'P:$prac',
                                      AppDesign.success(context),
                                    ),
                                  ),
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: _badge(
                                    context,
                                    'U:$total',
                                    AppDesign.warning(context),
                                  ),
                                ),
                              ],
                            ),
                            if (title.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Text(
                                  title,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: scheme.onSurface.withValues(
                                      alpha: AppDesign.opacityMedium,
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}

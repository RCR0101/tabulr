import 'package:flutter/material.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../services/data/professor_service.dart';
import '../../models/calendar_event.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_dialog.dart';
import '../../widgets/common/app_button.dart';
import '../../widgets/common/app_dropdown.dart';
import 'calendar_blocks.dart';

class AddEventDialog extends StatefulWidget {
  final ProfessorService professorService;
  final Timetable? selectedTimetable;
  final List<CalendarEvent> existingEvents;
  final DayOfWeek initialDay;

  /// Hour 1 is 8 AM. Null starts at the day's first free hour from 9.
  final int? initialHour;

  /// The event to change, or null to add one.
  final CalendarEvent? editing;

  const AddEventDialog({super.key,
    required this.professorService,
    required this.initialDay,
    this.initialHour,
    this.editing,
    this.selectedTimetable,
    required this.existingEvents,
  });

  @override
  State<AddEventDialog> createState() => _AddEventDialogState();
}

class _AddEventDialogState extends State<AddEventDialog> {
  // 'custom' or 'prof_meeting'
  late String _eventType = widget.editing?.type ?? 'custom';
  late final _titleController = TextEditingController(text: widget.editing?.title);
  late final _descController = TextEditingController(text: widget.editing?.description);
  late final _profSearchController = TextEditingController(text: widget.editing?.professorName);

  late DayOfWeek _selectedDay = widget.initialDay;
  late TimeOfDay _startTime = widget.editing?.startTime ??
      TimeOfDay(hour: (widget.editing?.hour ?? widget.initialHour ?? _firstFreeHour()) + 7, minute: 0);
  late TimeOfDay _endTime = widget.editing?.endTime ??
      TimeOfDay(hour: _startTime.hour + (widget.editing?.durationHours ?? 1), minute: 0);

  int _firstFreeHour() {
    final taken = {
      for (final s in widget.selectedTimetable?.selectedSections ?? const <SelectedSection>[])
        for (final e in s.section.schedule)
          if (e.days.contains(widget.initialDay)) ...e.hours,
      for (final e in widget.existingEvents)
        if (e.day == widget.initialDay) ...e.occupiedHours,
    };
    return [for (var h = 2; h <= 12; h++) h].where((h) => !taken.contains(h)).firstOrNull ?? 2;
  }

  Professor? _selectedProfessor;
  List<Professor> _profResults = [];

  @override
  void initState() {
    super.initState();
    // Only this dialog's search needs the directory, so it loads here.
    widget.professorService.addListener(_directoryChanged);
    if (_eventType == 'prof_meeting') {
      _pickEdited();
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => widget.professorService.loadProfessors(),
      );
    }
  }

  void _pickEdited() {
    final id = widget.editing?.professorId;
    if (id == null) return;
    _selectedProfessor ??= widget.professorService.cachedProfessors
        .where((p) => p.id == id)
        .firstOrNull;
  }

  void _directoryChanged() {
    if (!mounted) return;
    _pickEdited();
    // A name typed while it was loading gets its answer now. One that was
    // picked is left alone.
    final typed = _profSearchController.text;
    if (_selectedProfessor?.name != typed) _searchProfs(typed);
    setState(() {});
  }

  @override
  void dispose() {
    widget.professorService.removeListener(_directoryChanged);
    _titleController.dispose();
    _descController.dispose();
    _profSearchController.dispose();
    super.dispose();
  }

  void _searchProfs(String query) {
    if (query.length < 2) {
      setState(() => _profResults = []);
      return;
    }
    final q = query.toLowerCase();
    final all = widget.professorService.cachedProfessors;
    setState(() {
      _profResults =
          all.where((p) => p.name.toLowerCase().contains(q)).take(8).toList();
    });
  }

  List<ProfessorScheduleEntry> _profScheduleForDay(
    Professor prof,
    DayOfWeek day,
  ) {
    final dayStr = 'DayOfWeek.${day.name}';
    return prof.schedule.where((s) => s.days.contains(dayStr)).toList();
  }

  String? _clashReason() {
    final startSlot = timeToSlotHour(_startTime);
    final span = slotSpanFromTimes(_startTime, _endTime);
    final hours = List.generate(span, (i) => startSlot + i);

    if (widget.selectedTimetable != null) {
      for (final sel in widget.selectedTimetable!.selectedSections) {
        for (final entry in sel.section.schedule) {
          if (entry.days.contains(_selectedDay)) {
            for (final h in hours) {
              if (entry.hours.contains(h)) {
                return 'Clashes with ${sel.courseCode} in your timetable';
              }
            }
          }
        }
      }
    }

    for (final event in widget.existingEvents) {
      if (event.day == _selectedDay) {
        for (final h in hours) {
          if (event.occupiedHours.contains(h)) {
            return 'Clashes with "${event.title}"';
          }
        }
      }
    }

    if (_eventType == 'prof_meeting' && _selectedProfessor != null) {
      final profEntries = _profScheduleForDay(
        _selectedProfessor!,
        _selectedDay,
      );
      for (final entry in profEntries) {
        for (final h in hours) {
          if (entry.hours.contains(h)) {
            return '${_selectedProfessor!.name} has a class (${entry.courseCode}) at this time';
          }
        }
      }
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final clashMsg = _clashReason();

    return AppDialogFrame(
      title: widget.editing == null ? 'Add an event' : 'Edit this event',
      subtitle: 'Repeats every week on your calendar',
      icon: Icons.event_available_outlined,
      content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Event type
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'custom',
                    label: Text('Custom'),
                    icon: Icon(Icons.event),
                  ),
                  ButtonSegment(
                    value: 'prof_meeting',
                    label: Text('Meet a professor'),
                    icon: Icon(Icons.person),
                  ),
                ],
                selected: {_eventType},
                onSelectionChanged: (val) {
                  if (val.first == 'prof_meeting') {
                    widget.professorService.loadProfessors();
                  }
                  setState(() {
                    _eventType = val.first;
                    if (_eventType == 'prof_meeting') {
                      _titleController.text = '';
                    }
                  });
                },
              ),
              const SizedBox(height: AppDesign.spacingMd),

              if (_eventType == 'prof_meeting') ...[
                TextField(
                  key: const ValueKey('professor'),
                  controller: _profSearchController,
                  style: AppDesign.fieldText(context, size: 14),
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Search faculty',
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: _searchProfs,
                ),
                if (widget.professorService.cachedProfessors.isEmpty &&
                    (widget.professorService.isLoading ||
                        widget.professorService.error != null))
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      widget.professorService.isLoading
                          ? 'Loading faculty…'
                          : widget.professorService.error!,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                if (_profResults.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Column(
                      children: [
                        for (final prof in _profResults.take(4))
                          AppDialogOption(
                            title: prof.name,
                            subtitle: prof.chamber,
                            onTap:
                                () => setState(() {
                                  _selectedProfessor = prof;
                                  _profSearchController.text = prof.name;
                                  _profResults = [];
                                  _titleController.text =
                                      'Meeting with ${prof.name}';
                                }),
                          ),
                      ],
                    ),
                  ),
                if (_selectedProfessor != null) ...[
                  const SizedBox(height: 12),
                  _buildProfScheduleInfo(theme),
                ],
                const SizedBox(height: 12),
              ],

              // Keys: a screen reader's one-line box can't turn into a taller one.
              TextField(
                key: const ValueKey('title'),
                controller: _titleController,
                onChanged: (_) => setState(() {}), // turns Add on
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Event title',
                ),
              ),
              const SizedBox(height: 12),

              if (_eventType == 'custom')
                TextField(
                  key: const ValueKey('description'),
                  controller: _descController,
                  style: AppDesign.fieldText(context, size: 14),
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Description (optional)',
                  ),
                  maxLines: 2,
                ),
              if (_eventType == 'custom') const SizedBox(height: 12),

              // Day picker
              AppDropdown<DayOfWeek>(
                isExpanded: true,
                value: _selectedDay,
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Day',
                  dense: true,
                ),
                items:
                    DayOfWeek.values.map((d) {
                      return DropdownMenuItem(
                        value: d,
                        child: Text(getDayName(d)),
                      );
                    }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedDay = val);
                },
              ),
              const SizedBox(height: 12),

              Row(
                children: [
                  Expanded(
                    child: TimeTile(
                      label: 'Start time',
                      time: _startTime,
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _startTime,
                        );
                        if (picked != null) {
                          setState(() {
                            _startTime = picked;
                            // Auto-advance end if it's before start
                            if (_endTime.hour * 60 + _endTime.minute <=
                                picked.hour * 60 + picked.minute) {
                              _endTime =
                                  picked.hour < 23
                                      ? picked.replacing(hour: picked.hour + 1)
                                      : const TimeOfDay(hour: 23, minute: 59);
                            }
                          });
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TimeTile(
                      label: 'End time',
                      time: _endTime,
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: _endTime,
                        );
                        if (picked != null) {
                          setState(() => _endTime = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),

              if (_endTime.hour * 60 + _endTime.minute <=
                  _startTime.hour * 60 + _startTime.minute) ...[
                const SizedBox(height: AppDesign.spacingSm),
                Text(
                  'End time must be after start time',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppDesign.danger(context),
                  ),
                ),
              ],

              if (clashMsg != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(AppDesign.spacingSm),
                  decoration: BoxDecoration(
                    color: AppDesign.warning(context).withValues(alpha: 0.1),
                    borderRadius: AppDesign.borderRadiusSm,
                    border: Border.all(
                      color: AppDesign.warning(context).withValues(alpha: 0.3),
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.warning_amber,
                        color: AppDesign.warning(context),
                        size: 18,
                      ),
                      const SizedBox(width: AppDesign.spacingSm),
                      Expanded(
                        child: Text(
                          clashMsg,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppDesign.warning(context),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        AppButton(
          label: widget.editing == null ? 'Add' : 'Save',
          onTap:
              _titleController.text.trim().isEmpty ||
                      (_endTime.hour * 60 + _endTime.minute <=
                          _startTime.hour * 60 + _startTime.minute)
                  ? null
                  : () {
                    final startSlot = timeToSlotHour(_startTime);
                    final span = slotSpanFromTimes(_startTime, _endTime);
                    final event = CalendarEvent(
                      id: widget.editing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
                      title: _titleController.text.trim(),
                      description:
                          _descController.text.trim().isNotEmpty
                              ? _descController.text.trim()
                              : null,
                      type: _eventType,
                      professorId: _selectedProfessor?.id ?? widget.editing?.professorId,
                      professorName: _selectedProfessor?.name ?? widget.editing?.professorName,
                      day: _selectedDay,
                      hour: startSlot.clamp(1, 12),
                      durationHours: span,
                      startTime: _startTime,
                      endTime: _endTime,
                    );
                    Navigator.pop(context, event);
                  },
        ),
      ],
    );
  }

  Widget _buildProfScheduleInfo(ThemeData theme) {
    final prof = _selectedProfessor!;
    final dayEntries = _profScheduleForDay(prof, _selectedDay);

    if (dayEntries.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppDesign.success(context).withValues(alpha: 0.1),
          borderRadius: AppDesign.borderRadiusSm,
        ),
        child: Row(
          children: [
            Icon(
              Icons.check_circle,
              color: AppDesign.success(context),
              size: 18,
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Text(
              '${prof.name} has no classes on ${dayFullName(_selectedDay)}',
              style: TextStyle(fontSize: 12, color: AppDesign.success(context)),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: AppDesign.borderRadiusSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${prof.name}\'s classes on ${dayFullName(_selectedDay)}:',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          ...dayEntries.map(
            (entry) => Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '${entry.courseCode} (${entry.sectionId}), ${entry.hourRangeString}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

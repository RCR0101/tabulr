import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/course.dart';
import '../../models/timetable_constraints.dart' show TimeAvoidance;
import '../../services/core/timetable_generator_controller.dart';
import '../../utils/datetime_utils.dart';
import '../common/app_button.dart';
import '../common/guided_steps.dart';

/// Three questions that are enough to make timetables, before the full form.
/// Everything they set is in the form too.
class QuickQuestions extends StatefulWidget {
  const QuickQuestions({
    super.key,
    required this.controller,
    required this.fromTimetable,
    required this.addCompulsory,
    required this.onFinish,
    required this.onShowAll,
  });

  final TimetableGeneratorController controller;

  /// Courses on the open timetable, offered as the first answer.
  final List<String> fromTimetable;
  final Future<void> Function() addCompulsory;
  final VoidCallback onFinish, onShowAll;

  @override
  State<QuickQuestions> createState() => _QuickQuestionsState();
}

enum _Ask { courses, start, dayOff }

class _QuickQuestionsState extends State<QuickQuestions> {
  /// Fixed as it opens: a semester plan brings its own courses.
  late final _asks = [
    if (widget.controller.mandatoryCourses.isEmpty) _Ask.courses,
    _Ask.start,
    _Ask.dayOff,
  ];
  /// Kept from the start: once chosen, the form no longer offers them.
  late final _mine = widget.fromTimetable;
  int _at = 0;
  bool _busy = false;

  void _next() {
    if (_at == _asks.length - 1) {
      widget.onFinish();
    } else {
      setState(() => _at++);
    }
  }

  Future<void> _compulsory() async {
    setState(() => _busy = true);
    await widget.addCompulsory();
    if (!mounted) return;
    setState(() => _busy = false);
    // Closed without choosing a branch, or nothing was found: ask again.
    if (widget.controller.mandatoryCourses.isNotEmpty) _next();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: GuidedSteps(
          progress: [
            for (var i = 0; i < _asks.length; i++)
              i <= _at ? scheme.primary : GuidedSteps.waiting(context),
          ],
          progressLabel: 'Question ${_at + 1} of ${_asks.length}',
          step: _at,
          actions: _at == 0
              ? AppButton(
                  label: 'Show all options',
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onTap: _busy ? null : widget.onShowAll,
                )
              : StepButtons(
                  AppButton(
                    label: 'Back',
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onTap: () => setState(() => _at--),
                  ),
                  AppButton(
                    label: 'Show all options',
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onTap: widget.onShowAll,
                  ),
                ),
          child: switch (_asks[_at]) {
            _Ask.courses => _courses(),
            _Ask.start => _start(),
            _Ask.dayOff => _dayOff(),
          },
        ),
      ),
    );
  }

  Widget _question(String title, String under, List<Widget> answers) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StepHeading(title, under: under),
      const SizedBox(height: 20),
      ...answers,
    ],
  );

  Widget _courses() {
    final mine = _mine;
    return _question('Which courses?', 'You can add more later.', [
      if (mine.isNotEmpty)
        ChoiceCard(
          title: 'The ${mine.length == 1 ? 'course' : '${mine.length} courses'} on my timetable',
          detail: mine.join(', '),
          strong: true,
          onTap: () {
            if (_busy) return;
            // Coming back to change the answer replaces it.
            widget.controller
              ..clearCourses(mandatory: true)
              ..addMandatoryCourses(mine);
            _next();
          },
        ),
      ChoiceCard(
        title: 'My compulsory courses',
        detail: 'Pick your branch and semester',
        strong: mine.isEmpty,
        trailing: _busy
            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : null,
        onTap: () {
          if (_busy) return;
          widget.controller.clearCourses(mandatory: true);
          _compulsory();
        },
      ),
      ChoiceCard(
        title: "I'll pick them myself",
        detail: 'Search every course running this semester',
        onTap: () {
          if (!_busy) widget.onShowAll();
        },
      ),
    ]);
  }

  Widget _start() => _question('How early can you start?', 'Tabulr avoids earlier classes where it can.', [
    for (final (slot, label) in const [
      (null, '8 AM is fine'),
      (2, 'Not before 9 AM'),
      (3, 'Not before 10 AM'),
    ])
      ChoiceCard(
        title: label,
        onTap: () {
          widget.controller.earliestStartSlot = slot;
          _next();
        },
      ),
  ]);

  /// From 1 PM. Answering again takes the last answer back.
  void _fridayAfternoon(bool free) {
    final c = widget.controller;
    final hours = ScheduleConstants.classHours.where((h) => h >= 6).toList();
    final at = c.avoidTimes.indexWhere((a) => a.day == DayOfWeek.F && listEquals(a.hours, hours));
    if (at >= 0 && !free) c.removeTimeAvoidance(at);
    if (at < 0 && free) c.addTimeAvoidance(TimeAvoidance(day: DayOfWeek.F, hours: hours));
  }

  Widget _dayOff() => _question('Want time off?', 'Weeks with that time free rank higher.', [
    ChoiceCard(
      title: "Doesn't matter",
      onTap: () {
        _fridayAfternoon(false);
        widget.controller.clearFreeDayPreference();
        _next();
      },
    ),
    ChoiceCard(
      title: 'Friday afternoon',
      onTap: () {
        widget.controller.clearFreeDayPreference();
        _fridayAfternoon(true);
        _next();
      },
    ),
    for (final day in const [DayOfWeek.S, DayOfWeek.F, DayOfWeek.M])
      ChoiceCard(
        title: getDayName(day),
        onTap: () {
          _fridayAfternoon(false);
          widget.controller
            ..clearFreeDayPreference()
            ..toggleFreeDayPreference(day);
          _next();
        },
      ),
  ]);
}

import '../utils/page_info_helper.dart';

import 'package:flutter/material.dart';

import '../models/course.dart';
import '../models/elective_pool.dart';
import '../services/data/campus_service.dart';
import '../services/data/courses_master_service.dart';
import '../utils/course_utils.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/empty_state_widget.dart';
import 'course_screen.dart';

/// Shortlisted electives side by side.
class ElectiveShortlistScreen extends StatefulWidget {
  const ElectiveShortlistScreen({
    super.key,
    required this.courses,
    required this.notRunning,
    required this.poolOf,
    required this.blockedBy,
    this.besideWeek = true,
    required this.onRemove,
    required this.onFind,
    this.basis = CreditBasis.units,
  });

  /// The ones running this semester.
  final List<Course> courses;

  /// Codes of the rest.
  final List<String> notRunning;

  /// Null while its pool isn't known.
  final ElectivePool? Function(Course course) poolOf;

  /// Why a course can't be taken, or null when it can.
  final String? Function(Course course) blockedBy;

  /// Whether [blockedBy] knows a timetable, or only the core courses.
  final bool besideWeek;
  final void Function(String courseCode) onRemove;

  /// Done once the finder closes, since a week may have been used there.
  final Future<void> Function() onFind;
  final CreditBasis basis;

  @override
  State<ElectiveShortlistScreen> createState() =>
      _ElectiveShortlistScreenState();
}

class _ElectiveShortlistScreenState extends State<ElectiveShortlistScreen> {
  late final List<Course> _courses = [...widget.courses];
  late final List<String> _notRunning = [...widget.notRunning];

  void _remove(String code) {
    setState(() {
      _courses.removeWhere((c) => c.courseCode == code);
      _notRunning.remove(code);
    });
    widget.onRemove(code);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(context, title: 'Shortlist',
          actions: [PageInfoHelper.infoButton(context, PageInfoHelper.shortlist)]),
      body: SafeArea(
        child: _courses.isEmpty && _notRunning.isEmpty
            ? const EmptyStateWidget(
                icon: Icons.star_outline_rounded,
                title: 'Nothing shortlisted yet',
                subtitle: 'Tap the star on an elective to compare it here.',
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (_courses.isNotEmpty) _buildTable(context),
                          if (_notRunning.isNotEmpty) _buildNotRunning(context),
                        ],
                      ),
                    ),
                  ),
                  if (_courses.isNotEmpty) _buildFindBar(context),
                ],
              ),
      ),
    );
  }

  Widget _buildFindBar(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Align(
        alignment: Alignment.centerRight,
        child: AppButton(
          label: 'Find weeks with these',
          icon: Icons.auto_awesome_mosaic_outlined,
          onTap: () async {
            await widget.onFind();
            if (mounted) setState(() {});
          },
        ),
      ),
    ),
  );

  Course? _left, _right;
  int _first = 0;

  Widget _buildTable(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final fields = <String, Widget Function(Course)>{
      widget.besideWeek ? 'Your week' : 'Your cores': (c) =>
          _buildFit(context, c),
      'Counts as': (c) {
        final pool = widget.poolOf(c);
        return Text(pool == null ? '—' : '${pool.label} (${pool.short})');
      },
      'Load': (c) => Text(_load(c)),
      'Classes': (c) => Text(_classes(c)),
      'Midsem': (c) => Text(_exam(c.midSemExam)),
      'Compre': (c) => Text(_exam(c.endSemExam)),
      'In charge': (c) {
        final who = CourseUtils.getInstructorInCharge(c);
        return Text(who.isEmpty ? 'Not listed' : who);
      },
    };
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final slots = ((box.maxWidth - 112 * scale) / (205 * scale)).floor();
          if (slots < 2) {
            final a = _courses.contains(_left)
                ? _left!
                : _courses.firstWhere(
                    (c) => c != _right,
                    orElse: () => _courses.first,
                  );
            final b = _courses.contains(_right) && a != _right
                ? _right
                : _courses.where((c) => c != a).firstOrNull;
            final pair = [a, if (b != null) b];
            final stacked = box.maxWidth < 260 * scale;
            Widget values(
              Widget Function(Course) render, {
              bool header = false,
            }) => stacked
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 10,
                    children: [
                      for (final c in pair) ...[
                        if (!header && pair.length > 1)
                          Text(c.courseCode, style: theme.textTheme.labelLarge),
                        render(c),
                      ],
                    ],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 14,
                    children: [
                      for (final c in pair) Expanded(child: render(c)),
                    ],
                  );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                values(
                  (c) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_courses.length > 2) ...[
                        AppDropdown<Course>(
                          value: c,
                          isExpanded: true,
                          height: 44,
                          items: [
                            for (final option in _courses)
                              if (option == c || !pair.contains(option))
                                DropdownMenuItem(
                                  value: option,
                                  child: Text(option.courseCode),
                                ),
                          ],
                          onChanged: (option) => setState(() {
                            _left = c == a ? option : a;
                            _right = c == b ? option : b;
                          }),
                        ),
                        const SizedBox(height: 6),
                      ],
                      _buildHead(context, c, showCode: _courses.length <= 2),
                    ],
                  ),
                  header: true,
                ),
                for (final e in fields.entries) ...[
                  const Divider(height: 24),
                  Text(
                    e.key,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  values(e.value),
                ],
              ],
            );
          }
          // Page whole columns so the criteria remain visible at every width.
          final first = _first.clamp(0, (_courses.length - 1) ~/ slots * slots);
          final columns = _courses.skip(first).take(slots).toList();
          Widget cell(Widget child) => Padding(
            padding: const EdgeInsets.fromLTRB(0, 10, 16, 10),
            child: child,
          );
          return Column(
            children: [
              if (_courses.length > slots)
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Previous courses',
                      onPressed: first == 0
                          ? null
                          : () => setState(() => _first = first - slots),
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      '${first + 1}–${first + columns.length} of ${_courses.length}',
                    ),
                    IconButton(
                      tooltip: 'Next courses',
                      onPressed: first + slots >= _courses.length
                          ? null
                          : () => setState(() => _first = first + slots),
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              Table(
                columnWidths: {0: FixedColumnWidth(112 * scale)},
                border: TableBorder(
                  horizontalInside: BorderSide(color: scheme.outlineVariant),
                ),
                children: [
                  TableRow(
                    children: [
                      const SizedBox.shrink(),
                      for (final c in columns) cell(_buildHead(context, c)),
                    ],
                  ),
                  for (final e in fields.entries)
                    TableRow(
                      children: [
                        cell(
                          Text(
                            e.key,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        for (final c in columns) cell(e.value(c)),
                      ],
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHead(BuildContext context, Course c, {bool showCode = true}) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (Course.usableTitle(c.courseCode, c.courseTitle) case final title?) ...[
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
        ],
        if (showCode)
          Text(
            c.courseCode,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        Wrap(
          children: [
            IconButton(
              onPressed: () => _remove(c.courseCode),
              tooltip: 'Remove ${c.courseCode} from shortlist',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.star_rounded,
                size: 20,
                color: theme.colorScheme.primary,
              ),
            ),
            IconButton(
              onPressed: () => CourseScreen.open(context, c.courseCode),
              tooltip: 'About ${c.courseCode}',
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.info_outline_rounded, size: 18),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildFit(BuildContext context, Course c) {
    final reason = widget.blockedBy(c);
    final color =
        reason == null ? AppDesign.success(context) : AppDesign.warning(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          reason == null
              ? Icons.check_circle_outline
              : Icons.event_busy_outlined,
          size: 16,
          color: color,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            reason ?? (widget.besideWeek ? 'Fits' : 'Fits your core courses'),
            style: TextStyle(fontSize: 13, color: color),
          ),
        ),
      ],
    );
  }

  Widget _buildNotRunning(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Not running this semester',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final code in _notRunning)
              InputChip(
                label: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(code),
                    if (CoursesMasterService().getTitle(code) case final title
                        when title != code)
                      Text(
                        title,
                        style: Theme.of(context).textTheme.bodySmall,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                  ],
                ),
                deleteButtonTooltipMessage: 'Remove $code from shortlist',
                onDeleted: () => _remove(code),
              ),
          ],
        ),
      ],
    ),
  );

  String _load(Course c) {
    final v = c.variantOn(widget.basis) ?? c.variants.first;
    final shown = wholeOrDecimal(v.amount);
    return v.isInHours ? '$shown credit hours' : '$shown units';
  }

  static String _classes(Course c) {
    final lines = <String>[];
    for (final (type, one, many) in const [
      (SectionType.L, 'lecture', 'lectures'),
      (SectionType.T, 'tutorial', 'tutorials'),
      (SectionType.P, 'lab', 'labs'),
    ]) {
      final sections = c.sections.where((s) => s.type == type).toList();
      if (sections.isEmpty) continue;
      if (sections.length > 2) {
        lines.add('Choice of ${sections.length} $many');
        continue;
      }
      for (final s in sections) {
        final times = TimeSlotInfo.compactSchedule(s.schedule, longDays: true);
        lines.add(
          '${one[0].toUpperCase()}${one.substring(1)}: '
          '${times.isEmpty ? 'no fixed time' : times}',
        );
      }
    }
    return lines.isEmpty ? 'No fixed time' : lines.join('\n');
  }

  static String _exam(ExamSchedule? e) =>
      e == null
          ? 'None listed'
          : '${formatDayMonth(e.date)}\n'
              '${TimeSlotInfo.getTimeSlotName(e.timeSlot, campus: CampusService.campusId)}';
}

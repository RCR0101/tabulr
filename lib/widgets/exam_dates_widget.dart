import 'common/app_action_row.dart';
import '../services/ui/toast_service.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/data/campus_service.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'timetable/course_palette.dart';

enum SortColumn { course, midSem, endSem }

enum SortDirection { ascending, descending }

/// The exam schedule for the sections on a timetable. Points out two exams on
/// one day, in red when they are also at the same time.
class ExamDatesWidget extends StatefulWidget {
  final List<SelectedSection> selectedSections;
  final List<Course> courses;

  const ExamDatesWidget({
    super.key,
    required this.selectedSections,
    required this.courses,
  });

  @override
  State<ExamDatesWidget> createState() => _ExamDatesWidgetState();
}

class _ExamDatesWidgetState extends State<ExamDatesWidget> {
  SortColumn _sortColumn = SortColumn.course;
  SortDirection _sortDirection = SortDirection.ascending;

  /// Booklet slots arrive as "2:00PM-3:30PM". Short enough for a narrow column:
  /// "2:00 – 3:30 PM".
  static String _formatSlot(String raw) => raw
      .replaceAllMapped(RegExp(r'(AM|PM)-(.*)\1$'), (m) => '-${m[2]}${m[1]}')
      .replaceAllMapped(RegExp(r'(\d)(AM|PM)'), (m) => '${m[1]}\u00A0${m[2]}')
      .replaceAll('-', ' – ');

  static String _dayKey(DateTime d) => '${d.year}-${d.month}-${d.day}';

  @override
  Widget build(BuildContext context) {
    final examData = _getExamData();

    // The times of the exams on each date.
    final busyDays = <String, List<String>>{};
    for (final e in examData) {
      for (final (d, time) in [(e.midSemDate, e.midSemTime), (e.endSemDate, e.endSemTime)]) {
        if (d != null) (busyDays[_dayKey(d)] ??= []).add(time);
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildHeader(context, examData.length),
        if (examData.isEmpty)
          Expanded(
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.event_busy_outlined,
                      size: 38, color: AppDesign.muted(context)),
                  const SizedBox(height: 12),
                  Text(
                    'No courses selected',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppDesign.muted(context)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add sections and their exams will appear here',
                    style:
                        TextStyle(fontSize: 12, color: AppDesign.muted(context)),
                  ),
                ],
              ),
            ),
          )
        else
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildColumnLabels(context),
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    itemCount: examData.length,
                    itemBuilder: (context, i) =>
                        _buildExamRow(context, examData[i], busyDays, i),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildHeader(BuildContext context, int count) {
    final scheme = Theme.of(context).colorScheme;

    final title = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.event_note_outlined, size: 19, color: scheme.primary),
        const SizedBox(width: 8),
        const Text('Exam Schedule',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(width: 7),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.12),
            borderRadius: AppDesign.cardBorderRadius(context),
          ),
          child: Text('$count',
              style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.primary)),
        ),
      ],
    );

    // On a phone the sort controls drop to their own row.
    return LayoutBuilder(
      builder: (context, constraints) {
        final roomForOneRow = constraints.maxWidth >= 560;
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
          child: roomForOneRow
              ? Row(children: [
                  title,
                  const Spacer(),
                  _buildSortControls(context),
                ])
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    title,
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: _buildSortControls(context),
                    ),
                  ],
                ),
        );
      },
    );
  }

  /// Which field to sort on, and which way.
  Widget _buildSortControls(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ascending = _sortDirection == SortDirection.ascending;

    Widget field(SortColumn column, String label) => Padding(
      padding: const EdgeInsets.only(left: 4),
      child: AppChoiceButton(
        label: label,
        selected: _sortColumn == column,
        onTap: () => setState(() => _sortColumn = column),
      ),
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Sort',
            style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant)),
        field(SortColumn.course, 'Course'),
        field(SortColumn.midSem, 'Midsem'),
        field(SortColumn.endSem, 'Compre'),
        const SizedBox(width: 4),
        // Direction is its own button, so reversing never depends on which
        // field happens to be active.
        IconButton(
          tooltip: ascending ? 'Ascending' : 'Descending',
          visualDensity: VisualDensity.compact,
          onPressed: () => setState(() => _sortDirection = ascending
              ? SortDirection.descending
              : SortDirection.ascending),
          icon: Icon(ascending ? Icons.arrow_upward : Icons.arrow_downward,
              size: 16, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }

  /// Column labels for the rows below.
  Widget _buildColumnLabels(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    TextStyle style() => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.4,
          color: scheme.onSurfaceVariant,
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 2, 14, 6),
      child: Row(
        children: [
          Expanded(flex: 4, child: Text('COURSE', style: style())),
          Expanded(flex: 3, child: Text('MIDSEM', style: style())),
          Expanded(flex: 3, child: Text('COMPRE', style: style())),
        ],
      ),
    );
  }

  Widget _buildExamRow(
      BuildContext context, ExamData exam, Map<String, List<String>> busyDays, int index) {
    final scheme = Theme.of(context).colorScheme;

    final danger = AppDesign.danger(context);
    final warning = AppDesign.warning(context);
    (Color, IconData, String)? clash(DateTime? d, String time) {
      final times = d == null ? const <String>[] : busyDays[_dayKey(d)]!;
      if (times.length < 2) return null;
      return times.where((t) => t == time).length > 1
          ? (danger, Icons.error_outline_rounded, 'Same time')
          : (warning, Icons.warning_amber_rounded, 'Same day');
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        // A faint banded background instead of grid lines: it keeps the eye on
        // a row across three columns without drawing a box around every cell.
        color: index.isEven
            ? scheme.surfaceContainerLow.withValues(alpha: 0.5)
            : Colors.transparent,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(exam.courseCode,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: CoursePalette.forSections(
                                context, widget.selectedSections)
                            .colorFor(exam.courseCode))),
                if (exam.courseTitle.isNotEmpty &&
                    exam.courseTitle != exam.courseCode)
                  Text(
                    exam.courseTitle,
                    style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurface.withValues(alpha: 0.6)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
              ],
            ),
          ),
          Expanded(
            flex: 3,
            child: _examCell(context, exam.midSemDate, exam.midSemTime,
                scheme.tertiary, clash(exam.midSemDate, exam.midSemTime)),
          ),
          Expanded(
            flex: 3,
            child: _examCell(context, exam.endSemDate, exam.endSemTime,
                scheme.primary, clash(exam.endSemDate, exam.endSemTime)),
          ),
        ],
      ),
    );
  }

  Widget _examCell(BuildContext context, DateTime? date, String time,
      Color accent, (Color, IconData, String)? clash) {
    final scheme = Theme.of(context).colorScheme;

    if (date == null) {
      return Text('Not listed',
          style: TextStyle(
              fontSize: 13, color: scheme.onSurfaceVariant));
    }

    return Padding(padding: const EdgeInsets.only(right: 8), child: Tooltip(message: 'Copy exam date', child: InkWell(
      onTap: () => ToastService.copy('${formatDayMonthYear(date)} $time'.trim(), 'Exam date copied'),
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatDayMonth(date),
          style: TextStyle(
              fontSize: 13, fontWeight: FontWeight.w700, color: accent),
        ),
        if (time.isNotEmpty)
          Text(
            _formatSlot(time),
            style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(alpha: 0.6)),
          ),
        if (clash case (final color, final icon, final why))
          Row(
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 4),
              Flexible(
                child: Text(why,
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: color)),
              ),
            ],
          ),
      ],
    ))));
  }

  List<ExamData> _getExamData() {
    final examDataList = <ExamData>[];
    final processedCourses = <String>{};

    for (var selectedSection in widget.selectedSections) {
      if (processedCourses.contains(selectedSection.courseCode)) continue;

      final course = widget.courses
          .where((c) => c.courseCode == selectedSection.courseCode)
          .firstOrNull;
      if (course == null) continue;

      processedCourses.add(selectedSection.courseCode);

      examDataList.add(ExamData(
        courseCode: course.courseCode,
        courseTitle: course.courseTitle,
        midSemDate: course.midSemExam?.date,
        midSemTime: course.midSemExam != null
            ? TimeSlotInfo.getTimeSlotName(course.midSemExam!.timeSlot,
                campus: CampusService.campusId)
            : '',
        endSemDate: course.endSemExam?.date,
        endSemTime: course.endSemExam != null
            ? TimeSlotInfo.getTimeSlotName(course.endSemExam!.timeSlot,
                campus: CampusService.campusId)
            : '',
      ));
    }

    _sortExamData(examDataList);
    return examDataList;
  }

  void _sortExamData(List<ExamData> examData) {
    final flip = _sortDirection == SortDirection.descending;
    examData.sort((a, b) {
      final int result = switch (_sortColumn) {
        SortColumn.course => (flip ? -1 : 1) * a.courseCode.compareTo(b.courseCode),
        SortColumn.midSem => _compareDates(a.midSemDate, b.midSemDate, flip),
        SortColumn.endSem => _compareDates(a.endSemDate, b.endSemDate, flip),
      };
      return result;
    });
  }

  /// Compares dates. A course with no exam sorts last in either direction.
  int _compareDates(DateTime? a, DateTime? b, bool flip) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return flip ? b.compareTo(a) : a.compareTo(b);
  }
}

class ExamData {
  final String courseCode;
  final String courseTitle;
  final DateTime? midSemDate;
  final String midSemTime;
  final DateTime? endSemDate;
  final String endSemTime;

  ExamData({
    required this.courseCode,
    required this.courseTitle,
    required this.midSemDate,
    required this.midSemTime,
    required this.endSemDate,
    required this.endSemTime,
  });
}

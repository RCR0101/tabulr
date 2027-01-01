part of 'timetable_widget.dart';

extension _TimetableExport on _TimetableWidgetState {
  Widget _buildExportSurface(BuildContext context, CoursePalette palette) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveSize =
        widget.size == TimetableSize.fit
            ? TimetableSize.extraLarge
            : widget.size;
    // Sized to the grid so the exam table matches its width, and because the
    // export overlay gives no width.
    const gridPadding = 12.0; // EdgeInsets.all below
    const borderWidth = 1.0; // Border.all below
    final surfaceWidth =
        TimetableGrid.exportContentWidth(
          slots: widget.timetableSlots,
          size: effectiveSize,
        ) +
        (gridPadding + borderWidth) * 2;
    // Outside the frame and over an opaque fill, or the PNG gets a transparent
    // background.
    return RepaintBoundary(
      key: widget.tableKey,
      child: ColoredBox(
        color: Theme.of(context).scaffoldBackgroundColor,
        child: Container(
          width: surfaceWidth,
          margin: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            borderRadius: AppDesign.cardBorderRadius(context),
            border: Border.all(color: scheme.outline, width: borderWidth),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.selectedSections case final sections?
                  when sections.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Row(
                    children: [
                      // Shrinks for a week with one day in it.
                      const Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            children: [
                              TabulrWordmark(height: 24),
                              SizedBox(width: 7),
                              _Signature(),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      // A one-day week has no room for it.
                      if (surfaceWidth > 400) ...[
                        Text(
                          'tabulr.net',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontFamily: 'SpaceGrotesk',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(width: 12),
                      ],
                      WeekPrint(
                        sections: sections,
                        comparisonPalette: palette,
                        tile: const Size(7, 3),
                      ),
                    ],
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(gridPadding),
                child: TimetableGrid(
                  slots: widget.timetableSlots,
                  // The agenda is a screen view; a captured PNG is always a grid.
                  layout:
                      widget.layout == TimetableLayout.horizontal
                          ? TimetableLayout.horizontal
                          : TimetableLayout.vertical,
                  size: effectiveSize,
                  palette: palette,
                  isForExport: true,
                  // Showing every day and hour is a viewing preference and doesn't affect
                  // the export.
                  showAllHours: false,
                  visibleFields: _visibleFields,
                  incompleteSelectionWarnings:
                      widget.incompleteSelectionWarnings,
                ),
              ),
              if (widget.exportOptions?.showExamDates == true)
                _buildExamDatesForExport(context, palette),
            ],
          ),
        ),
      ),
    );
  }

  // ── Exam schedule (export only) ───────────────────────────────────────────

  /// Date order, with "no exam" last.
  static int _compareExamDates(DateTime? a, DateTime? b) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  Widget _buildExamDatesForExport(BuildContext context, CoursePalette palette) {
    final courses = widget.availableCourses ?? [];
    final sections = widget.selectedSections ?? [];
    if (courses.isEmpty || sections.isEmpty) return const SizedBox.shrink();

    final selectedCodes = sections.map((s) => s.courseCode).toSet();
    // By midsem date, then compre, then code. Courses with no midsem go last.
    final examCourses =
        courses
            .where(
              (c) =>
                  selectedCodes.contains(c.courseCode) &&
                  (c.midSemExam != null || c.endSemExam != null),
            )
            .toList()
          ..sort((a, b) {
            final byMid = _compareExamDates(
              a.midSemExam?.date,
              b.midSemExam?.date,
            );
            if (byMid != 0) return byMid;
            final byEnd = _compareExamDates(
              a.endSemExam?.date,
              b.endSemExam?.date,
            );
            return byEnd != 0 ? byEnd : a.courseCode.compareTo(b.courseCode);
          });

    if (examCourses.isEmpty) return const SizedBox.shrink();

    String fmtDate(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
    // The campus's clock time, not the FN/AN code.
    String fmtSlot(TimeSlot s) =>
        TimeSlotInfo.getTimeSlotName(s, campus: CampusService.campusId);

    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(top: 4),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(
          top: BorderSide(
            color: scheme.outline.withValues(alpha: 0.3),
            width: 1.5,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.event_note, size: 20, color: scheme.primary),
              const SizedBox(width: 8),
              Text(
                'Exam Schedule',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Table(
            border: TableBorder.all(
              color: scheme.outline.withValues(alpha: 0.25),
              width: 1,
              borderRadius: AppDesign.buttonBorderRadius(context),
            ),
            columnWidths: const {
              0: FlexColumnWidth(2.5),
              1: FlexColumnWidth(2),
              2: FlexColumnWidth(2),
            },
            children: [
              TableRow(
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(ThemeGeometry.of(context).buttonRadius),
                  ),
                ),
                children: [
                  for (final header in ['Course', 'Midsem', 'Compre'])
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Text(
                        header,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                ],
              ),
              ...examCourses.map(
                (c) => TableRow(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            c.courseCode,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: palette.colorFor(c.courseCode),
                            ),
                          ),
                          if (c.courseTitle.isNotEmpty)
                            Text(
                              c.courseTitle,
                              style: TextStyle(
                                fontSize: 11,
                                color: scheme.onSurface.withValues(alpha: 0.6),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                        ],
                      ),
                    ),
                    _buildExamCell(
                      context,
                      c.midSemExam,
                      fmtDate,
                      fmtSlot,
                      scheme.tertiary,
                    ),
                    _buildExamCell(
                      context,
                      c.endSemExam,
                      fmtDate,
                      fmtSlot,
                      scheme.error,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildExamCell(
    BuildContext context,
    ExamSchedule? exam,
    String Function(DateTime) fmtDate,
    String Function(TimeSlot) fmtSlot,
    Color accent,
  ) {
    final scheme = Theme.of(context).colorScheme;
    if (exam == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Text(
          '—',
          style: TextStyle(
            color: scheme.onSurfaceVariant,
            fontSize: 14,
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.15),
              borderRadius: AppDesign.innerBorderRadius(context),
            ),
            child: Text(
              fmtDate(exam.date),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            fmtSlot(exam.timeSlot),
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurface.withValues(alpha: 0.6),
            ),
            // A time range is far wider than the old "FN"/"AN"; a short week
            // gives narrow columns, so soften rather than overflow.
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

/// "by Aryan" after the wordmark, the name in the logo's own blues.
class _Signature extends StatelessWidget {
  const _Signature();

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    const style = TextStyle(
      fontFamily: 'SpaceGrotesk',
      fontSize: 15,
      height: 1.4, // room for the tail of the y, which the blue must cover
      fontWeight: FontWeight.w500,
    );
    return Padding(
      // Down onto the wordmark's baseline.
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'by ',
            textScaler: TextScaler.noScaling,
            style: style.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          ShaderMask(
            blendMode: BlendMode.srcIn,
            shaderCallback:
                (box) => LinearGradient(
                  colors: [
                    TabulrMark.tileColor(0, 3, dark: dark),
                    TabulrMark.tileColor(4, 0, dark: dark),
                  ],
                ).createShader(box),
            child: Text(
              'Aryan',
              textScaler: TextScaler.noScaling,
              style: style.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

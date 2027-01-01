part of 'timetable_grid.dart';

/// The names of the days and hours around the week.
extension _GridHeadings on _TimetableGridState {
  /// How long [day] is and when it runs, longest wording first.
  List<String> _daySummary(DayOfWeek day) {
    final hours = {
      for (final b in _blocks.blocksFor(day))
        for (var h = b.startHour; h <= b.endHour; h++) h,
    };
    if (hours.isEmpty) return const ['Free'];
    String clock(int h) => '${(h + 6) % 12 + 1}';
    final first = hours.reduce(min), end = hours.reduce(max) + 1;
    String half(int h) => h < 5 ? 'AM' : 'PM';
    final count = '${hours.length} h';
    return [
      '$count · ${clock(first)}${half(first)} to ${clock(end)}${half(end)}',
      '$count · ${clock(first)} to ${clock(end)}',
      count,
    ];
  }

  TextStyle _headingStyle(Color color, {required bool isToday, bool small = false}) => TextStyle(
    fontSize: _textScaler.scale(small ? 12.5 : 13.5),
    fontWeight: isToday ? FontWeight.w700 : FontWeight.w600,
    height: 1.2,
    color: color,
  );

  TextStyle _summaryStyle(Color color) => AppDesign.tabular(
    TextStyle(fontSize: _textScaler.scale(10.5), height: 1.25, color: color),
  );

  /// The first of [words] that fits in [room], or the last of them.
  String _fitting(List<String> words, TextStyle look, double room) => words.firstWhere(
    (w) {
      final painter = TextPainter(
        text: TextSpan(text: w, style: DefaultTextStyle.of(context).style.merge(look)),
        textDirection: TextDirection.ltr,
      )..layout();
      final fits = painter.width <= room;
      painter.dispose();
      return fits;
    },
    orElse: () => words.last,
  );

  /// One line of a heading. Shrinks rather than lose its end.
  Widget _line(String words, TextStyle look) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(words, textScaler: TextScaler.noScaling, maxLines: 1, softWrap: false, style: look),
  );

  /// [day]'s name over its summary. Today's is filled in.
  Widget _dayHeading(DayOfWeek day, double width, {double? height}) {
    final scheme = Theme.of(context).colorScheme;
    final isToday = !widget.isForExport && day == _todayOfWeek(_today);
    final rows = height != null;
    final room = width - 16;
    final name = _headingStyle(isToday ? scheme.onPrimary : scheme.onSurface, isToday: isToday);
    final quiet = _summaryStyle(isToday ? scheme.onPrimary : scheme.onSurfaceVariant);
    final summary = _daySummary(day);
    // A row has height for the hours on a line of their own.
    final parts = rows && height >= _textScaler.scale(62) ? summary.first.split(' · ') : null;
    final short = getDayName(day, abbreviated: true);
    return Semantics(
      container: true,
      label: '${getDayName(day)}${isToday ? ' (today)' : ''} · ${summary.first}',
      excludeSemantics: true,
      child: Container(
      margin: EdgeInsets.fromLTRB(2.5, 2.5, rows ? 4 : 2.5, rows ? 2.5 : 4),
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(
        color: isToday ? scheme.primary : null,
        borderRadius: AppDesign.blockBorderRadius(context),
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _line(
            rows
                ? short
                : _fitting([
                    if (isToday) ...['${getDayName(day)} · today', '$short · today'],
                    if (!isToday) getDayName(day),
                    short,
                  ], name, room),
            name,
          ),
          for (final line in parts ?? [_fitting(summary, quiet, room)]) _line(line, quiet),
        ],
      ),
      ),
    );
  }

  Widget _hourName(int hour, _GridGeometry geo, {required bool showsNumber}) {
    final scheme = Theme.of(context).colorScheme;
    final thin = geo.thin.contains(hour);
    final lines = [
      _line(
        ScheduleConstants.hourLabels[hour] ?? '',
        AppDesign.tabular(TextStyle(
          fontSize: _textScaler.scale(thin ? 9.5 : geo.vertical ? 11.5 : 12),
          fontWeight: thin ? FontWeight.w500 : FontWeight.w600,
          color: thin ? scheme.onSurfaceVariant : scheme.onSurface.withValues(alpha: 0.75),
        )),
      ),
      if (showsNumber)
        _line(
          'H$hour',
          TextStyle(fontSize: _textScaler.scale(9.5), color: scheme.onSurfaceVariant),
        ),
    ];
    // One element however much of it fits: Chrome drops the keyboard when those
    // beside a class come and go.
    return Semantics(
      container: true,
      label: '${ScheduleConstants.hourLabels[hour]}, hour $hour',
      excludeSemantics: true,
      child: thin && geo.vertical
        ? FittedBox(fit: BoxFit.scaleDown, child: Row(spacing: 4, children: lines))
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: geo.vertical ? CrossAxisAlignment.end : CrossAxisAlignment.center,
            children: lines,
          ),
    );
  }

  Widget _buildLeadColumn(_GridGeometry geo) => SizedBox(
    width: geo.leadWidth,
    child: Column(
      children: [
        if (geo.vertical)
          for (final (i, hour) in geo.hours.indexed)
            Container(
              height: geo.hourExtent(i),
              // Level with the top of the hour, where its classes start.
              alignment: geo.thin.contains(hour) ? Alignment.centerRight : Alignment.topRight,
              padding: EdgeInsets.fromLTRB(2, geo.thin.contains(hour) ? 0 : 6, 6, 0),
              child: _hourName(hour, geo,
                  showsNumber: geo.leadWidth >= 60 && (geo.thin.contains(hour) || geo.hourExtent(i) >= 40) ||
                      geo.hourExtent(i) >= 52),
            )
        else
          for (final (i, day) in geo.days.indexed)
            SizedBox(
              height: geo.dayExtent(i),
              width: geo.leadWidth,
              child: _dayHeading(day, geo.leadWidth, height: geo.dayExtent(i)),
            ),
      ],
    ),
  );
}

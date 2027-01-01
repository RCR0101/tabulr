import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import 'timetable/course_palette.dart';

/// One run of class hours on a day. [fill] is null for a free hour.
typedef PrintTile = ({int day, int start, int end, Color? fill});

/// A week as small tiles, one per hour, so a plan is known by its shape.
class WeekPrint extends StatelessWidget {
  const WeekPrint({
    super.key,
    required this.sections,
    this.candidates = const [],
    this.compareWith,
    this.comparisonPalette,
    this.outlined = const [],
    this.tile = const Size(17, 11),
    this.dayLetters = false,
    this.semanticLabel,
  });

  final List<SelectedSection> sections;

  /// Sections being considered: in their course's colour, over the week in
  /// grey. The ones they would replace are left out.
  final List<SelectedSection> candidates;

  /// A second week on the same scale. Only changed sections keep their colour.
  final List<SelectedSection>? compareWith;
  final CoursePalette? comparisonPalette;

  /// Drawn with a ring around them, to point out what changed.
  final List<Section> outlined;

  /// One hour, with the gap around it.
  final Size tile;
  final bool dayLetters;

  /// Defaults to the hours of each day. Empty where the words are beside it.
  final String? semanticLabel;

  static const _letters = ['M', 'T', 'W', 'Th', 'F', 'S'];

  /// How many hours to draw: to 6 PM, or later if a class is.
  static int rowsFor(Iterable<Section> sections) => [
    ScheduleConstants.classHours.last,
    for (final s in sections)
      for (final (_, hour) in WeekShape.slotsOf(s)) min(hour, 12),
  ].reduce(max);

  /// The tiles of a week: consecutive hours of a section join, and an hour with
  /// two classes in it is [clash].
  static List<PrintTile> tilesOf(
    List<SelectedSection> sections, {
    required Color Function(SelectedSection) colorOf,
    required Color clash,
    List<SelectedSection> candidates = const [],
    int minRows = 0,
  }) {
    final all = [
      for (final s in sections)
        if (!candidates.any(
          (c) =>
              c.courseCode == s.courseCode && c.section.type == s.section.type,
        ))
          s,
      ...candidates,
    ];
    final rows = max(minRows, rowsFor(all.map((s) => s.section)));
    final owners = <(int, int), Set<SelectedSection>>{};
    for (final s in all) {
      for (final (day, hour) in WeekShape.slotsOf(s.section)) {
        (owners[(day.index, hour)] ??= {}).add(s);
      }
    }
    final out = <PrintTile>[];
    for (var day = 0; day < DayOfWeek.values.length; day++) {
      Object? last;
      for (var hour = ScheduleConstants.firstHour; hour <= rows; hour++) {
        final here = owners[(day, hour)] ?? const {};
        // Only the hour being decided on matters beside a candidate.
        final clashes =
            here.length > 1 &&
            (candidates.isEmpty || here.any(candidates.contains));
        final Object? key = clashes ? 'clash' : here.firstOrNull;
        if (key != null && key == last) {
          final run = out.removeLast();
          out.add((day: day, start: run.start, end: hour, fill: run.fill));
        } else {
          out.add((
            day: day,
            start: hour,
            end: hour,
            fill:
                clashes
                    ? clash
                    : here.isEmpty
                    ? null
                    : colorOf(here.first),
          ));
        }
        last = key;
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final other = compareWith;
    final palette =
        comparisonPalette ??
        CoursePalette.forSections(context, [...sections, ...candidates]);
    final busy = Color.alphaBlend(
      scheme.onSurface.withValues(alpha: 0.34),
      scheme.surface,
    );
    final previous = {
      for (final s in other ?? const <SelectedSection>[])
        (s.courseCode, s.sectionId),
    };
    final freed = <(int, int)>{
      for (final s in other ?? const <SelectedSection>[])
        for (final (day, h) in WeekShape.slotsOf(s.section)) (day.index, h),
    };
    final tiles = tilesOf(
      sections,
      candidates: candidates,
      minRows: other == null ? 0 : rowsFor(other.map((s) => s.section)),
      clash: scheme.error,
      colorOf:
          (s) =>
              !previous.contains((s.courseCode, s.sectionId)) &&
                      (candidates.isEmpty || candidates.contains(s))
                  ? palette.colorFor(s.courseCode)
                  : busy,
    );
    final rows = tiles.fold(0, (n, t) => max(n, t.end));

    final label = semanticLabel ?? _describe(sections);
    return Semantics(
      container: label.isNotEmpty,
      excludeSemantics: true,
      image: label.isNotEmpty,
      label: label,
      // A list row gives it less height than a full day needs.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CustomPaint(
            size: Size(
              tile.width * DayOfWeek.values.length,
              tile.height * rows,
            ),
            painter: _PrintPainter(
              tiles: tiles,
              freed: freed,
              ringed: {
                for (final s in outlined)
                  for (final (day, h) in WeekShape.slotsOf(s)) (day.index, h),
              },
              ring: scheme.onSurface,
              ink: scheme.onSurfaceVariant,
              clash: scheme.error,
              onClash: scheme.onError,
              tile: tile,
              free: scheme.onSurface.withValues(alpha: 0.08),
            ),
          ),
          if (dayLetters)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final letter in _letters)
                    SizedBox(
                      width: tile.width,
                      child: Text(
                        letter,
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.visible,
                        softWrap: false,
                        textScaler: TextScaler.noScaling,
                        style: TextStyle(
                          fontSize: 10,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
        ),
      ),
    );
  }

  static String _describe(List<SelectedSection> sections) {
    final week = WeekShape.of(sections.map((s) => s.section));
    if (week.classHours == 0) return 'No classes yet';
    return [
      '${week.classHours} hours of classes a week',
      for (final day in DayOfWeek.values)
        '${getDayName(day)} ${week.spanOf(day)}',
    ].join(', ');
  }
}

/// Draws tiles into a grid of [tile]-sized hours, a gap between each.
class _PrintPainter extends CustomPainter {
  const _PrintPainter({
    required this.tiles,
    required this.tile,
    required this.free,
    required this.freed,
    required this.ringed,
    required this.ring,
    required this.ink,
    required this.clash,
    required this.onClash,
  });

  final List<PrintTile> tiles;
  final Size tile;
  final Color free;
  final Set<(int, int)> freed;
  final Set<(int, int)> ringed;
  final Color ring;
  final Color ink;
  final Color clash;
  final Color onClash;

  @override
  void paint(Canvas canvas, Size size) {
    final gap = max(1.0, tile.shortestSide * 0.16);
    final radius = Radius.circular(tile.shortestSide * 0.24);
    for (final t in tiles) {
      final rect = RRect.fromLTRBR(
        t.day * tile.width + gap / 2,
        (t.start - 1) * tile.height + gap / 2,
        (t.day + 1) * tile.width - gap / 2,
        t.end * tile.height - gap / 2,
        radius,
      );
      canvas.drawRRect(rect, Paint()..color = t.fill ?? free);
      if (ringed.contains((t.day, t.start))) {
        canvas.drawRRect(
          rect.inflate(gap / 2),
          Paint()
            ..color = ring
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      if (t.fill == null && freed.contains((t.day, t.start))) {
        canvas.save();
        canvas.clipRRect(rect);
        final stripes =
            Paint()
              ..color = ink.withValues(alpha: .65)
              ..strokeWidth = 1;
        for (var x = rect.left - rect.height; x < rect.right; x += 3) {
          canvas.drawLine(
            Offset(x, rect.bottom),
            Offset(x + rect.height, rect.top),
            stripes,
          );
        }
        canvas.restore();
      } else if (t.fill == clash && tile.height >= 6) {
        final cross =
            Paint()
              ..color = onClash
              ..strokeWidth = 1.2;
        final center = rect.outerRect.center;
        final r = min(rect.width, rect.height) * .28;
        for (final sign in [-1, 1]) {
          final offset = Offset(r * sign, r);
          canvas.drawLine(center - offset, center + offset, cross);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_PrintPainter old) =>
      !setEquals(old.freed, freed) ||
      !setEquals(old.ringed, ringed) ||
      old.ring != ring ||
      old.ink != ink ||
      old.clash != clash ||
      old.onClash != onClash ||
      old.tile != tile ||
      old.free != free ||
      !listEquals(old.tiles, tiles);
}

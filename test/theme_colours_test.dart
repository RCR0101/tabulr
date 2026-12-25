import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';

double _lin(double v) => v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();

/// How each kind of red-green colour blindness sees linear RGB (Machado 2009).
const _deutan = [[.367322, .860646, -.227968], [.280085, .672501, .047413], [-.011820, .042940, .968881]];
const _protan = [[.152286, 1.052583, -.204868], [.114503, .786281, .099216], [-.003882, -.048116, 1.051998]];

List<double> _oklab(Color colour, List<List<double>>? seenBy) {
  final raw = [_lin(colour.r), _lin(colour.g), _lin(colour.b)];
  final c = seenBy == null
      ? raw
      : [for (final r in seenBy) (r[0] * raw[0] + r[1] * raw[1] + r[2] * raw[2]).clamp(0.0, 1.0)];
  double root(double x) => pow(x, 1 / 3).toDouble();
  final l = root(.4122214708 * c[0] + .5363325363 * c[1] + .0514459929 * c[2]);
  final m = root(.2119034982 * c[0] + .6806995451 * c[1] + .1073969566 * c[2]);
  final s = root(.0883024619 * c[0] + .2817188376 * c[1] + .6299787005 * c[2]);
  return [
    .2104542553 * l + .7936177850 * m - .0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + .4505937099 * s,
    .0259040371 * l + .7827717662 * m - .8086757660 * s,
  ];
}

/// How different two colours look, 0 to 100.
double _apart(Color a, Color b, [List<List<double>>? seenBy]) {
  final x = _oklab(a, seenBy), y = _oklab(b, seenBy);
  return 100 * sqrt(pow(x[0] - y[0], 2) + pow(x[1] - y[1], 2) + pow(x[2] - y[2], 2));
}

double _closest(List<Color> colours, [List<List<double>>? seenBy]) => [
  for (final (i, a) in colours.indexed)
    for (final b in colours.skip(i + 1)) _apart(a, b, seenBy),
].reduce(min);

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return max(x, y) / min(x, y);
}

void main() {
  for (final theme in AppTheme.values) {
    for (final dark in [false, true]) {
      testWidgets('${theme.name} ${dark ? 'dark' : 'light'}', (tester) async {
        final data = dark ? ThemeService().getDarkThemeData(theme) : ThemeService().getLightThemeData(theme);
        final scheme = data.colorScheme;
        late List<Color> courses;
        await tester.pumpWidget(Theme(
          data: data,
          child: Builder(builder: (context) {
            courses = [for (final c in AppDesign.timetableColors(context)) readableAccent(c, scheme.surface)];
            return const SizedBox();
          }),
        ));

        for (final (name, colour) in [
          ('text', scheme.onSurface),
          ('muted text', scheme.onSurfaceVariant),
          ('main colour', scheme.primary),
          ('errors', scheme.error),
        ]) {
          expect(_contrast(colour, scheme.surface), greaterThanOrEqualTo(4.5), reason: name);
        }

        final six = courses.take(6).toList();
        expect(_closest(six), greaterThan(15), reason: 'the first six courses');
        expect(_closest(six, _deutan), greaterThan(7.5), reason: 'the first six, green-blind');
        expect(_closest(six, _protan), greaterThan(7.5), reason: 'the first six, red-blind');
        expect(_closest(courses), greaterThan(7), reason: 'all ten courses');
        for (final c in courses) {
          expect(_apart(c, scheme.error), greaterThan(9), reason: '$c looks like an error');
        }
      });
    }
  }
}

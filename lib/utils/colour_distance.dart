import 'dart:math';
import 'dart:ui';

double _linear(double v) =>
    v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();

/// How the two kinds of red-green colour blindness see linear RGB
/// (Machado 2009).
const _deutan = [
  [.367322, .860646, -.227968],
  [.280085, .672501, .047413],
  [-.011820, .042940, .968881],
];
const _protan = [
  [.152286, 1.052583, -.204868],
  [.114503, .786281, .099216],
  [-.003882, -.048116, 1.051998],
];

/// [colour] in OKLab, where distance follows how different two colours look.
List<double> _oklab(Color colour, [List<List<double>>? seenBy]) {
  final raw = [_linear(colour.r), _linear(colour.g), _linear(colour.b)];
  final c = seenBy == null
      ? raw
      : [
          for (final r in seenBy)
            (r[0] * raw[0] + r[1] * raw[1] + r[2] * raw[2]).clamp(0.0, 1.0),
        ];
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

double _apart(Color a, Color b, [List<List<double>>? seenBy]) {
  final x = _oklab(a, seenBy), y = _oklab(b, seenBy);
  return 100 *
      sqrt(pow(x[0] - y[0], 2) + pow(x[1] - y[1], 2) + pow(x[2] - y[2], 2));
}

/// How easily two colours are told apart, 0 to 100, counting students with
/// red-green colour blindness. Under 10 they pass for one another.
///
/// Theirs is weighted up: they have fewer colours to spread out over.
double coloursApart(Color a, Color b) =>
    min(_apart(a, b), 1.5 * min(_apart(a, b, _deutan), _apart(a, b, _protan)));

import 'package:flutter/material.dart';

enum AppTheme {
  githubDark('GitHub', Icons.code),
  draculaDark('Dracula', Icons.brightness_2),
  nordDark('Nord', Icons.ac_unit),
  tokyoNightDark('Tokyo Night', Icons.nightlight_round),
  gruvboxDark('Gruvbox', Icons.grain),
  catppuccinDark('Catppuccin', Icons.pets),
  solarizedDark('Solarized', Icons.wb_sunny),
  arcticFrost('Arctic Frost', Icons.severe_cold),
  amoledDark('AMOLED', Icons.brightness_1),
  sunset('Sunset', Icons.wb_twilight),
  forest('Forest', Icons.forest_outlined),
  rosePine('Rosé Pine', Icons.local_florist_outlined),
  oneDark('One Dark', Icons.data_object_rounded),
  monokai('Monokai', Icons.terminal_rounded),
  kanagawa('Kanagawa', Icons.waves_rounded),
  everforest('Everforest', Icons.park_outlined);

  const AppTheme(this.displayName, this.icon);
  final String displayName;
  final IconData icon;
}

class ThemeGeometry extends ThemeExtension<ThemeGeometry> {
  final double cardRadius;
  final double buttonRadius;
  final double dialogRadius;
  final double inputRadius;
  final double chipRadius;
  final double cardElevation;
  final double cardBorderWidth;
  final FontWeight headingWeight;
  final FontWeight bodyWeight;

  const ThemeGeometry({
    this.cardRadius = 12,
    this.buttonRadius = 8,
    this.dialogRadius = 16,
    this.inputRadius = 12,
    this.chipRadius = 20,
    this.cardElevation = 2,
    this.cardBorderWidth = 0,
    this.headingWeight = FontWeight.w600,
    this.bodyWeight = FontWeight.w400,
  });

  static const brand = ThemeGeometry(
    cardRadius: 16,
    buttonRadius: 12,
    dialogRadius: 22,
    inputRadius: 14,
    chipRadius: 12,
    cardElevation: 0,
    cardBorderWidth: 1,
    headingWeight: FontWeight.w600,
    bodyWeight: FontWeight.w400,
  );

  @override
  ThemeGeometry copyWith({
    double? cardRadius,
    double? buttonRadius,
    double? dialogRadius,
    double? inputRadius,
    double? chipRadius,
    double? cardElevation,
    double? cardBorderWidth,
    FontWeight? headingWeight,
    FontWeight? bodyWeight,
  }) => ThemeGeometry(
    cardRadius: cardRadius ?? this.cardRadius,
    buttonRadius: buttonRadius ?? this.buttonRadius,
    dialogRadius: dialogRadius ?? this.dialogRadius,
    inputRadius: inputRadius ?? this.inputRadius,
    chipRadius: chipRadius ?? this.chipRadius,
    cardElevation: cardElevation ?? this.cardElevation,
    cardBorderWidth: cardBorderWidth ?? this.cardBorderWidth,
    headingWeight: headingWeight ?? this.headingWeight,
    bodyWeight: bodyWeight ?? this.bodyWeight,
  );

  @override
  ThemeGeometry lerp(covariant ThemeGeometry? other, double t) {
    if (other == null) return this;
    return ThemeGeometry(
      cardRadius: lerpDouble(cardRadius, other.cardRadius, t)!,
      buttonRadius: lerpDouble(buttonRadius, other.buttonRadius, t)!,
      dialogRadius: lerpDouble(dialogRadius, other.dialogRadius, t)!,
      inputRadius: lerpDouble(inputRadius, other.inputRadius, t)!,
      chipRadius: lerpDouble(chipRadius, other.chipRadius, t)!,
      cardElevation: lerpDouble(cardElevation, other.cardElevation, t)!,
      cardBorderWidth: lerpDouble(cardBorderWidth, other.cardBorderWidth, t)!,
      headingWeight: t < 0.5 ? headingWeight : other.headingWeight,
      bodyWeight: t < 0.5 ? bodyWeight : other.bodyWeight,
    );
  }

  static ThemeGeometry of(BuildContext context) {
    return Theme.of(context).extension<ThemeGeometry>() ??
        const ThemeGeometry();
  }

  static double? lerpDouble(double a, double b, double t) => a + (b - a) * t;
}

/// [color] moved lighter or darker until text in it can be read on
/// [background].
Color readableAccent(Color color, Color background) {
  double ratio(Color c) {
    final a = c.computeLuminance() + 0.05;
    final b = background.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  final step = background.computeLuminance() < 0.18 ? 0.02 : -0.02;
  var result = color;
  while (ratio(result) < 4.5) {
    final hsl = HSLColor.fromColor(result);
    final lightness = (hsl.lightness + step).clamp(0.0, 1.0);
    if (lightness == hsl.lightness) break;
    result = hsl.withLightness(lightness).toColor();
  }
  return result;
}

/// One colour for each main area of the app, picked from a theme's accents.
class AreaColors {
  const AreaColors._(this.degree, this.calendar, this.explore);

  final Color degree;
  final Color calendar;
  final Color explore;

  /// Themes order their accents differently, so each area takes the closest
  /// unused one to its hue: violet, teal and pink.
  factory AreaColors.from(
    List<Color> accents, {
    required Color primary,
    required Color background,
  }) {
    double hue(Color c) => HSLColor.fromColor(c).hue;
    double apart(double a, double b) {
      final d = (a - b).abs();
      return d > 180 ? 360 - d : d;
    }

    // Timetables already has the main colour.
    final taken = [primary];
    Color take(double target) {
      double cost(Color c) {
        final h = hue(c);
        return apart(h, target) +
            40 * (1 - HSLColor.fromColor(c).saturation) +
            // Areas should look different, and red means a clash.
            (taken.any((t) => apart(h, hue(t)) < 15) ? 180 : 0) +
            (apart(h, 0) < 10 ? 90 : 0);
      }

      final best = accents.reduce((a, b) => cost(a) <= cost(b) ? a : b);
      taken.add(best);
      return readableAccent(best, background);
    }

    final explore = take(325);
    // Violet is taken in themes whose main colour is violet.
    final degree = take(apart(hue(primary), 265) < 25 ? 215 : 270);
    final calendar = take(175);
    return AreaColors._(degree, calendar, explore);
  }
}

class TimetableTheme extends ThemeExtension<TimetableTheme> {
  final List<Color> accents;
  final AreaColors? areas;
  const TimetableTheme(this.accents, {this.areas});

  @override
  TimetableTheme copyWith({List<Color>? accents}) =>
      TimetableTheme(accents ?? this.accents, areas: areas);

  @override
  TimetableTheme lerp(covariant TimetableTheme? other, double t) {
    if (other == null) return this;
    return TimetableTheme(
      List.generate(
        accents.length,
        (i) =>
            Color.lerp(
              accents[i],
              i < other.accents.length ? other.accents[i] : accents[i],
              t,
            )!,
      ),
      areas: t < 0.5 ? areas : other.areas,
    );
  }
}

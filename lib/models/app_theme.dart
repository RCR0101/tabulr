import 'package:flutter/material.dart';

enum AppTheme {
  githubDark('GitHub', Icons.code, 'Graphite · Green · Blue', 6, 6, 14),
  draculaDark('Dracula', Icons.brightness_2, 'Violet · Neon mint · Pink', 10, 12, 16),
  nordDark('Nord', Icons.ac_unit, 'Fjord · Glacier · Heather', 9, 10, 10),
  tokyoNightDark('Tokyo Night', Icons.nightlight_round, 'Neon blue · Orchid · Aqua', 7, 9, 7),
  gruvboxDark('Gruvbox', Icons.grain, 'Mustard · Olive · Clay', 5, 7, 5),
  catppuccinDark('Catppuccin', Icons.pets, 'Peach · Mauve · Pistachio', 24, 20, 24),
  solarizedDark('Solarized', Icons.wb_sunny, 'Lagoon · Ochre · Iris', 6, 8, 6),
  arcticFrost('Arctic Frost', Icons.severe_cold, 'Ice · Iris · Aurora', 16, 17, 19),
  amoledDark('AMOLED', Icons.brightness_1, 'Ink · Silver · Paper', 4, 5, 4),
  sunset('Sunset', Icons.wb_twilight, 'Tangerine · Berry · Honey', 19, 15, 21),
  forest('Forest', Icons.forest_outlined, 'Pine · Fern · Amber', 13, 11, 17),
  rosePine('Rosé Pine', Icons.local_florist_outlined, 'Rose · Foam · Iris', 20, 18, 22),
  oneDark('One Dark', Icons.data_object_rounded, 'Orchid · Steel · Sand', 8, 8, 8),
  monokai('Monokai', Icons.terminal_rounded, 'Lime · Hot pink · Cyan', 4, 6, 12),
  kanagawa('Kanagawa', Icons.waves_rounded, 'Indigo · Rice paper · Rust', 7, 7, 11),
  everforest('Everforest', Icons.park_outlined, 'Sage · Apricot · Lake', 14, 14, 16),
  tabulr('Tabulr', Icons.grid_view_rounded, 'Cobalt · Sky · Gold', 12, 14, 12),
  custom('My theme', Icons.palette_outlined, 'Custom colours', 12, 14, 12);

  const AppTheme(this.displayName, this.icon, this.paletteLabel,
      this._buttonRadius, this._inputRadius, this._chipRadius);
  final String paletteLabel;
  final double _buttonRadius, _inputRadius, _chipRadius;

  // Controls can express the palette without changing layout or typography.
  ThemeGeometry get geometry => ThemeGeometry.brand.copyWith(
    buttonRadius: _buttonRadius,
    inputRadius: _inputRadius,
    chipRadius: _chipRadius,
  );

  final String displayName;
  final IconData icon;
}

typedef ThemeSeeds = ({Color primary, Color accent});

String hexColour(Color colour) =>
    colour.toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();

Color? parseColour(String value) {
  final hex = value.trim().replaceFirst(RegExp(r'^#'), '');
  if (!RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xff000000 | int.parse(hex, radix: 16));
}

String encodeSeeds(ThemeSeeds seeds) =>
    '${hexColour(seeds.primary)},${hexColour(seeds.accent)}';

ThemeSeeds? decodeSeeds(Object? value) {
  if (value is! String) return null;
  final parts = value.split(',');
  if (parts.length != 2) return null;
  final a = parseColour(parts.first);
  final b = parseColour(parts.last);
  return a == null || b == null ? null : (primary: a, accent: b);
}

/// The first entry is the most recently applied custom theme. Identity is
/// independent of the name so renames and duplicate names are safe.
typedef SavedTheme = ({String id, String name, ThemeSeeds seeds});

List<Map<String, String>> encodeThemes(List<SavedTheme> themes) => [
  for (final theme in themes)
    {'id': theme.id, 'name': theme.name, 'colours': encodeSeeds(theme.seeds)},
];

List<SavedTheme> decodeThemes(Object? rows, {Object? legacy}) {
  if (rows is! List) {
    final pair = decodeSeeds(legacy);
    return pair == null ? const [] : [(id: 'original', name: 'My theme', seeds: pair)];
  }
  final ids = <String>{};
  final themes = <SavedTheme>[];
  for (final row in rows) {
    if (row is! Map) continue;
    final id = row['id'];
    final name = row['name'];
    final seeds = decodeSeeds(row['colours']);
    if (id is String && id.isNotEmpty && name is String &&
        name.trim().isNotEmpty && seeds != null && ids.add(id)) {
      themes.add((id: id, name: name.trim(), seeds: seeds));
    }
  }
  return List.unmodifiable(themes);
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

/// Timetables uses the primary colour. These are the other three workspaces.
class AreaColors {
  const AreaColors({required this.degree, required this.calendar, required this.explore});

  final Color degree;
  final Color calendar;
  final Color explore;

  AreaColors lerp(AreaColors other, double t) => AreaColors(
    degree: Color.lerp(degree, other.degree, t)!,
    calendar: Color.lerp(calendar, other.calendar, t)!,
    explore: Color.lerp(explore, other.explore, t)!,
  );
}

class TimetableTheme extends ThemeExtension<TimetableTheme> {
  final List<Color> accents;
  final AreaColors? areas;
  // Use the same hue distances in both modes, even when shades differ.
  final List<double>? referenceHues;
  const TimetableTheme(this.accents, {this.areas, this.referenceHues});

  @override
  TimetableTheme copyWith({List<Color>? accents}) =>
      TimetableTheme(accents ?? this.accents, areas: areas,
          referenceHues: accents == null ? referenceHues : null);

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
      referenceHues: t < .5 ? referenceHues : other.referenceHues,
      areas: areas != null && other.areas != null
          ? areas!.lerp(other.areas!, t)
          : t < .5 ? areas : other.areas,
    );
  }
}

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/app_theme.dart';

export '../../models/app_theme.dart';

part 'theme_palettes.dart';

typedef _Palette = ({
  _ThemeColors dark,
  _ThemeColors light,
  List<({Color light, Color dark})> courses,
});

class _ThemeColors {
  const _ThemeColors({
    required this.background,
    required this.surface,
    required this.onSurface,
    required this.primary,
    required this.degree,
    required this.calendar,
    required this.explore,
    required this.error,
  });

  final Color background, surface, onSurface;
  final Color primary, degree, calendar, explore, error;
}

TextTheme _buildTextTheme(Color onSurface, ThemeGeometry g) {
  // Bundled Inter on a complete text theme, so no style below is null.
  final base = ThemeData.light().textTheme.apply(fontFamily: 'Inter');
  final heading = g.headingWeight;
  final body = g.bodyWeight;
  // Labels sit halfway between body and heading weight.
  final label = FontWeight.lerp(body, heading, 0.5) ?? FontWeight.w500;
  return base.copyWith(
    displayLarge: base.displayLarge!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 57,
      fontWeight: body,
      color: onSurface,
      letterSpacing: -1.5,
      height: 1.12,
    ),
    displayMedium: base.displayMedium!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 45,
      fontWeight: body,
      color: onSurface,
      letterSpacing: -0.5,
      height: 1.16,
    ),
    displaySmall: base.displaySmall!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 36,
      fontWeight: body,
      color: onSurface,
      letterSpacing: -0.25,
      height: 1.22,
    ),
    headlineLarge: base.headlineLarge!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 32,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: -0.25,
      height: 1.25,
    ),
    headlineMedium: base.headlineMedium!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 28,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: 0,
      height: 1.29,
    ),
    headlineSmall: base.headlineSmall!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 24,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: 0,
      height: 1.33,
    ),
    titleLarge: base.titleLarge!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 20,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: 0,
      height: 1.4,
    ),
    titleMedium: base.titleMedium!.copyWith(
      fontFamily: 'SpaceGrotesk',
      fontSize: 16,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: 0.1,
      height: 1.5,
    ),
    titleSmall: base.titleSmall!.copyWith(
      fontSize: 14,
      fontWeight: heading,
      color: onSurface,
      letterSpacing: 0.1,
      height: 1.43,
    ),
    bodyLarge: base.bodyLarge!.copyWith(
      fontSize: 16,
      fontWeight: body,
      color: onSurface,
      letterSpacing: 0.15,
      height: 1.5,
    ),
    bodyMedium: base.bodyMedium!.copyWith(
      fontSize: 14,
      fontWeight: body,
      color: onSurface,
      letterSpacing: 0.25,
      height: 1.43,
    ),
    bodySmall: base.bodySmall!.copyWith(
      fontSize: 12,
      fontWeight: body,
      color: onSurface,
      letterSpacing: 0.4,
      height: 1.33,
    ),
    labelLarge: base.labelLarge!.copyWith(
      fontSize: 14,
      fontWeight: label,
      color: onSurface,
      letterSpacing: 0.1,
      height: 1.43,
    ),
    labelMedium: base.labelMedium!.copyWith(
      fontSize: 12,
      fontWeight: label,
      color: onSurface,
      letterSpacing: 0.5,
      height: 1.33,
    ),
    labelSmall: base.labelSmall!.copyWith(
      fontSize: 11,
      fontWeight: label,
      color: onSurface,
      letterSpacing: 0.5,
      height: 1.45,
    ),
  );
}

class _TabulrPageTransitionsBuilder extends PageTransitionsBuilder {
  const _TabulrPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (route.isFirst || MediaQuery.disableAnimationsOf(context)) return child;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final position = Tween<Offset>(
      begin: const Offset(0.018, 0),
      end: Offset.zero,
    ).animate(curved);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(position: position, child: child),
    );
  }
}

ThemeData _buildTheme(_Palette palette, Brightness brightness, ThemeGeometry g) {
  final isDark = brightness == Brightness.dark;
  final c = isDark ? palette.dark : palette.light;
  final base = isDark ? ThemeData.dark() : ThemeData.light();

  double contrastRatio(Color foreground, Color background) {
    final lighter = foreground.computeLuminance() + 0.05;
    final darker = background.computeLuminance() + 0.05;
    return lighter > darker ? lighter / darker : darker / lighter;
  }

  Color readableOn(Color background, Color preferred) {
    if (contrastRatio(preferred, background) >= 4.5) return preferred;
    final blackRatio = contrastRatio(Colors.black, background);
    final whiteRatio = contrastRatio(Colors.white, background);
    return blackRatio >= whiteRatio ? Colors.black : Colors.white;
  }

  // Use the exact canvas and card colours. A blanket primary wash would
  // turn ink, paper and graphite into very similar tinted surfaces.
  final background = c.background;
  final surface = c.surface;
  final onSurface = readableOn(surface, c.onSurface);
  final textTheme = _buildTextTheme(onSurface, g);
  final outline = Color.lerp(surface, onSurface, isDark ? .21 : .24)!;
  final surfaceContainerLowest = isDark ? background : surface;
  final surfaceContainerLow = Color.lerp(surface, background, .32)!;
  final surfaceContainer = Color.lerp(surface, onSurface, isDark ? .055 : .06)!;
  final surfaceContainerHigh = Color.lerp(surface, onSurface, isDark ? .085 : .09)!;
  final surfaceContainerHighest = Color.lerp(surface, onSurface, isDark ? .125 : .13)!;
  final inputFill = isDark ? surfaceContainer : surfaceContainerLow;

  // Workspace icons and labels appear on the page, on cards and in search.
  // Use the least contrasting background to keep the same ink across them.
  final backdrop = contrastRatio(onSurface, background) < contrastRatio(onSurface, inputFill)
      ? background : inputFill;
  Color inkFor(Color color) => readableAccent(color, backdrop);
  final primary = inkFor(c.primary);
  final secondary = inkFor(c.degree);
  final tertiary = inkFor(c.calendar);
  final error = readableAccent(c.error, surface);
  final labelColor = readableAccent(Color.lerp(onSurface, surface, .30)!, surfaceContainerHighest);
  final onPrimary = readableOn(primary, isDark ? background : surface);
  final onSecondary = readableOn(secondary, isDark ? background : surface);
  final onTertiary = readableOn(tertiary, isDark ? background : surface);
  final onError = readableOn(error, isDark ? background : surface);

  Color container(Color accent) => Color.lerp(surface, accent, isDark ? .19 : .13)!;
  final primaryContainer = container(primary);
  final secondaryContainer = container(secondary);
  final tertiaryContainer = container(tertiary);
  final errorContainer = container(error);
  Color onContainer(Color accent, Color fill) =>
      readableAccent(Color.lerp(accent, onSurface, .36)!, fill);

  // One neutral tint for everything clickable, as Flutter's own buttons have.
  final hover = onSurface.withValues(alpha: isDark ? 0.08 : 0.06);
  final press = onSurface.withValues(alpha: isDark ? 0.13 : 0.10);
  final ink = WidgetStateProperty.resolveWith<Color?>((states) {
    if (states.contains(WidgetState.pressed) ||
        states.contains(WidgetState.focused)) {
      return press;
    }
    return states.contains(WidgetState.hovered) ? hover : null;
  });

  final menuShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(g.cardRadius),
    side: g.cardBorderWidth > 0
        ? BorderSide(color: outline.withValues(alpha: 0.3), width: g.cardBorderWidth)
        : BorderSide.none,
  );

  return base.copyWith(
    textTheme: textTheme,
    primaryColor: background,
    scaffoldBackgroundColor: background,
    cardColor: surfaceContainerLow,
    splashFactory: InkSparkle.splashFactory,
    hoverColor: hover,
    highlightColor: press,
    splashColor: press,
    focusColor: press,
    colorScheme: (isDark ? const ColorScheme.dark() : const ColorScheme.light())
        .copyWith(
          primary: primary,
          secondary: secondary,
          tertiary: tertiary,
          onTertiary: onTertiary,
          surface: surface,
          error: error,
          onPrimary: onPrimary,
          onSecondary: onSecondary,
          onSurface: onSurface,
          onError: onError,
          outline: outline,
          surfaceContainerLowest: surfaceContainerLowest,
          surfaceContainerLow: surfaceContainerLow,
          surfaceContainer: surfaceContainer,
          surfaceContainerHigh: surfaceContainerHigh,
          surfaceContainerHighest: surfaceContainerHighest,
          // Derived roles — see the block above _buildTheme's return.
          primaryContainer: primaryContainer,
          onPrimaryContainer: onContainer(primary, primaryContainer),
          secondaryContainer: secondaryContainer,
          onSecondaryContainer: onContainer(secondary, secondaryContainer),
          tertiaryContainer: tertiaryContainer,
          onTertiaryContainer: onContainer(tertiary, tertiaryContainer),
          errorContainer: errorContainer,
          onErrorContainer: onContainer(error, errorContainer),
          onSurfaceVariant: labelColor,
          outlineVariant: outline.withValues(alpha: 0.45),
          surfaceTint: primary,
          inverseSurface: onSurface,
          onInverseSurface: surface,
          inversePrimary: readableAccent(primary, onSurface),
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: 16,
      titleTextStyle: textTheme.titleLarge,
    ),
    dialogTheme: DialogThemeData(
      clipBehavior: Clip.antiAlias,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.dialogRadius),
      ),
      titleTextStyle: TextStyle(
        fontFamily: 'SpaceGrotesk',
        fontSize: 20,
        fontWeight: g.headingWeight,
        color: onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      color: surfaceContainerLow,
      elevation: g.cardElevation,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.cardRadius),
        side:
            g.cardBorderWidth > 0
                ? BorderSide(
                  color: outline.withValues(alpha: isDark ? 0.38 : 0.42),
                  width: g.cardBorderWidth,
                )
                : BorderSide.none,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(g.buttonRadius),
          ),
        ),
        overlayColor: ink,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: surfaceContainerHigh,
        foregroundColor: onSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(g.buttonRadius),
        ),
      ).copyWith(overlayColor: ink),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(g.buttonRadius),
        ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(g.buttonRadius),
        ),
      ).copyWith(overlayColor: ink),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: primary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(g.buttonRadius),
        ),
      ).copyWith(overlayColor: ink),
    ),
    tabBarTheme: TabBarThemeData(
      indicatorColor: primary,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: Colors.transparent,
      labelColor: primary,
      unselectedLabelColor: labelColor.withValues(alpha: 0.7),
      labelStyle: textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: textTheme.labelLarge,
      overlayColor: ink,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        overlayColor: ink,
        elevation: const WidgetStatePropertyAll(0),
        visualDensity: VisualDensity.compact,
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected)
                  ? onPrimary
                  : labelColor,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected)
                  ? primary
                  : surfaceContainerHigh,
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(g.buttonRadius),
          ),
        ),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        ),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: inputFill,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(g.inputRadius),
        borderSide: BorderSide(color: outline),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(g.inputRadius),
        borderSide: BorderSide(color: outline),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(g.inputRadius),
        borderSide: BorderSide(
          color: primary,
          width: 2,
        ),
      ),
      labelStyle: TextStyle(color: labelColor),
      hintStyle: TextStyle(color: labelColor),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 12,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: surfaceContainerHigh,
      selectedColor: primary,
      checkmarkColor: onPrimary,
      labelStyle: textTheme.labelLarge?.copyWith(
        color: WidgetStateColor.resolveWith(
          (states) =>
              states.contains(WidgetState.selected)
                  ? onPrimary
                  : onSurface,
        ),
      ),
      secondaryLabelStyle: textTheme.labelLarge?.copyWith(
        color: onPrimary,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.chipRadius),
      ),
      side: BorderSide.none,
      elevation: 0,
      pressElevation: 0,
    ),
    dataTableTheme: DataTableThemeData(
      headingRowColor: WidgetStateProperty.all(surfaceContainer),
      dataRowColor: WidgetStateProperty.all(surface),
      dividerThickness: 1,
    ),
    expansionTileTheme: ExpansionTileThemeData(
      expansionAnimationStyle: const AnimationStyle(
        curve: Curves.easeOutCubic,
        duration: Duration(milliseconds: 220),
        reverseCurve: Curves.easeInCubic,
        reverseDuration: Duration(milliseconds: 140),
      ),
      backgroundColor: surfaceContainer,
      collapsedBackgroundColor: surface,
      iconColor: primary,
      collapsedIconColor: labelColor,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    dividerTheme: DividerThemeData(color: outline.withValues(alpha: 0.4)),
    listTileTheme: ListTileThemeData(
      iconColor: labelColor,
      selectedColor: primary,
      selectedTileColor: primary.withValues(alpha: 0.09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.buttonRadius),
      ),
    ),
    menuButtonTheme: MenuButtonThemeData(
      style: ButtonStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(g.buttonRadius - 2),
          ),
        ),
        overlayColor: ink,
      ),
    ),
    menuTheme: MenuThemeData(style: MenuStyle(
      shape: WidgetStatePropertyAll(menuShape),
      backgroundColor: WidgetStatePropertyAll(surface),
      surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
      padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
    )),
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: 4,
      textStyle: textTheme.bodyMedium?.copyWith(color: onSurface),
      shape: menuShape,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      clipBehavior: Clip.antiAlias,
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(g.dialogRadius),
        ),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: primary,
      foregroundColor: onPrimary,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.buttonRadius + 4),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: surfaceContainerHighest,
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: onSurface),
      actionTextColor: primary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.cardRadius),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: surfaceContainerHighest,
        borderRadius: BorderRadius.circular(g.chipRadius),
      ),
      textStyle: textTheme.bodySmall?.copyWith(color: onSurface),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected)
                ? primary
                : Colors.transparent,
      ),
      checkColor: WidgetStateProperty.all(onPrimary),
      side: BorderSide(color: outline, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return onSurface.withValues(alpha: 0.38);
        }
        if (states.contains(WidgetState.selected)) return onPrimary;
        // High-contrast thumb in unselected state across dark & light themes.
        return isDark
            ? Color.lerp(onSurface, surface, 0.22)!
            : Color.lerp(onSurface, surface, 0.12)!;
      }),
      trackColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return onSurface.withValues(alpha: 0.12);
        }
        if (states.contains(WidgetState.selected)) return primary;
        return surfaceContainerHighest;
      }),
      trackOutlineColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return Colors.transparent;
        if (states.contains(WidgetState.disabled)) {
          return onSurface.withValues(alpha: 0.18);
        }
        return onSurface.withValues(alpha: isDark ? 0.36 : 0.28);
      }),
      trackOutlineWidth: const WidgetStatePropertyAll(1.5),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return onSurface.withValues(alpha: 0.38);
        }
        if (states.contains(WidgetState.selected)) return primary;
        return onSurface.withValues(alpha: 0.6);
      }),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: primary,
      inactiveTrackColor: onSurface.withValues(alpha: 0.2),
      thumbColor: primary,
      overlayColor: primary.withValues(alpha: 0.14),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: surfaceContainerLow,
      headerForegroundColor: onSurface,
      todayForegroundColor: WidgetStatePropertyAll(primary),
      todayBorder: BorderSide(color: primary),
      dayBackgroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? primary : null,
      ),
      dayForegroundColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? onPrimary : null,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.dialogRadius),
      ),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: surface,
      dialBackgroundColor: surfaceContainerLow,
      dialHandColor: primary,
      hourMinuteColor: surfaceContainerHigh,
      hourMinuteTextColor: onSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.dialogRadius),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      radius: const Radius.circular(999),
      thickness: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.dragged)
            ? 8
            : 6,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => c.onSurface.withValues(
          alpha: states.contains(WidgetState.dragged)
              ? 0.42
              : states.contains(WidgetState.hovered)
                  ? 0.28
                  : 0.16,
        ),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: _TabulrPageTransitionsBuilder(),
        TargetPlatform.iOS: _TabulrPageTransitionsBuilder(),
        TargetPlatform.macOS: _TabulrPageTransitionsBuilder(),
        TargetPlatform.windows: _TabulrPageTransitionsBuilder(),
        TargetPlatform.linux: _TabulrPageTransitionsBuilder(),
        TargetPlatform.fuchsia: _TabulrPageTransitionsBuilder(),
      },
    ),
    visualDensity: VisualDensity.adaptivePlatformDensity,
    extensions: [
      g,
      TimetableTheme(
        List<Color>.unmodifiable([
          for (final pair in palette.courses) isDark ? pair.dark : pair.light,
        ]),
        referenceHues: List.unmodifiable([
          for (final pair in palette.courses) HSLColor.fromColor(pair.light).hue,
        ]),
        areas: AreaColors(degree: secondary, calendar: tertiary, explore: inkFor(c.explore)),
      ),
    ],
  );
}

class ThemeService extends ChangeNotifier {
  static final ThemeService _instance = ThemeService._internal();
  factory ThemeService() => _instance;
  ThemeService._internal();

  List<SavedTheme> _savedThemes = const [];
  List<SavedTheme> get savedThemes => _savedThemes;
  SavedTheme? get activeCustom => currentTheme == AppTheme.custom
      ? _savedThemes.firstOrNull : null;
  String get currentName => activeCustom?.name ?? currentTheme.displayName;
  static const defaultSeeds = (primary: Color(0xff5268ed), accent: Color(0xffed8352));

  Iterable<AppTheme> get presets => AppTheme.values.where((t) => t != AppTheme.custom);

  ThemeData preview(ThemeSeeds pair, Brightness brightness) =>
      _buildTheme(_customPalette(pair), brightness, AppTheme.custom.geometry);

  _Palette _palette(AppTheme theme) => theme == AppTheme.custom
      ? _customPalette(_savedThemes.firstOrNull?.seeds ?? defaultSeeds)
      : _themeColors[theme]!;

  void _replaceThemes(List<SavedTheme> themes) {
    _savedThemes = List.unmodifiable(themes);
    _themeCache.removeWhere((key, _) => key.$1 == AppTheme.custom);
  }

  AppTheme _currentTheme = AppTheme.tabulr;
  ThemeMode _currentThemeMode = ThemeMode.system;
  final Map<(AppTheme, Brightness), ThemeData> _themeCache = {};
  AppTheme get currentTheme => _currentTheme;
  ThemeMode get currentThemeMode => _currentThemeMode;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(StorageKeys.savedThemes);
    Object? rows;
    if (stored != null) {
      try {
        rows = jsonDecode(stored);
      } on FormatException {
        // A damaged local cache should not prevent startup.
      }
    }
    _replaceThemes(decodeThemes(rows, legacy: prefs.getString(StorageKeys.themeSeeds)));
    final themeName = prefs.getString(StorageKeys.selectedThemeName);

    if (themeName != null) {
      _currentTheme = AppTheme.values.firstWhere(
        (e) => e.name == themeName && (e != AppTheme.custom || _savedThemes.isNotEmpty),
        orElse: () => AppTheme.githubDark,
      );
    } else {
      // Migrate from old integer-based storage
      final oldIndex = prefs.getInt(StorageKeys.selectedTheme);
      if (oldIndex == null) {
        _currentTheme = AppTheme.tabulr;
      } else {
        _currentTheme = _migrateOldThemeIndex(oldIndex);
        await prefs.setString(
          StorageKeys.selectedThemeName,
          _currentTheme.name,
        );
        await prefs.remove(StorageKeys.selectedTheme);
      }
    }

    final themeModeIndex = prefs.getInt(StorageKeys.themeMode) ?? 2;
    switch (themeModeIndex) {
      case 0:
        _currentThemeMode = ThemeMode.dark;
        break;
      case 1:
        _currentThemeMode = ThemeMode.light;
        break;
      default:
        _currentThemeMode = ThemeMode.system;
        break;
    }

    notifyListeners();
  }

  static AppTheme _migrateOldThemeIndex(int oldIndex) {
    // Old enum order, before the themes were cut down.
    const oldToNew = <int, AppTheme>{
      0: AppTheme.githubDark,
      1: AppTheme.draculaDark,
      5: AppTheme.nordDark,
      6: AppTheme.tokyoNightDark,
      7: AppTheme.gruvboxDark,
      8: AppTheme.catppuccinDark,
      9: AppTheme.solarizedDark,
      18: AppTheme.arcticFrost,
    };
    return oldToNew[oldIndex] ?? AppTheme.githubDark;
  }

  Future<void> applyCustom(SavedTheme item) => setTheme(AppTheme.custom, themes: [
    item,
    ..._savedThemes.where((other) => other.id != item.id),
  ]);

  Future<void> removeCustom(String id) => setTheme(
    activeCustom?.id == id ? AppTheme.tabulr : currentTheme,
    themes: _savedThemes.where((item) => item.id != id).toList(),
  );

  Future<void> setTheme(AppTheme theme, {List<SavedTheme>? themes}) async {
    if (theme == AppTheme.custom && (themes ?? _savedThemes).isEmpty) {
      theme = AppTheme.tabulr;
    }
    if (theme == _currentTheme && themes == null) return;
    if (themes != null) _replaceThemes(themes);
    _currentTheme = theme;
    final prefs = await SharedPreferences.getInstance();
    if (themes != null) {
      await prefs.setString(StorageKeys.savedThemes, jsonEncode(encodeThemes(themes)));
      await prefs.remove(StorageKeys.themeSeeds);
    }
    await prefs.setString(StorageKeys.selectedThemeName, theme.name);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (mode == _currentThemeMode) return;
    _currentThemeMode = mode;
    final prefs = await SharedPreferences.getInstance();

    int modeIndex;
    switch (mode) {
      case ThemeMode.dark:
        modeIndex = 0;
        break;
      case ThemeMode.light:
        modeIndex = 1;
        break;
      case ThemeMode.system:
        modeIndex = 2;
        break;
    }

    await prefs.setInt(StorageKeys.themeMode, modeIndex);
    notifyListeners();
  }

  ThemeData getThemeData(AppTheme theme, {Brightness? platformBrightness}) {
    final brightness = switch (_currentThemeMode) {
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
      ThemeMode.system =>
        platformBrightness ??
            WidgetsBinding.instance.platformDispatcher.platformBrightness,
    };
    return brightness == Brightness.light
        ? getLightThemeData(theme)
        : getDarkThemeData(theme);
  }

  ThemeData getLightThemeData(AppTheme theme) {
    return _themeCache.putIfAbsent(
      (theme, Brightness.light),
      () => _buildTheme(_palette(theme), Brightness.light, theme.geometry),
    );
  }

  ThemeData getDarkThemeData(AppTheme theme) {
    return _themeCache.putIfAbsent(
      (theme, Brightness.dark),
      () => _buildTheme(_palette(theme), Brightness.dark, theme.geometry),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/app_theme.dart';

export '../../models/app_theme.dart';

part 'theme_palettes.dart';

class _ThemeColors {
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color primary;
  final Color secondary;
  final Color tertiary;
  final Color onTertiary;
  final Color error;
  final Color onPrimary;
  final Color onSecondary;
  final Color onSurface;
  final Color onError;
  final Color outline;
  final double cardElevation;
  final double buttonElevation;
  final Color? inputFill;
  final Color? borderColor;
  final Color? labelColor;
  final Color? hintColor;
  final double focusedBorderWidth;
  final Color? headingRowColor;
  final Color? dataRowColor;
  final Color? collapsedIconColor;
  final Color? buttonForeground;
  final Color? appBarForeground;
  final Color? surfaceContainerHighest;
  final Color? surfaceContainer;
  final Color? surfaceContainerHigh;
  final Color? surfaceContainerLow;
  final List<Color>? timetableAccents;
  final ThemeGeometry geometry;

  const _ThemeColors({
    required this.brightness,
    required this.background,
    required this.surface,
    required this.primary,
    required this.secondary,
    required this.tertiary,
    required this.onTertiary,
    required this.error,
    required this.onPrimary,
    required this.onSecondary,
    required this.onSurface,
    required this.onError,
    required this.outline,
    this.cardElevation = 2,
    this.buttonElevation = 1,
    this.inputFill,
    this.borderColor,
    this.labelColor,
    this.hintColor,
    this.focusedBorderWidth = 1.0,
    this.headingRowColor,
    this.dataRowColor,
    this.collapsedIconColor,
    this.buttonForeground,
    this.appBarForeground,
    this.surfaceContainerHighest,
    this.surfaceContainer,
    this.surfaceContainerHigh,
    this.surfaceContainerLow,
    this.timetableAccents,
    this.geometry = const ThemeGeometry(),
  });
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

ThemeData _buildTheme(_ThemeColors c) {
  final isDark = c.brightness == Brightness.dark;
  final base = isDark ? ThemeData.dark() : ThemeData.light();
  final effectiveBorderColor = c.borderColor ?? c.outline;
  const g = ThemeGeometry.brand;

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

  // Page and card colours lean towards the theme's own colour. AMOLED's pure
  // black is the point of that theme, so black stays black.
  Color warm(Color color, double amount) =>
      color.computeLuminance() == 0
          ? color
          : Color.alphaBlend(c.primary.withValues(alpha: amount), color);
  Color? warmOrNull(Color? color) => color == null ? null : warm(color, 0.04);
  final background = warm(c.background, isDark ? 0.04 : 0.05);
  final surface = warm(c.surface, isDark ? 0.05 : 0.02);
  // Both are used for text, so both have to be readable.
  final primary = readableAccent(c.primary, surface);
  final error = readableAccent(c.error, surface);
  final inputFill = warm(c.inputFill ?? c.surface, isDark ? 0.04 : 0.01);

  final onSurface = readableOn(surface, c.onSurface);
  final labelColor =
      c.labelColor == null ? null : readableAccent(c.labelColor!, surface);
  final onPrimary = readableOn(primary, c.onPrimary);
  final onSecondary = readableOn(c.secondary, c.onSecondary);
  final onTertiary = readableOn(c.tertiary, c.onTertiary);
  final onError = readableOn(error, c.onError);
  final textTheme = _buildTextTheme(onSurface, g);

  // The palettes don't set every Material 3 role, and unset ones fall back to
  // Material's own colours. Derive them from the theme.
  Color tintedSurface(Color accent, double alpha) =>
      Color.alphaBlend(accent.withValues(alpha: alpha), surface);
  Color darken(Color color, double amount) {
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  // Light themes need a darker accent for text on the pale tint.
  final containerAlpha = isDark ? 0.22 : 0.16;
  Color onContainer(Color accent, Color container) =>
      readableOn(container, isDark ? accent : darken(accent, 0.24));

  final primaryContainer = tintedSurface(primary, containerAlpha);
  final secondaryContainer = tintedSurface(c.secondary, containerAlpha);
  final tertiaryContainer = tintedSurface(c.tertiary, containerAlpha);
  final errorContainer = tintedSurface(error, containerAlpha);

  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  if (isDark) {
    surfaceContainerLowest = background;
    surfaceContainerLow =
        warmOrNull(c.surfaceContainerLow) ?? Color.lerp(background, surface, 0.55)!;
    surfaceContainer =
        warmOrNull(c.surfaceContainer) ?? Color.lerp(surface, onSurface, 0.03)!;
    surfaceContainerHigh =
        warmOrNull(c.surfaceContainerHigh) ?? Color.lerp(surface, onSurface, 0.06)!;
    surfaceContainerHighest =
        warmOrNull(c.surfaceContainerHighest) ?? Color.lerp(surface, onSurface, 0.10)!;
  } else {
    final bgBrighter =
        background.computeLuminance() >= surface.computeLuminance();
    final brightest = bgBrighter ? background : surface;
    final muted = bgBrighter ? surface : background;
    surfaceContainerLowest = brightest;
    surfaceContainerLow =
        warmOrNull(c.surfaceContainerLow) ?? Color.lerp(brightest, muted, 0.45)!;
    surfaceContainer =
        warmOrNull(c.surfaceContainer) ?? Color.lerp(brightest, muted, 0.80)!;
    surfaceContainerHigh =
        warmOrNull(c.surfaceContainerHigh) ?? Color.lerp(muted, onSurface, 0.04)!;
    surfaceContainerHighest =
        warmOrNull(c.surfaceContainerHighest) ?? Color.lerp(muted, onSurface, 0.08)!;
  }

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
          secondary: c.secondary,
          tertiary: c.tertiary,
          onTertiary: onTertiary,
          surface: surface,
          error: error,
          onPrimary: onPrimary,
          onSecondary: onSecondary,
          onSurface: onSurface,
          onError: onError,
          outline: c.outline,
          surfaceContainerLowest: surfaceContainerLowest,
          surfaceContainerLow: surfaceContainerLow,
          surfaceContainer: surfaceContainer,
          surfaceContainerHigh: surfaceContainerHigh,
          surfaceContainerHighest: surfaceContainerHighest,
          // Derived roles — see the block above _buildTheme's return.
          primaryContainer: primaryContainer,
          onPrimaryContainer: onContainer(primary, primaryContainer),
          secondaryContainer: secondaryContainer,
          onSecondaryContainer: onContainer(c.secondary, secondaryContainer),
          tertiaryContainer: tertiaryContainer,
          onTertiaryContainer: onContainer(c.tertiary, tertiaryContainer),
          errorContainer: errorContainer,
          onErrorContainer: onContainer(error, errorContainer),
          // labelColor is the theme's muted text tone; null keeps the M3 default.
          onSurfaceVariant: labelColor,
          outlineVariant: c.outline.withValues(alpha: 0.45),
          surfaceTint: primary,
          inversePrimary: primary,
        ),
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: c.appBarForeground ?? onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      titleSpacing: 20,
      titleTextStyle: textTheme.titleLarge,
    ),
    dialogTheme: DialogThemeData(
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
                  color: c.outline.withValues(alpha: isDark ? 0.38 : 0.42),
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
        foregroundColor: c.buttonForeground ?? onPrimary,
        elevation: c.buttonElevation,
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
      unselectedLabelColor: labelColor ?? onSurface.withValues(alpha: 0.7),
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
                  : labelColor ?? onSurface,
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
    inputDecorationTheme:
        c.inputFill != null
            ? InputDecorationTheme(
              filled: true,
              fillColor: inputFill,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(g.inputRadius),
                borderSide: BorderSide(color: effectiveBorderColor),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(g.inputRadius),
                borderSide: BorderSide(color: effectiveBorderColor),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(g.inputRadius),
                borderSide: BorderSide(
                  color: primary,
                  width: c.focusedBorderWidth,
                ),
              ),
              labelStyle: TextStyle(color: labelColor),
              hintStyle: TextStyle(color: c.hintColor),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 12,
              ),
            )
            : null,
    chipTheme:
        c.inputFill != null
            ? ChipThemeData(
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
                borderRadius: BorderRadius.circular((g.cardRadius - 4).clamp(3, 8)),
              ),
              side: BorderSide.none,
              elevation: 0,
              pressElevation: 0,
            )
            : null,
    dataTableTheme:
        c.headingRowColor != null
            ? DataTableThemeData(
              headingRowColor: WidgetStateProperty.all(c.headingRowColor!),
              dataRowColor: WidgetStateProperty.all(c.dataRowColor!),
              dividerThickness: 1,
            )
            : null,
    expansionTileTheme:
        c.headingRowColor != null
            ? ExpansionTileThemeData(
              backgroundColor: c.headingRowColor!,
              collapsedBackgroundColor: c.dataRowColor!,
              iconColor: primary,
              collapsedIconColor: c.collapsedIconColor ?? labelColor,
            )
            : null,
    progressIndicatorTheme: ProgressIndicatorThemeData(color: primary),
    dividerTheme: DividerThemeData(color: c.outline.withValues(alpha: 0.4)),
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
    popupMenuTheme: PopupMenuThemeData(
      color: surface,
      surfaceTintColor: Colors.transparent,
      elevation: c.cardElevation > 0 ? c.cardElevation + 2 : 0,
      textStyle: textTheme.bodyMedium?.copyWith(color: onSurface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(g.cardRadius),
        side:
            g.cardBorderWidth > 0
                ? BorderSide(
                  color: c.outline.withValues(alpha: 0.3),
                  width: g.cardBorderWidth,
                )
                : BorderSide.none,
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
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
      side: BorderSide(color: effectiveBorderColor, width: 1.5),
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
      if (c.timetableAccents != null) TimetableTheme(
          c.timetableAccents!,
          areas: AreaColors.from(
            c.timetableAccents!,
            primary: primary,
            background: background,
          ),
        ),
    ],
  );
}

class ThemeService extends ChangeNotifier {
  static final ThemeService _instance = ThemeService._internal();
  factory ThemeService() => _instance;
  ThemeService._internal();

  AppTheme _currentTheme = AppTheme.githubDark;
  ThemeMode _currentThemeMode = ThemeMode.system;
  final Map<(AppTheme, Brightness), ThemeData> _themeCache = {};
  AppTheme get currentTheme => _currentTheme;
  ThemeMode get currentThemeMode => _currentThemeMode;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final themeName = prefs.getString(StorageKeys.selectedThemeName);

    if (themeName != null) {
      _currentTheme = AppTheme.values.firstWhere(
        (e) => e.name == themeName,
        orElse: () => AppTheme.githubDark,
      );
    } else {
      // Migrate from old integer-based storage
      final oldIndex = prefs.getInt(StorageKeys.selectedTheme);
      if (oldIndex != null) {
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

  Future<void> setTheme(AppTheme theme) async {
    // Startup sets the same theme twice; skip the write and rebuild.
    if (theme == _currentTheme) return;
    _currentTheme = theme;
    final prefs = await SharedPreferences.getInstance();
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
      () => _buildTheme(_themeColors[theme]!.light),
    );
  }

  ThemeData getDarkThemeData(AppTheme theme) {
    return _themeCache.putIfAbsent(
      (theme, Brightness.dark),
      () => _buildTheme(_themeColors[theme]!.dark),
    );
  }
}

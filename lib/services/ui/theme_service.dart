import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/app_theme.dart';

export '../../models/app_theme.dart';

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
  final Color? chipBgColor;
  final Color? headingRowColor;
  final Color? dataRowColor;
  final Color? collapsedIconColor;
  final Color? buttonForeground;
  final Color? chipSecondaryLabel;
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
    this.chipBgColor,
    this.headingRowColor,
    this.dataRowColor,
    this.collapsedIconColor,
    this.buttonForeground,
    this.chipSecondaryLabel,
    this.appBarForeground,
    this.surfaceContainerHighest,
    this.surfaceContainer,
    this.surfaceContainerHigh,
    this.surfaceContainerLow,
    this.timetableAccents,
    this.geometry = const ThemeGeometry(),
  });
}

// The timetable accents are computed, not picked by eye: the first six stay
// apart for red-green colour blindness and none is close to the error red.
// test/theme_colours_test.dart checks every theme.
const _themeColors = <AppTheme, ({_ThemeColors dark, _ThemeColors light})>{
  AppTheme.githubDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF0D1117),
      surface: Color(0xFF161B22),
      primary: Color(0xFF58A6FF),
      secondary: Color(0xFF56D364),
      tertiary: Color(0xFFD29922),
      onTertiary: Color(0xFF0D1117),
      error: Color(0xFFFF6B6B),
      onPrimary: Color(0xFF0D1117),
      onSecondary: Color(0xFF0D1117),
      onSurface: Color(0xFFF0F6FC),
      onError: Color(0xFF0D1117),
      outline: Color(0xFF30363D),
      inputFill: Color(0xFF21262D),
      labelColor: Color(0xFF8B949E),
      hintColor: Color(0xFF6E7681),
      headingRowColor: Color(0xFF21262D),
      dataRowColor: Color(0xFF161B22),
      timetableAccents: [
        Color(0xFF3B8CE4),
        Color(0xFF9CF687),
        Color(0xFFD19924),
        Color(0xFFE15FA0),
        Color(0xFF35CEC0),
        Color(0xFFBE9CFE),
        Color(0xFF3AB756),
        Color(0xFFFEB25E),
        Color(0xFFD96C1B),
        Color(0xFF83C9FE),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 16,
        cardBorderWidth: 1,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFF6F8FA),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF0969DA),
      secondary: Color(0xFF1F883D),
      tertiary: Color(0xFF9A6700),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFDA3633),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF24292F),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFD0D7DE),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF656D76),
      hintColor: Color(0xFF8C959F),
      chipBgColor: Color(0xFFF6F8FA),
      headingRowColor: Color(0xFFF6F8FA),
      dataRowColor: Color(0xFFFFFFFF),
      timetableAccents: [
        Color(0xFF276BE7),
        Color(0xFF9A6700),
        Color(0xFF7E2EA7),
        Color(0xFFDA1877),
        Color(0xFF015813),
        Color(0xFF197A82),
        Color(0xFF074CC1),
        Color(0xFF26843B),
        Color(0xFFA92F57),
        Color(0xFFB342A3),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 16,
        cardBorderWidth: 1,
      ),
    ),
  ),
  AppTheme.draculaDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF21222C),
      surface: Color(0xFF343746),
      primary: Color(0xFFBD93F9),
      secondary: Color(0xFF50FA7B),
      tertiary: Color(0xFFFFB86C),
      onTertiary: Color(0xFF282A36),
      error: Color(0xFFFF5555),
      onPrimary: Color(0xFF282A36),
      onSecondary: Color(0xFF282A36),
      onSurface: Color(0xFFF8F8F2),
      onError: Color(0xFF282A36),
      outline: Color(0xFF515470),
      inputFill: Color(0xFF2B2D3A),
      labelColor: Color(0xFF8BE9FD),
      hintColor: Color(0xFF6272A4),
      headingRowColor: Color(0xFF44475A),
      dataRowColor: Color(0xFF282A36),
      collapsedIconColor: Color(0xFF6272A4),
      timetableAccents: [
        Color(0xFFA4A4FE),
        Color(0xFFFF79C7),
        Color(0xFFDCE555),
        Color(0xFF8EEBFF),
        Color(0xFF0DD987),
        Color(0xFFF69F35),
        Color(0xFF72B0D3),
        Color(0xFFE7ADFC),
        Color(0xFFF9B79C),
        Color(0xFF48FF88),
      ],
      geometry: ThemeGeometry(
        cardRadius: 14,
        buttonRadius: 10,
        dialogRadius: 20,
        inputRadius: 14,
        chipRadius: 20,
        cardElevation: 3,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFF0F0E8),
      surface: Color(0xFFFAFAF6),
      primary: Color(0xFF7C4DFF),
      secondary: Color(0xFF1A7F37),
      tertiary: Color(0xFFC4841D),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFFF5555),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFF282A36),
      onSurface: Color(0xFF282A36),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFF44475A),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF6272A4),
      hintColor: Color(0xFF44475A),
      headingRowColor: Color(0xFFFFFFFF),
      dataRowColor: Color(0xFFF8F8F2),
      collapsedIconColor: Color(0xFF44475A),
      timetableAccents: [
        Color(0xFF7B5BD2),
        Color(0xFF068158),
        Color(0xFF971168),
        Color(0xFF0D5A8E),
        Color(0xFFA15D05),
        Color(0xFF504501),
        Color(0xFF03632A),
        Color(0xFF5E6EA0),
        Color(0xFFCF2A6F),
        Color(0xFF8B39A2),
      ],
      geometry: ThemeGeometry(
        cardRadius: 14,
        buttonRadius: 10,
        dialogRadius: 20,
        inputRadius: 14,
        chipRadius: 20,
        cardElevation: 3,
      ),
    ),
  ),
  AppTheme.nordDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF242933),
      surface: Color(0xFF353C4A),
      primary: Color(0xFF8FB8EA),
      secondary: Color(0xFFA9D08A),
      tertiary: Color(0xFFF0CF85),
      onTertiary: Color(0xFF2E3440),
      error: Color(0xFFBF616A),
      onPrimary: Color(0xFF2E3440),
      onSecondary: Color(0xFF2E3440),
      onSurface: Color(0xFFECEFF4),
      onError: Color(0xFFECEFF4),
      outline: Color(0xFF434C5E),
      inputFill: Color(0xFF434C5E),
      borderColor: Color(0xFF4C566A),
      labelColor: Color(0xFFA9BBD3),
      hintColor: Color(0xFF616E88),
      headingRowColor: Color(0xFF434C5E),
      dataRowColor: Color(0xFF3B4252),
      timetableAccents: [
        Color(0xFF24BCFE),
        Color(0xFFC7E999),
        Color(0xFFCFD0FF),
        Color(0xFF41C691),
        Color(0xFFFF87D3),
        Color(0xFFEF9B5A),
        Color(0xFFFFB3D8),
        Color(0xFFC4A0ED),
        Color(0xFFEFC56F),
        Color(0xFF7CD8E0),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 18,
        cardBorderWidth: 0.5,
        headingWeight: FontWeight.w500,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFE5E9F0),
      surface: Color(0xFFF8F9FC),
      primary: Color(0xFF3F6FB5),
      secondary: Color(0xFF4F8A3E),
      tertiary: Color(0xFFB07D1E),
      onTertiary: Color(0xFF2E3440),
      error: Color(0xFFBF616A),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFF2E3440),
      onSurface: Color(0xFF2E3440),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFD8DEE9),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF4C566A),
      hintColor: Color(0xFF7B88A1),
      headingRowColor: Color(0xFFFFFFFF),
      dataRowColor: Color(0xFFECEFF4),
      timetableAccents: [
        Color(0xFF1F73BE),
        Color(0xFFBB3B92),
        Color(0xFF467D40),
        Color(0xFF5E3280),
        Color(0xFF803F00),
        Color(0xFF044F4C),
        Color(0xFF9D6113),
        Color(0xFF267480),
        Color(0xFF5C50B1),
        Color(0xFF9B2262),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 18,
        cardBorderWidth: 0.5,
        headingWeight: FontWeight.w500,
      ),
    ),
  ),
  AppTheme.tokyoNightDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF16161E),
      surface: Color(0xFF292E42),
      primary: Color(0xFF7AA2F7),
      secondary: Color(0xFF9ECE6A),
      tertiary: Color(0xFFE0AF68),
      onTertiary: Color(0xFF1A1B26),
      error: Color(0xFFF7768E),
      onPrimary: Color(0xFF1A1B26),
      onSecondary: Color(0xFF1A1B26),
      onSurface: Color(0xFFC0CAF5),
      onError: Color(0xFFC0CAF5),
      outline: Color(0xFF3D4260),
      inputFill: Color(0xFF1E2030),
      borderColor: Color(0xFF414868),
      labelColor: Color(0xFF7DCFFF),
      hintColor: Color(0xFF565F89),
      headingRowColor: Color(0xFF32344A),
      dataRowColor: Color(0xFF24283B),
      buttonForeground: Color(0xFF1A1B26),
      chipSecondaryLabel: Color(0xFF1A1B26),
      timetableAccents: [
        Color(0xFF5F9EFC),
        Color(0xFFF8D074),
        Color(0xFF91EEEC),
        Color(0xFFED8746),
        Color(0xFFD5AFDD),
        Color(0xFF5FB582),
        Color(0xFF6DD5B4),
        Color(0xFF7DCCFE),
        Color(0xFFF17ED9),
        Color(0xFF0EAFCD),
      ],
      geometry: ThemeGeometry(
        cardRadius: 12,
        buttonRadius: 8,
        dialogRadius: 16,
        inputRadius: 12,
        chipRadius: 20,
        cardElevation: 1,
        cardBorderWidth: 0.5,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFF0F0F5),
      surface: Color(0xFFFCFCFF),
      primary: Color(0xFF3D59A1),
      secondary: Color(0xFF33635C),
      tertiary: Color(0xFF8F5E15),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFCC517A),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF1A1B26),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFE1E2E7),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF6172B0),
      hintColor: Color(0xFFA9B1D6),
      headingRowColor: Color(0xFFF7F7F7),
      dataRowColor: Color(0xFFFFFFFF),
      timetableAccents: [
        Color(0xFF21459E),
        Color(0xFF97671F),
        Color(0xFF0A4E40),
        Color(0xFF884EC3),
        Color(0xFF822001),
        Color(0xFF307C8A),
        Color(0xFF2F6A4B),
        Color(0xFF015E7B),
        Color(0xFF972D77),
        Color(0xFF186DE1),
      ],
      geometry: ThemeGeometry(
        cardRadius: 12,
        buttonRadius: 8,
        dialogRadius: 16,
        inputRadius: 12,
        chipRadius: 20,
        cardElevation: 1,
        cardBorderWidth: 0.5,
      ),
    ),
  ),
  AppTheme.gruvboxDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF1A1C1D),
      surface: Color(0xFF2C2E2B),
      primary: Color(0xFFFABD2F),
      secondary: Color(0xFF98971A),
      tertiary: Color(0xFF458588),
      onTertiary: Color(0xFFEBDBB2),
      error: Color(0xFFCC241D),
      onPrimary: Color(0xFF1D2021),
      onSecondary: Color(0xFF1D2021),
      onSurface: Color(0xFFEBDBB2),
      onError: Color(0xFFEBDBB2),
      outline: Color(0xFF3C3836),
      inputFill: Color(0xFF222423),
      borderColor: Color(0xFF504945),
      labelColor: Color(0xFF83A598),
      hintColor: Color(0xFF665C54),
      headingRowColor: Color(0xFF3C3836),
      dataRowColor: Color(0xFF282828),
      timetableAccents: [
        Color(0xFFD99001),
        Color(0xFF61AF77),
        Color(0xFFE0C3ED),
        Color(0xFF46B4EF),
        Color(0xFFD6E765),
        Color(0xFFFF74BB),
        Color(0xFFBBB73F),
        Color(0xFFFBC02C),
        Color(0xFF95C8AD),
        Color(0xFFFEAA7E),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 14,
        cardElevation: 0,
        cardBorderWidth: 1.5,
        headingWeight: FontWeight.w700,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFF2E5BC),
      surface: Color(0xFFFBF1C7),
      primary: Color(0xFFB57614),
      secondary: Color(0xFF79740E),
      tertiary: Color(0xFF076678),
      onTertiary: Color(0xFFFBF1C7),
      error: Color(0xFF9D0006),
      onPrimary: Color(0xFFFBF1C7),
      onSecondary: Color(0xFFFBF1C7),
      onSurface: Color(0xFF3C3836),
      onError: Color(0xFFFBF1C7),
      outline: Color(0xFFD5C4A1),
      inputFill: Color(0xFFF2E5BC),
      labelColor: Color(0xFF076678),
      hintColor: Color(0xFFBDAE93),
      headingRowColor: Color(0xFFF2E5BC),
      dataRowColor: Color(0xFFFBF1C7),
      timetableAccents: [
        Color(0xFF6C2700),
        Color(0xFF004C45),
        Color(0xFF057498),
        Color(0xFF856701),
        Color(0xFFB14766),
        Color(0xFF71287D),
        Color(0xFF3E7450),
        Color(0xFF9E015B),
        Color(0xFF556004),
        Color(0xFF654607),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 14,
        cardElevation: 0,
        cardBorderWidth: 1.5,
        headingWeight: FontWeight.w700,
      ),
    ),
  ),
  AppTheme.catppuccinDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF181825),
      surface: Color(0xFF313244),
      primary: Color(0xFFCBA6F7),
      secondary: Color(0xFFA6E3A1),
      tertiary: Color(0xFFF9E2AF),
      onTertiary: Color(0xFF1E1E2E),
      error: Color(0xFFF38BA8),
      onPrimary: Color(0xFF1E1E2E),
      onSecondary: Color(0xFF1E1E2E),
      onSurface: Color(0xFFCDD6F4),
      onError: Color(0xFFCDD6F4),
      outline: Color(0xFF45475A),
      inputFill: Color(0xFF232336),
      borderColor: Color(0xFF585B70),
      labelColor: Color(0xFF89B4FA),
      hintColor: Color(0xFF6C7086),
      headingRowColor: Color(0xFF45475A),
      dataRowColor: Color(0xFF313244),
      timetableAccents: [
        Color(0xFFAC95F7),
        Color(0xFF58C0C8),
        Color(0xFFCF9874),
        Color(0xFFFAC8F4),
        Color(0xFFFBD363),
        Color(0xFF6AFBB0),
        Color(0xFF91BBFE),
        Color(0xFFFD821D),
        Color(0xFF90DFD1),
        Color(0xFFFAB387),
      ],
      geometry: ThemeGeometry(
        cardRadius: 16,
        buttonRadius: 12,
        dialogRadius: 24,
        inputRadius: 16,
        chipRadius: 24,
        cardElevation: 0,
        cardBorderWidth: 1,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFE6E9EF),
      surface: Color(0xFFF5F5FA),
      primary: Color(0xFF8839EF),
      secondary: Color(0xFF40A02B),
      tertiary: Color(0xFFDF8E1D),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFD20F39),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF4C4F69),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFDCE0E8),
      inputFill: Color(0xFFE6E9EF),
      labelColor: Color(0xFF1E66F5),
      hintColor: Color(0xFF9CA0B0),
      headingRowColor: Color(0xFFE6E9EF),
      dataRowColor: Color(0xFFEFF1F5),
      timetableAccents: [
        Color(0xFF8811C0),
        Color(0xFF03688F),
        Color(0xFFA00659),
        Color(0xFF724005),
        Color(0xFF297C16),
        Color(0xFF3E57F9),
        Color(0xFFB54F02),
        Color(0xFF317966),
        Color(0xFFD00781),
        Color(0xFFB136B8),
      ],
      geometry: ThemeGeometry(
        cardRadius: 16,
        buttonRadius: 12,
        dialogRadius: 24,
        inputRadius: 16,
        chipRadius: 24,
        cardElevation: 0,
        cardBorderWidth: 1,
      ),
    ),
  ),
  AppTheme.solarizedDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF00212B),
      surface: Color(0xFF0A3847),
      primary: Color(0xFF2E9CDB),
      secondary: Color(0xFF2AA198),
      tertiary: Color(0xFFB58900),
      onTertiary: Color(0xFF002B36),
      error: Color(0xFFDC322F),
      onPrimary: Color(0xFFFDF6E3),
      onSecondary: Color(0xFF002B36),
      onSurface: Color(0xFFFDF6E3),
      onError: Color(0xFFFDF6E3),
      outline: Color(0xFF586E75),
      inputFill: Color(0xFF073642),
      labelColor: Color(0xFF93A1A1),
      hintColor: Color(0xFF657B83),
      headingRowColor: Color(0xFF073642),
      dataRowColor: Color(0xFF002B36),
      timetableAccents: [
        Color(0xFF15ABFA),
        Color(0xFFF0880C),
        Color(0xFFBED715),
        Color(0xFFF27AC5),
        Color(0xFFC4C1FF),
        Color(0xFF74EFD6),
        Color(0xFFDEB543),
        Color(0xFFFEA5CB),
        Color(0xFF70ADA4),
        Color(0xFF86CAD7),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 16,
        cardElevation: 1,
        cardBorderWidth: 0.5,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFFDF6E3),
      surface: Color(0xFFEEE8D5),
      primary: Color(0xFF2078B8),
      secondary: Color(0xFF2AA198),
      tertiary: Color(0xFFB58900),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFDC322F),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF002B36),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFF93A1A1),
      inputFill: Color(0xFFEEE8D5),
      labelColor: Color(0xFF586E75),
      hintColor: Color(0xFF93A1A1),
      headingRowColor: Color(0xFFEEE8D5),
      dataRowColor: Color(0xFFFDF6E3),
      timetableAccents: [
        Color(0xFF043593),
        Color(0xFF374701),
        Color(0xFF754BBA),
        Color(0xFF995002),
        Color(0xFFBC1F6E),
        Color(0xFF096E87),
        Color(0xFF68673A),
        Color(0xFF244162),
        Color(0xFF0D5A51),
        Color(0xFF990D45),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 16,
        cardElevation: 1,
        cardBorderWidth: 0.5,
      ),
    ),
  ),
  AppTheme.arcticFrost: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF070F18),
      surface: Color(0xFF142538),
      primary: Color(0xFF5FE0F2),
      secondary: Color(0xFF8AB4FF),
      tertiary: Color(0xFFFF9CCB),
      onTertiary: Color(0xFF0B1621),
      error: Color(0xFFFF8A94),
      onPrimary: Color(0xFF0B1621),
      onSecondary: Color(0xFF0B1621),
      onSurface: Color(0xFFD8DEE9),
      onError: Color(0xFF0B1621),
      outline: Color(0xFF2E4057),
      cardElevation: 1,
      buttonElevation: 0,
      inputFill: Color(0xFF0F1C2A),
      labelColor: Color(0xFF8FC7DA),
      hintColor: Color(0xFF4C6A85),
      focusedBorderWidth: 1,
      headingRowColor: Color(0xFF172638),
      dataRowColor: Color(0xFF0F1C2A),
      appBarForeground: Color(0xFFA6E9F5),
      surfaceContainerHighest: Color(0xFF2E4057),
      surfaceContainer: Color(0xFF1A2D42),
      surfaceContainerHigh: Color(0xFF24374D),
      surfaceContainerLow: Color(0xFF0D1925),
      timetableAccents: [
        Color(0xFF71F1FF),
        Color(0xFFE2764A),
        Color(0xFF37B793),
        Color(0xFFFAD876),
        Color(0xFF7199E7),
        Color(0xFFDDAED0),
        Color(0xFF99CBF4),
        Color(0xFFB7A1FE),
        Color(0xFF7AE4B1),
        Color(0xFFFBB386),
      ],
      geometry: ThemeGeometry(
        cardRadius: 14,
        buttonRadius: 10,
        dialogRadius: 20,
        inputRadius: 14,
        chipRadius: 22,
        cardElevation: 2,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFE8F0F6),
      surface: Color(0xFFF8FBFF),
      primary: Color(0xFF0B7F9C),
      secondary: Color(0xFF3B6FD4),
      tertiary: Color(0xFFC2477F),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFC93F4C),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF2E3440),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFD0DBE6),
      inputFill: Color(0xFFF5F9FC),
      labelColor: Color(0xFF3A7186),
      hintColor: Color(0xFF6B8499),
      headingRowColor: Color(0xFFE8F0F6),
      dataRowColor: Color(0xFFF8FBFF),
      timetableAccents: [
        Color(0xFF024B63),
        Color(0xFF774C04),
        Color(0xFF722DA4),
        Color(0xFF01814D),
        Color(0xFFC23B91),
        Color(0xFF3767E7),
        Color(0xFF8D1650),
        Color(0xFFA85602),
        Color(0xFF1A6A6D),
        Color(0xFF3271AB),
      ],
      geometry: ThemeGeometry(
        cardRadius: 14,
        buttonRadius: 10,
        dialogRadius: 20,
        inputRadius: 14,
        chipRadius: 22,
        cardElevation: 2,
      ),
    ),
  ),
  AppTheme.amoledDark: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF000000),
      surface: Color(0xFF141414),
      primary: Color(0xFF8B93FF),
      secondary: Color(0xFF4ADE80),
      tertiary: Color(0xFFFBBF24),
      onTertiary: Color(0xFF000000),
      error: Color(0xFFFF6B6B),
      onPrimary: Color(0xFF000000),
      onSecondary: Color(0xFF000000),
      onSurface: Color(0xFFE8E8E8),
      onError: Color(0xFF000000),
      outline: Color(0xFF252525),
      cardElevation: 0,
      buttonElevation: 0,
      inputFill: Color(0xFF0A0A0A),
      labelColor: Color(0xFF8A8A8A),
      hintColor: Color(0xFF555555),
      headingRowColor: Color(0xFF0D0D0D),
      dataRowColor: Color(0xFF050505),
      surfaceContainerHighest: Color(0xFF1F1F1F),
      surfaceContainer: Color(0xFF141414),
      surfaceContainerHigh: Color(0xFF1A1A1A),
      surfaceContainerLow: Color(0xFF070707),
      timetableAccents: [
        Color(0xFF8E8EFC),
        Color(0xFF4CF192),
        Color(0xFFF574B9),
        Color(0xFF1FD6F2),
        Color(0xFFF0C933),
        Color(0xFFE5801B),
        Color(0xFFCF96FF),
        Color(0xFFD55785),
        Color(0xFF25B0E0),
        Color(0xFF2BD099),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 12,
        cardElevation: 0,
        cardBorderWidth: 1,
      ),
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFF6F6F8),
      surface: Color(0xFFFFFFFF),
      primary: Color(0xFF5046E5),
      secondary: Color(0xFF16A34A),
      tertiary: Color(0xFFD97706),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFDC2626),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF171717),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFE0E0E0),
      cardElevation: 0,
      buttonElevation: 0,
      inputFill: Color(0xFFF5F5F5),
      labelColor: Color(0xFF555555),
      hintColor: Color(0xFF999999),
      headingRowColor: Color(0xFFF0F0F0),
      dataRowColor: Color(0xFFFAFAFA),
      surfaceContainerHighest: Color(0xFFE0E0E0),
      surfaceContainer: Color(0xFFF0F0F0),
      surfaceContainerHigh: Color(0xFFE8E8E8),
      surfaceContainerLow: Color(0xFFFFFFFF),
      timetableAccents: [
        Color(0xFF425CFE),
        Color(0xFFD81876),
        Color(0xFF8C10C9),
        Color(0xFF0E7697),
        Color(0xFF7F3800),
        Color(0xFF237F26),
        Color(0xFFAB5A07),
        Color(0xFF046547),
        Color(0xFFAD0E53),
        Color(0xFF035598),
      ],
      geometry: ThemeGeometry(
        cardRadius: 10,
        buttonRadius: 8,
        dialogRadius: 14,
        inputRadius: 10,
        chipRadius: 12,
        cardElevation: 0,
        cardBorderWidth: 1,
      ),
    ),
  ),
  AppTheme.sunset: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF1D1220),
      surface: Color(0xFF2C1B2E),
      primary: Color(0xFFFF9A62),
      secondary: Color(0xFFFFC95E),
      tertiary: Color(0xFFF57FC4),
      onTertiary: Color(0xFF1D1220),
      error: Color(0xFFFF5C75),
      onPrimary: Color(0xFF1D1220),
      onSecondary: Color(0xFF1D1220),
      onSurface: Color(0xFFFBEAE6),
      onError: Color(0xFF1D1220),
      outline: Color(0xFF573A55),
      inputFill: Color(0xFF241626),
      labelColor: Color(0xFFD9A9B5),
      hintColor: Color(0xFF8F6C80),
      headingRowColor: Color(0xFF3A2440),
      dataRowColor: Color(0xFF241626),
      timetableAccents: [
        Color(0xFFDD742D),
        Color(0xFFF57FC5),
        Color(0xFFFDD165),
        Color(0xFF70EDEC),
        Color(0xFF7DBC7A),
        Color(0xFF7DB2FF),
        Color(0xFFFEBBA4),
        Color(0xFFBFC847),
        Color(0xFFAB8AF6),
        Color(0xFFFE906E),
      ],
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFFFF1EA),
      surface: Color(0xFFFFFAF7),
      primary: Color(0xFFC2491D),
      secondary: Color(0xFFA66A00),
      tertiary: Color(0xFFB03A8C),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFC4233F),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF3A1F2B),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFE8CFC6),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF85566A),
      hintColor: Color(0xFFA98894),
      headingRowColor: Color(0xFFFFFFFF),
      dataRowColor: Color(0xFFFFF1EA),
      timetableAccents: [
        Color(0xFFBC4E02),
        Color(0xFF476BD5),
        Color(0xFF0A7776),
        Color(0xFF644700),
        Color(0xFF822991),
        Color(0xFFDA077B),
        Color(0xFF1B5D34),
        Color(0xFF8A5C4B),
        Color(0xFF6D43C4),
        Color(0xFF5E7618),
      ],
    ),
  ),
  AppTheme.forest: (
    dark: _ThemeColors(
      brightness: Brightness.dark,
      background: Color(0xFF0F1A14),
      surface: Color(0xFF1A2A21),
      primary: Color(0xFF7EDC9A),
      secondary: Color(0xFFE3C567),
      tertiary: Color(0xFFF0A36B),
      onTertiary: Color(0xFF0F1A14),
      error: Color(0xFFFF7B72),
      onPrimary: Color(0xFF0F1A14),
      onSecondary: Color(0xFF0F1A14),
      onSurface: Color(0xFFE6F2E8),
      onError: Color(0xFF0F1A14),
      outline: Color(0xFF35503F),
      inputFill: Color(0xFF142119),
      labelColor: Color(0xFF9DBFA8),
      hintColor: Color(0xFF64836F),
      headingRowColor: Color(0xFF21362A),
      dataRowColor: Color(0xFF142119),
      timetableAccents: [
        Color(0xFF50BB7F),
        Color(0xFFF789C4),
        Color(0xFF4FEBEC),
        Color(0xFFFF9823),
        Color(0xFF92AEFE),
        Color(0xFFCFE976),
        Color(0xFFCD894E),
        Color(0xFFB488E2),
        Color(0xFF54C6E1),
        Color(0xFFDDC166),
      ],
    ),
    light: _ThemeColors(
      brightness: Brightness.light,
      background: Color(0xFFEDF6EE),
      surface: Color(0xFFFAFDF9),
      primary: Color(0xFF23783F),
      secondary: Color(0xFF8A6A0B),
      tertiary: Color(0xFFB0541C),
      onTertiary: Color(0xFFFFFFFF),
      error: Color(0xFFC4302B),
      onPrimary: Color(0xFFFFFFFF),
      onSecondary: Color(0xFFFFFFFF),
      onSurface: Color(0xFF17281D),
      onError: Color(0xFFFFFFFF),
      outline: Color(0xFFC6DACA),
      inputFill: Color(0xFFFFFFFF),
      labelColor: Color(0xFF48664F),
      hintColor: Color(0xFF86A08C),
      headingRowColor: Color(0xFFFFFFFF),
      dataRowColor: Color(0xFFEDF6EE),
      timetableAccents: [
        Color(0xFF2D8147),
        Color(0xFF893E03),
        Color(0xFF055051),
        Color(0xFFB43F8A),
        Color(0xFF6730A7),
        Color(0xFF1E77B3),
        Color(0xFF4354C4),
        Color(0xFF9A025A),
        Color(0xFF8B6B10),
        Color(0xFF4E5F37),
      ],
    ),
  ),
};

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

  // One tint for everything that can be clicked. Widgets don't set their own.
  final hover = primary.withValues(alpha: isDark ? 0.09 : 0.07);
  final press = primary.withValues(alpha: isDark ? 0.14 : 0.11);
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
                  ? onContainer(primary, primaryContainer)
                  : labelColor ?? onSurface,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected)
                  ? primaryContainer
                  : surfaceContainerLow,
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color:
                states.contains(WidgetState.selected)
                    ? primary.withValues(alpha: 0.45)
                    : c.outline.withValues(alpha: 0.3),
          ),
        ),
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
              backgroundColor: c.chipBgColor ?? inputFill,
              selectedColor: primaryContainer,
              checkmarkColor: onContainer(primary, primaryContainer),
              labelStyle: textTheme.labelLarge?.copyWith(color: onSurface),
              secondaryLabelStyle: textTheme.labelLarge?.copyWith(
                color:
                    c.chipSecondaryLabel ??
                    onContainer(primary, primaryContainer),
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(g.chipRadius),
                side: BorderSide(color: c.outline.withValues(alpha: 0.3)),
              ),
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
  bool get isLightMode => _currentThemeMode == ThemeMode.light;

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

  Future<void> toggleThemeMode() async {
    final newMode =
        _currentThemeMode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    await setThemeMode(newMode);
  }

  String getThemeName(AppTheme theme) => theme.displayName;

  IconData getThemeIcon(AppTheme theme) => theme.icon;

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

import 'package:flutter/material.dart';

import '../../models/user_settings.dart' as settings;
import '../data/user_settings_service.dart';
import 'theme_service.dart';

/// Applies appearance changes to both the live app and account-scoped settings.
class ThemePreferencesController {
  ThemePreferencesController._();

  static final ThemePreferencesController _instance =
      ThemePreferencesController._();
  factory ThemePreferencesController() => _instance;

  Future<void> setTheme(AppTheme theme) =>
      _persist(ThemeService().setTheme(theme));

  Future<void> applyCustom(SavedTheme item) =>
      _persist(ThemeService().applyCustom(item));

  Future<void> removeCustom(String id) =>
      _persist(ThemeService().removeCustom(id));

  Future<void> _persist(Future<void> change) async {
    await change;
    final service = ThemeService();
    await UserSettingsService().updateThemeVariant(
      service.currentTheme,
      themes: service.savedThemes,
    );
  }

  Future<void> setThemeMode(settings.AppThemeMode mode) async {
    final materialMode = switch (mode) {
      settings.AppThemeMode.light => ThemeMode.light,
      settings.AppThemeMode.dark => ThemeMode.dark,
      settings.AppThemeMode.system => ThemeMode.system,
    };
    await ThemeService().setThemeMode(materialMode);
    await UserSettingsService().updateThemeMode(mode);
  }
}

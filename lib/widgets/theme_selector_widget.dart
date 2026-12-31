import 'common/app_dropdown.dart';
import 'package:flutter/material.dart';

import '../models/user_settings.dart' as user_settings;
import '../services/ui/responsive_service.dart';
import '../services/ui/theme_preferences_controller.dart';
import '../services/ui/theme_service.dart';
import '../utils/demo_data.dart';
import '../utils/design_constants.dart';
import 'week_print.dart';
import 'common/app_tappable.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

part 'theme_creator.dart';

class ThemeSelectorWidget extends StatelessWidget {
  const ThemeSelectorWidget({super.key});

  user_settings.AppThemeMode _settingsMode(ThemeMode mode) => switch (mode) {
    ThemeMode.light => user_settings.AppThemeMode.light,
    ThemeMode.dark => user_settings.AppThemeMode.dark,
    ThemeMode.system => user_settings.AppThemeMode.system,
  };

  String _modeDescription(user_settings.AppThemeMode mode) => switch (mode) {
    user_settings.AppThemeMode.light => 'Always use the light palette',
    user_settings.AppThemeMode.dark => 'Always use the dark palette',
    user_settings.AppThemeMode.system => 'Match this device automatically',
  };

  @override
  Widget build(BuildContext context) {
    final themeService = ThemeService();

    final preferences = ThemePreferencesController();

    return ListenableBuilder(
      listenable: themeService,
      builder: (context, _) {
        final custom = themeService.savedThemes;
        final themes = [
          AppTheme.tabulr,
          ...themeService.presets.where((t) => t != AppTheme.tabulr),
        ];
        final mode = _settingsMode(themeService.currentThemeMode);
        final platformBrightness = MediaQuery.platformBrightnessOf(context);
        final effectiveBrightness = switch (mode) {
          user_settings.AppThemeMode.light => Brightness.light,
          user_settings.AppThemeMode.dark => Brightness.dark,
          user_settings.AppThemeMode.system => platformBrightness,
        };

        Future<void> edit([SavedTheme? item]) async {
          final result = await AppDialog.open<SavedTheme>(
            context: context,
            maxWidth: 480,
            builder:
                (_) =>
                    _ThemeCreator(item: item, brightness: effectiveBrightness),
          );
          if (result != null) await preferences.applyCustom(result);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppDesign.spacingMd,
                AppDesign.spacingSm,
                AppDesign.spacingMd,
                AppDesign.spacingMd,
              ),
              child: _ModeSelector(
                mode: mode,
                description: _modeDescription(mode),
                onChanged: preferences.setThemeMode,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: AppButton(
                label: 'Create theme',
                icon: Icons.add_rounded,
                variant: AppButtonVariant.secondary,
                onTap: () => edit(),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final textScale =
                      MediaQuery.textScalerOf(context).scale(14) / 14;
                  final columns =
                      constraints.maxWidth >= 560 && textScale <= 1.35 ? 2 : 1;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppDesign.spacingMd,
                      0,
                      AppDesign.spacingMd,
                      AppDesign.spacingLg,
                    ),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: AppDesign.spacingMd,
                      crossAxisSpacing: AppDesign.spacingMd,
                      mainAxisExtent:
                          170 + 42 * (textScale - 1).clamp(0.0, 2.0),
                    ),
                    itemCount: custom.length + themes.length,
                    itemBuilder: (context, index) {
                      if (index < custom.length) {
                        final item = custom[index];
                        return Stack(
                          key: ValueKey('custom-theme-${item.id}'),
                          fit: StackFit.expand,
                          children: [
                            ThemePreviewCard(
                              theme: AppTheme.custom,
                              name: item.name,
                              themeData: themeService.preview(
                                item.seeds,
                                effectiveBrightness,
                              ),
                              effectiveBrightness: effectiveBrightness,
                              isSelected:
                                  themeService.activeCustom?.id == item.id,
                              onTap: () => preferences.applyCustom(item),
                            ),
                            PositionedDirectional(
                              end: 6,
                              top: 6,
                              child: IconButton.filledTonal(
                                tooltip: 'Edit ${item.name}',
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () => edit(item),
                              ),
                            ),
                          ],
                        );
                      }
                      final theme = themes[index - custom.length];
                      final themeData = themeService.getThemeData(
                        theme,
                        platformBrightness: platformBrightness,
                      );
                      return ThemePreviewCard(
                        key: ValueKey('theme-preview-${theme.name}'),
                        theme: theme,
                        themeData: themeData,
                        effectiveBrightness: effectiveBrightness,
                        isSelected: themeService.currentTheme == theme,
                        onTap: () => preferences.setTheme(theme),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.mode,
    required this.description,
    required this.onChanged,
  });

  final user_settings.AppThemeMode mode;
  final String description;
  final ValueChanged<user_settings.AppThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(AppDesign.spacingSm),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.38),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final available =
              box.maxWidth / MediaQuery.textScalerOf(context).scale(1);
          if (available < 255) {
            return AppDropdown<user_settings.AppThemeMode>(
              key: const ValueKey('theme-mode-selector'),
              value: mode,
              isExpanded: true,
              decoration: AppDesign.inputDecoration(context, label: 'Mode'),
              items: const [
                DropdownMenuItem(
                  value: user_settings.AppThemeMode.light,
                  child: Text('Light'),
                ),
                DropdownMenuItem(
                  value: user_settings.AppThemeMode.dark,
                  child: Text('Dark'),
                ),
                DropdownMenuItem(
                  value: user_settings.AppThemeMode.system,
                  child: Text('System'),
                ),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            );
          }
          final icons = available >= 352;
          return Row(
            children: [
              Expanded(
                child: SegmentedButton<user_settings.AppThemeMode>(
                  key: const ValueKey('theme-mode-selector'),
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment(
                      value: user_settings.AppThemeMode.light,
                      icon:
                          icons
                              ? const Icon(Icons.light_mode_outlined, size: 17)
                              : null,
                      label: const Text('Light'),
                    ),
                    ButtonSegment(
                      value: user_settings.AppThemeMode.dark,
                      icon:
                          icons
                              ? const Icon(Icons.dark_mode_outlined, size: 17)
                              : null,
                      label: const Text('Dark'),
                    ),
                    ButtonSegment(
                      value: user_settings.AppThemeMode.system,
                      icon:
                          icons
                              ? const Icon(
                                Icons.brightness_auto_outlined,
                                size: 17,
                              )
                              : null,
                      label: const Text('System'),
                    ),
                  ],
                  selected: {mode},
                  onSelectionChanged: (selection) => onChanged(selection.first),
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    textStyle: WidgetStatePropertyAll(
                      Theme.of(context).textTheme.labelMedium,
                    ),
                  ),
                ),
              ),
              if (available >= 564) ...[
                const SizedBox(width: AppDesign.spacingMd),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 180),
                  child: Text(
                    description,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

abstract final class ThemeSelectorDialog {
  static Future<void> show(BuildContext context) => AppDialog.panel<void>(
    context: context,
    title: 'Appearance',
    icon: Icons.palette_outlined,
    maxWidth: 680,
    maxHeight: MediaQuery.sizeOf(context).height * .78,
    phoneFraction: .88,
    builder: (_) => const ThemeSelectorWidget(),
  );
}

class ThemeToggleButton extends StatelessWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context) {
    final themeService = ThemeService();
    return ListenableBuilder(
      listenable: themeService,
      builder: (context, _) {
        final (icon, modeName) = switch (themeService.currentThemeMode) {
          ThemeMode.light => (Icons.light_mode_outlined, 'Light'),
          ThemeMode.dark => (Icons.dark_mode_outlined, 'Dark'),
          ThemeMode.system => (Icons.brightness_auto_outlined, 'System'),
        };
        return IconButton(
          onPressed: () => ThemeSelectorDialog.show(context),
          icon: Icon(
            icon,
            size: ResponsiveService.getAdaptiveIconSize(context, 24),
          ),
          tooltip:
              'Appearance: $modeName, '
              '${themeService.currentName}',
          iconSize: ResponsiveService.getTouchTargetSize(context),
          padding: EdgeInsets.all(
            ResponsiveService.getValue(
              context,
              mobile: 12,
              tablet: 8,
              desktop: 8,
            ),
          ),
        );
      },
    );
  }
}

class ThemePreviewCard extends StatelessWidget {
  const ThemePreviewCard({
    super.key,
    required this.theme,
    this.name,
    required this.themeData,
    required this.effectiveBrightness,
    required this.isSelected,
    required this.onTap,
  });

  final AppTheme theme;
  final String? name;
  final ThemeData themeData;
  final Brightness effectiveBrightness;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final outerScheme = Theme.of(context).colorScheme;
    final geometry =
        themeData.extension<ThemeGeometry>() ?? const ThemeGeometry();
    final radius = BorderRadius.circular(geometry.cardRadius + 2);

    return Semantics(
      button: true,
      selected: isSelected,
      excludeSemantics: true,
      label:
          '${name ?? theme.displayName} theme, ${theme.paletteLabel}, ${effectiveBrightness.name}',
      onTap: isSelected ? null : onTap,
      child: Material(
        color: Colors.transparent,
        child: AppTappable(
          onTap: isSelected ? null : onTap,
          borderRadius: radius,
          child: AnimatedContainer(
            duration: AppDesign.motionFast,
            curve: AppDesign.curveStandard,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: Border.all(
                color:
                    isSelected
                        ? outerScheme.primary
                        : outerScheme.outlineVariant,
                width: isSelected ? 2 : 1,
              ),
              boxShadow:
                  isSelected
                      ? [
                        BoxShadow(
                          color: outerScheme.primary.withValues(alpha: 0.13),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                      : null,
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Theme(
                data: themeData,
                child: Builder(
                  builder:
                      (previewContext) => _ThemePreviewContent(
                        theme: theme,
                        name: name,
                        reserveEditSpace: name != null,
                        brightness: effectiveBrightness,
                        selected: isSelected,
                      ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePreviewContent extends StatelessWidget {
  const _ThemePreviewContent({
    required this.theme,
    this.name,
    required this.brightness,
    required this.selected,
    this.reserveEditSpace = false,
  });

  final AppTheme theme;
  final String? name;
  final Brightness brightness;
  final bool selected;
  final bool reserveEditSpace;

  @override
  Widget build(BuildContext context) {
    final themeData = Theme.of(context);
    final scheme = themeData.colorScheme;
    final geometry = ThemeGeometry.of(context);
    final areas = themeData.extension<TimetableTheme>()?.areas;
    final swatches = [
      (Icons.calendar_view_week_rounded, scheme.primary),
      (Icons.school_rounded, areas?.degree ?? scheme.secondary),
      (Icons.event_rounded, areas?.calendar ?? scheme.tertiary),
      (Icons.explore_rounded, areas?.explore ?? scheme.primary),
    ];
    return ColoredBox(
      color: themeData.scaffoldBackgroundColor,
      child: Column(
        children: [
          Container(
            color: scheme.surface,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(geometry.buttonRadius),
                  ),
                  child: Icon(
                    theme.icon,
                    size: 19,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name ?? theme.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: themeData.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        theme.paletteLabel,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: themeData.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                if (reserveEditSpace)
                  const SizedBox(width: 44)
                else
                  Text(
                    brightness == Brightness.dark ? 'DARK' : 'LIGHT',
                    key: ValueKey('theme-preview-brightness-${theme.name}'),
                    style: themeData.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                      fontSize: 9,
                      letterSpacing: .7,
                    ),
                  ),
                if (selected && name == null) ...[
                  const SizedBox(width: 5),
                  Icon(Icons.check_circle, color: scheme.primary, size: 17),
                ],
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(
                          geometry.inputRadius,
                        ),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: FittedBox(
                        fit: BoxFit.fill,
                        child: WeekPrint(
                          sections: DemoData.timetable.selectedSections,
                          tile: const Size(19, 8),
                          semanticLabel: '',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              for (final (icon, color) in swatches)
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 2,
                                    ),
                                    child: Container(
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Color.lerp(
                                          scheme.surface,
                                          color,
                                          .12,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          geometry.chipRadius,
                                        ),
                                      ),
                                      child: Icon(
                                        icon,
                                        size: 15,
                                        color: readableAccent(
                                          color,
                                          Color.lerp(
                                            scheme.surface,
                                            color,
                                            .12,
                                          )!,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

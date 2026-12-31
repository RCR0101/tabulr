import 'dart:math' show min;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/theme_service.dart';
import 'area_accent.dart';
import '../widgets/app_workspaces.dart';
import '../widgets/workspace_navigation_scope.dart';
import '../widgets/common/tabulr_mark.dart';

class AppDesign {
  AppDesign._();

  /// Applies `tabular-nums` so times, credits, CGPAs, and seat numbers align
  /// vertically across rows and columns.
  static TextStyle tabular(TextStyle style) =>
      style.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);

  // Include the page gutters in the width so headers and scrolling content
  // share the same left and right edges.
  static const listBounds = BoxConstraints(maxWidth: 1000);
  static const boardBounds = BoxConstraints(maxWidth: 1180);
  static const pageGutter = spacingMd;

  // Border radii
  static const double radiusXxs = 2.0;
  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 20.0;

  static final BorderRadius borderRadiusXxs = BorderRadius.circular(radiusXxs);
  static final BorderRadius borderRadiusXs = BorderRadius.circular(radiusXs);
  static final BorderRadius borderRadiusSm = BorderRadius.circular(radiusSm);
  static final BorderRadius borderRadiusMd = BorderRadius.circular(radiusMd);
  static final BorderRadius borderRadiusLg = BorderRadius.circular(radiusLg);

  /// End caps on tags, progress tracks, dots and accent strokes stay fully
  /// rounded independent of the surrounding card geometry.
  static const pillBorderRadius = BorderRadius.all(Radius.circular(999));

  /// Grid blocks, dashed alternatives and drag previews share the same curve.
  /// Keep flat sides on the shortest one-hour blocks and the thinnest lanes.
  static BorderRadius blockBorderRadius(BuildContext context, {double? height, double? width}) {
    final radius = ThemeGeometry.of(context).cardRadius * .75;
    return BorderRadius.circular(
      radius.clamp(4.0, min(height ?? 44, width ?? 44) < 44 ? 6.0 : 12.0),
    );
  }

  static BorderRadius cardBorderRadius(BuildContext context) =>
      BorderRadius.circular(ThemeGeometry.of(context).cardRadius);

  static BorderRadius buttonBorderRadius(BuildContext context) =>
      BorderRadius.circular(ThemeGeometry.of(context).buttonRadius);

  static BorderRadius inputBorderRadius(
    BuildContext context, {
    bool dense = false,
  }) {
    final radius = ThemeGeometry.of(context).inputRadius;
    return BorderRadius.circular(
      dense ? (radius - 4).clamp(4.0, radius) : radius,
    );
  }

  static BorderRadius chipBorderRadius(BuildContext context) =>
      BorderRadius.circular(ThemeGeometry.of(context).chipRadius);

  /// Radius for small accents nested inside a card (icon holders, swatches,
  /// progress bars): a step tighter than the card so the two read as one shape.
  static BorderRadius innerBorderRadius(BuildContext context) =>
      BorderRadius.circular(
        (ThemeGeometry.of(context).cardRadius - 4).clamp(3.0, 8.0),
      );

  static const double iconSizeSm = 18.0;
  static const double iconSizeMd = 20.0;

  // Component dimensions
  static const double maxDialogWidth = 460.0;
  static const double buttonHeight = 48.0;
  static const double navBarHeight = 64.0;

  // Padding scale
  static const double spacingXxs = 2.0;
  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;
  static const double spacingXxl = 48.0;

  // Animation durations
  static const Duration animDurationFast = Duration(milliseconds: 140);
  static const Duration animDurationNormal = Duration(milliseconds: 200);
  static const Curve animCurve = Curves.easeOutCubic;

  // Sidebar dimensions
  static const double sidebarWidth = 232.0;
  static const double sidebarCollapsedWidth = 76.0;

  // Opacity levels for text/icon emphasis (0.70 meets WCAG AA >= 4.5:1 on M3 light surfaces).
  static const double opacityHigh = 0.87;
  static const double opacityMedium = 0.7;
  static const double opacityLow = 0.38;
  static const double opacityDivider = 0.12;

  static const double elevationNone = 0.0;

  // Semantic color helpers that work with any theme
  static Color success(BuildContext context) =>
      Theme.of(context).colorScheme.secondary;
  static Color warning(BuildContext context) =>
      Color.lerp(Colors.orange, Theme.of(context).colorScheme.primary, 0.2)!;
  static Color info(BuildContext context) =>
      Theme.of(context).colorScheme.primary;
  static Color danger(BuildContext context) =>
      Theme.of(context).colorScheme.error;
  static Color muted(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withValues(alpha: opacityMedium);
  static Color dividerColor(BuildContext context) =>
      Theme.of(context).colorScheme.outline.withValues(alpha: opacityDivider);

  // ── Standardized input decoration ──────────────────────────────────
  /// Text inside a compact field: [size], but 16px on phones, where iOS Safari
  /// zooms the page for anything smaller.
  static TextStyle fieldText(
    BuildContext context, {
    double size = 13,
    FontWeight? weight,
  }) => TextStyle(
    fontSize: ResponsiveService.isMobile(context) ? 16 : size,
    fontWeight: weight,
  );

  static InputDecoration inputDecoration(
    BuildContext context, {
    String? label,
    String? hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
    bool dense = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final inputTheme = Theme.of(context).inputDecorationTheme;
    final radius = inputBorderRadius(context, dense: dense);
    final borderAlpha = dense ? 0.45 : 0.65;
    return InputDecoration(
      labelText: label,
      hintText: hint,
      // Flutter hides the hint while the label rests inside the field, so a
      // field with both showed no placeholder until it was focused.
      floatingLabelBehavior:
          label != null && hint != null ? FloatingLabelBehavior.always : null,
      hintStyle:
          dense
              ? TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              )
              : null,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      isDense: dense,
      filled: true,
      fillColor: inputTheme.fillColor ?? scheme.surfaceContainerLow,
      border: OutlineInputBorder(borderRadius: radius),
      enabledBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: borderAlpha),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
      contentPadding:
          dense
              ? const EdgeInsets.symmetric(
                horizontal: spacingSm + 4,
                vertical: spacingSm + 2,
              )
              : const EdgeInsets.symmetric(
                horizontal: spacingMd,
                vertical: spacingSm + 4,
              ),
    );
  }

  // ── Standardized card decoration ───────────────────────────────────
  /// Cards have no outline, so their colour has to stand out: from the page, or
  /// from the pop-up they are in, which is itself the colour of a card.
  static Color cardColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ModalRoute.of(context) is PopupRoute
        ? scheme.surfaceContainer
        : scheme.surface;
  }

  static BoxDecoration cardDecoration(
    BuildContext context, {
    bool selected = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final geometry = ThemeGeometry.of(context);
    return BoxDecoration(
      color: cardColor(context),
      borderRadius: cardBorderRadius(context),
      border:
          selected
              ? Border.all(color: scheme.primary.withValues(alpha: 0.55))
              : null,
      boxShadow:
          geometry.cardElevation <= 0
              ? null
              : [
                BoxShadow(
                  color: scheme.shadow.withValues(
                    alpha:
                        Theme.of(context).brightness == Brightness.dark
                            ? 0.16
                            : 0.07,
                  ),
                  blurRadius: geometry.cardElevation * 4,
                  offset: Offset(0, geometry.cardElevation),
                ),
              ],
    );
  }

  // ── Standardized AppBar ────────────────────────────────────────────
  /// Builds the app's standard [AppBar]. Pass [title] for a plain text title,
  /// or [titleWidget] for a custom title (e.g. [appLogo] or [iconTitle]).
  /// Both may be omitted for a title-less app bar.
  static PreferredSizeWidget appBar(
    BuildContext context, {
    String? title,
    Widget? titleWidget,
    List<Widget>? actions,
    Widget? leading,
    bool centerTitle = false,
    PreferredSizeWidget? bottom,
    bool slim = false,
  }) {
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final workspaceSearch =
        workspace?.mobile == true
            ? IconButton(
              onPressed: workspace!.onSearch,
              icon: const Icon(Icons.search_rounded),
              tooltip: 'Search anything',
            )
            : null;
    // The shell already names the page. Phones keep the title unless the tab
    // strip shows it. Custom title widgets are controls, so they stay.
    var shownTitle = titleWidget ?? (title != null ? Text(title) : null);
    if (workspace != null && (titleWidget == null || titleWidget is _IconTitle)) {
      if (!workspace.mobile) {
        shownTitle = null;
      } else if (workspace.entries.length > 1) {
        shownTitle = FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(workspace.label),
        );
      }
    }
    final allActions = [
      ...?actions,
      if (workspaceSearch != null) workspaceSearch,
      if (workspace?.mobile == true && workspace!.account != null)
        workspace.account!,
    ];
    final headerSlot =
        shownTitle == null && allActions.isNotEmpty
            ? workspace?.headerActions
            : null;
    AppBar bar(PreferredSizeWidget? bottom) => AppBar(
      flexibleSpace:
          headerSlot == null
              ? null
              : HeaderActionsLender(slot: headerSlot, actions: allActions),
      title: shownTitle,
      // Nothing left to show, or actions that moved up into the frame's
      // header: no empty strip under it.
      toolbarHeight:
          shownTitle != null || leading != null
              ? (slim ? 44 : null)
              : allActions.isEmpty || headerSlot != null
              ? 0
              : 44,
      centerTitle: centerTitle,
      elevation: elevationNone,
      scrolledUnderElevation: elevationNone,
      surfaceTintColor: Colors.transparent,
      leading: leading,
      actions: headerSlot == null ? allActions : null,
      bottom: bottom,
    );
    if (workspace == null || !workspace.hasTabs) return bar(bottom);
    return _TabStripAppBar(
      shown: workspace.tabVisibility,
      barAt: (shown) => bar(workspace.combineAppBarBottom(bottom, shown)),
    );
  }

  /// Standardized app-logo title (used by the home/timetable list app bars).
  static Widget appLogo(BuildContext context, {double height = 32}) =>
      TabulrWordmark(height: height);

  /// Standardized icon + title (+ optional subtitle) app-bar title, with a
  /// tinted icon chip on the leading edge.
  static Widget iconTitle(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    AppWorkspace? area,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final accent = area == null
        ? AreaAccent.of(context)
        : AreaAccent.colorFor(context, area);
    final text = Theme.of(context).textTheme;
    return _IconTitle(Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 3,
          height: 30,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: borderRadiusXxs,
          ),
        ),
        const SizedBox(width: spacingSm + 2),
        Icon(icon, color: accent, size: iconSizeMd),
        const SizedBox(width: spacingSm + 2),
        // Flexible, so a long title shortens instead of overflowing.
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                style: text.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: text.bodySmall?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ],
    ));
  }

  // ── Theme-aware timetable color palette ───────────────────────────
  static List<Color> timetableColors(BuildContext context) {
    final ext = Theme.of(context).extension<TimetableTheme>();
    if (ext != null) return ext.accents;

    final scheme = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;
    if (brightness == Brightness.dark) {
      return [
        const Color(0xFF58A6FF),
        const Color(0xFF3FB950),
        const Color(0xFFD29922),
        const Color(0xFFF778BA),
        const Color(0xFFBC8CFF),
        const Color(0xFF39D2C0),
        const Color(0xFFFF7B72),
        const Color(0xFF79C0FF),
        const Color(0xFFFFA657),
        const Color(0xFF7EE787),
        scheme.tertiary,
        scheme.secondary,
      ];
    }
    return [
      const Color(0xFF0969DA),
      const Color(0xFF1A7F37),
      const Color(0xFF9A6700),
      const Color(0xFFBF3989),
      const Color(0xFF8250DF),
      const Color(0xFF1B7C83),
      const Color(0xFFCF222E),
      const Color(0xFF0550AE),
      const Color(0xFFBC4C00),
      const Color(0xFF116329),
      scheme.tertiary,
      scheme.secondary,
    ];
  }

  // ── Motion tokens ─────────────────────────────────────────────────
  static const Duration motionFast = Duration(milliseconds: 140);
  static const Duration motionStandard = Duration(milliseconds: 220);
  static const Duration motionEmphasized = Duration(milliseconds: 320);

  static const Curve curveStandard = Curves.easeOutCubic;
}

extension AppMotion on Widget {
  static bool get _reduceMotion => WidgetsBinding
      .instance.platformDispatcher.accessibilityFeatures.disableAnimations;

  /// Fade + slide up — default entry for cards, list items, panels.
  Widget motionEntry({
    Duration? duration,
    Duration? delay,
    Curve? curve,
    double slideOffset = 16,
  }) {
    if (_reduceMotion) return this;
    return animate(delay: delay)
        .fadeIn(
          duration: duration ?? AppDesign.motionStandard,
          curve: curve ?? AppDesign.curveStandard,
        )
        .slideY(
          begin: slideOffset / 100,
          end: 0,
          duration: duration ?? AppDesign.motionStandard,
          curve: curve ?? AppDesign.curveStandard,
        );
  }

  /// Quick fade — for content swaps, tab changes, overlays.
  Widget motionFadeIn({Duration? duration, Duration? delay}) {
    if (_reduceMotion) return this;
    return animate(delay: delay).fadeIn(
      duration: duration ?? AppDesign.motionFast,
      curve: AppDesign.curveStandard,
    );
  }
}

/// Marks an [AppDesign.iconTitle], which only names the page, so the shell's
/// app bar can swap it out (see [AppDesign.appBar]).
class _IconTitle extends StatelessWidget {
  const _IconTitle(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// An app bar whose tab strip slides away. It takes its own height, so the page
/// below only moves up and is not built again.
class _TabStripAppBar extends StatelessWidget implements PreferredSizeWidget {
  const _TabStripAppBar({required this.shown, required this.barAt});

  final ValueListenable<double> shown;
  final AppBar Function(double shown) barAt;

  @override
  Size get preferredSize => barAt(1).preferredSize;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
    valueListenable: shown,
    builder: (context, shown, _) {
      final bar = barAt(shown);
      return SizedBox(
        height: bar.preferredSize.height + MediaQuery.paddingOf(context).top,
        child: bar,
      );
    },
  );
}

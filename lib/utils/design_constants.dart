import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/theme_service.dart';
import '../widgets/workspace_navigation_scope.dart';

class AppDesign {
  AppDesign._();

  // Border radii
  static const double radiusXxs = 2.0;
  static const double radiusXs = 4.0;
  static const double radiusSm = 8.0;
  static const double radiusMd = 12.0;
  static const double radiusLg = 16.0;
  static const double radiusXl = 20.0;
  static const double radiusXxl = 24.0;

  static final BorderRadius borderRadiusXxs = BorderRadius.circular(radiusXxs);
  static final BorderRadius borderRadiusXs = BorderRadius.circular(radiusXs);
  static final BorderRadius borderRadiusSm = BorderRadius.circular(radiusSm);
  static final BorderRadius borderRadiusMd = BorderRadius.circular(radiusMd);
  static final BorderRadius borderRadiusLg = BorderRadius.circular(radiusLg);
  static final BorderRadius borderRadiusXl = BorderRadius.circular(radiusXl);
  static final BorderRadius borderRadiusXxl = BorderRadius.circular(radiusXxl);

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

  static ShapeBorder dialogShape(BuildContext context) =>
      RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          ThemeGeometry.of(context).dialogRadius,
        ),
      );

  // Icon sizes
  static const double iconSizeSm = 18.0;
  static const double iconSizeMd = 20.0;
  static const double iconSizeLg = 24.0;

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
  static const Duration animDurationSlow = Duration(milliseconds: 320);
  static const Curve animCurve = Curves.easeOutCubic;

  // Sidebar dimensions
  static const double sidebarWidth = 232.0;
  static const double sidebarCollapsedWidth = 76.0;

  // Opacity levels for text/icon emphasis (0.70 meets WCAG AA >= 4.5:1 on M3 light surfaces).
  static const double opacityHigh = 0.87;
  static const double opacityMedium = 0.7;
  static const double opacityLow = 0.38;
  static const double opacityDivider = 0.12;

  // Elevation
  static const double elevationNone = 0.0;
  static const double elevationLow = 1.0;
  static const double elevationMd = 2.0;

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
  /// Standard field decoration. Pass [dense] for a compact (smaller radius,
  /// tighter padding) variant used in toolbars/inline forms.
  /// Text inside a compact form field: [size] on wider screens, 16px on
  /// phones. Flutter web copies this size onto the real <input>, and iOS Safari
  /// zooms the whole page in when an input under 16px takes focus, which left
  /// admin forms zoomed and scrolled sideways after every tap.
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
      hintStyle:
          dense
              ? TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(alpha: opacityLow),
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

  // ── Standardized dialog shape ──────────────────────────────────────
  static EdgeInsets dialogPadding = const EdgeInsets.fromLTRB(
    spacingLg,
    spacingLg,
    spacingLg,
    spacingMd,
  );

  // ── Standardized card decoration ───────────────────────────────────
  static BoxDecoration cardDecoration(
    BuildContext context, {
    bool selected = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final geometry = ThemeGeometry.of(context);
    final borderWidth =
        geometry.cardBorderWidth > 0 ? geometry.cardBorderWidth : 1.0;
    return BoxDecoration(
      color: scheme.surfaceContainerLow,
      borderRadius: cardBorderRadius(context),
      border:
          selected
              ? Border.all(
                color: scheme.primary.withValues(alpha: 0.55),
                width: borderWidth,
              )
              : Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.65),
                width: borderWidth,
              ),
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
  static AppBar appBar(
    BuildContext context, {
    String? title,
    Widget? titleWidget,
    List<Widget>? actions,
    Widget? leading,
    bool centerTitle = false,
    PreferredSizeWidget? bottom,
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
    // Inside the shell the frame already names the page (workspace header and
    // tab strip on desktop, tab strip on phones), so a page title on top read
    // "Timetables / My timetables / My timetables". Phones keep a title, the
    // workspace's, unless there is no tab strip to carry the page's own name.
    // Custom title widgets (semester and pool pickers) are controls: kept.
    var shownTitle = titleWidget ?? (title != null ? Text(title) : null);
    if (workspace != null && (titleWidget == null || titleWidget is _IconTitle)) {
      if (!workspace.mobile) {
        shownTitle = null;
      } else if (workspace.entries.length > 1) {
        shownTitle = Text(workspace.label);
      }
    }
    final allActions = [
      ...?actions,
      if (workspaceSearch != null) workspaceSearch,
      if (workspace?.mobile == true && workspace!.account != null)
        workspace.account!,
    ];
    return AppBar(
      title: shownTitle,
      // Nothing left to show: no empty strip under the frame's header. Only
      // actions left: a slimmer strip, as they no longer sit beside a title.
      toolbarHeight:
          shownTitle != null || leading != null
              ? null
              : allActions.isEmpty
              ? 0
              : 44,
      centerTitle: centerTitle,
      elevation: elevationNone,
      scrolledUnderElevation: elevationNone,
      surfaceTintColor: Colors.transparent,
      leading: leading,
      actions: allActions,
      bottom: workspace?.combineAppBarBottom(bottom) ?? bottom,
    );
  }

  /// Standardized app-logo title (used by the home/timetable list app bars).
  static Widget appLogo(BuildContext context, {double height = 50}) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ClipRRect(
        borderRadius: borderRadiusSm,
        child: Image.asset(
          'images/full_logo_bg.png',
          height: height,
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  /// Standardized icon + title (+ optional subtitle) app-bar title, with a
  /// tinted icon chip on the leading edge.
  static Widget iconTitle(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return _IconTitle(Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 3,
          height: 30,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: borderRadiusXxs,
          ),
        ),
        const SizedBox(width: spacingSm + 2),
        Icon(icon, color: scheme.primary, size: iconSizeMd),
        const SizedBox(width: spacingSm + 2),
        // Flexible: an app bar with several actions leaves the title well under
        // 200px on a phone, and an unconstrained Column there overflows the
        // toolbar rather than shortening the text.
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
  static const Curve curveEmphasized = Curves.easeInOutCubicEmphasized;
  static const Curve curveDecelerate = Curves.decelerate;

  // ── Glass / frosted tokens ────────────────────────────────────────
  static const double glassBlur = 24.0;
  static const double glassTintOpacity = 0.65;
  static const double glassBorderOpacity = 0.15;
}

extension AppMotion on Widget {
  /// Fade + slide up — default entry for cards, list items, panels.
  Widget motionEntry({
    Duration? duration,
    Duration? delay,
    Curve? curve,
    double slideOffset = 16,
  }) {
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
    return animate(delay: delay).fadeIn(
      duration: duration ?? AppDesign.motionFast,
      curve: AppDesign.curveStandard,
    );
  }

  /// Scale + fade — for dialogs, modals, FABs.
  Widget motionScale({Duration? duration, Duration? delay}) {
    return animate(delay: delay)
        .fadeIn(
          duration: duration ?? AppDesign.motionStandard,
          curve: AppDesign.curveStandard,
        )
        .scale(
          begin: const Offset(0.92, 0.92),
          end: const Offset(1, 1),
          duration: duration ?? AppDesign.motionStandard,
          curve: AppDesign.curveEmphasized,
        );
  }

  /// Staggered list item — use with index for cascading entries.
  ///
  /// The cascade delay is capped at [maxStaggerItems] so that later items in a
  /// long list don't wait seconds (or minutes) before appearing. Only use this
  /// on short, non-lazy lists: in a lazy `ListView.builder`/`SliverList` items
  /// re-run this entrance animation every time they scroll back into view,
  /// which flashes during scrolling — prefer plain items there.
  Widget motionListItem(
    int index, {
    Duration? stagger,
    int maxStaggerItems = 6,
  }) {
    final steps = index.clamp(0, maxStaggerItems);
    final delay = (stagger ?? const Duration(milliseconds: 50)) * steps;
    return motionEntry(delay: delay, duration: AppDesign.motionStandard);
  }
}

class FrostedContainer extends StatelessWidget {
  final Widget child;
  final BorderRadius? borderRadius;
  final EdgeInsets? padding;
  final double? blur;

  const FrostedContainer({
    super.key,
    required this.child,
    this.borderRadius,
    this.padding,
    this.blur,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = borderRadius ?? AppDesign.borderRadiusLg;
    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: blur ?? AppDesign.glassBlur,
          sigmaY: blur ?? AppDesign.glassBlur,
        ),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: AppDesign.glassTintOpacity),
            borderRadius: radius,
            border: Border.all(
              color: scheme.outline.withValues(
                alpha: AppDesign.glassBorderOpacity,
              ),
            ),
          ),
          child: child,
        ),
      ),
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

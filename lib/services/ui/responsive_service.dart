import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../constants/app_constants.dart';
import '../../models/screen_size.dart';

export '../../models/screen_size.dart';

class ResponsiveService {
  // Classifies the actual space offered to a widget, not the device window.
  static ScreenSize getScreenSizeForWidth(double width) {
    if (width <= mobileBreakpoint) return ScreenSize.mobile;
    if (width <= tabletBreakpoint) return ScreenSize.tablet;
    return ScreenSize.desktop;
  }

  static const double mobileBreakpoint = ResponsiveConstants.mobileBreakpoint;
  static const double tabletBreakpoint = ResponsiveConstants.tabletBreakpoint;

  static const double minTouchTarget = ResponsiveConstants.minTouchTarget;
  static const double preferredTouchTarget =
      ResponsiveConstants.preferredTouchTarget;
  static const double largeTouchTarget = ResponsiveConstants.largeTouchTarget;

  static const double mobilePaddingScale =
      ResponsiveConstants.mobilePaddingScale;
  static const double tabletPaddingScale =
      ResponsiveConstants.tabletPaddingScale;
  static const double desktopPaddingScale =
      ResponsiveConstants.desktopPaddingScale;

  static ScreenSize getScreenSize(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final width = size.width;
    final landscapePhone =
        size.height < width && size.height <= 500 && width <= 960;

    return landscapePhone ? ScreenSize.mobile : getScreenSizeForWidth(width);
  }

  static bool isMobile(BuildContext context) {
    return getScreenSize(context) == ScreenSize.mobile;
  }

  static bool isTablet(BuildContext context) {
    return getScreenSize(context) == ScreenSize.tablet;
  }

  static bool isDesktop(BuildContext context) {
    return getScreenSize(context) == ScreenSize.desktop;
  }

  static EdgeInsets getAdaptivePadding(
    BuildContext context,
    EdgeInsets basePadding,
  ) {
    final screenSize = getScreenSize(context);
    double scale;

    switch (screenSize) {
      case ScreenSize.mobile:
        scale = mobilePaddingScale;
        break;
      case ScreenSize.tablet:
        scale = tabletPaddingScale;
        break;
      case ScreenSize.desktop:
        scale = desktopPaddingScale;
        break;
    }

    return EdgeInsets.fromLTRB(
      basePadding.left * scale,
      basePadding.top * scale,
      basePadding.right * scale,
      basePadding.bottom * scale,
    );
  }

  static const double _mobileMinFontSize =
      ResponsiveConstants.mobileMinFontSize;

  /// Returns [baseFontSize] on desktop/tablet, but clamps to at least 11px on mobile.
  static double clampedFontSize(BuildContext context, double baseFontSize) {
    if (isMobile(context)) {
      return baseFontSize < _mobileMinFontSize
          ? _mobileMinFontSize
          : baseFontSize;
    }
    return baseFontSize;
  }

  static double getTouchTargetSize(BuildContext context) {
    final screenSize = getScreenSize(context);

    switch (screenSize) {
      case ScreenSize.mobile:
        return preferredTouchTarget;
      case ScreenSize.tablet:
        return largeTouchTarget;
      case ScreenSize.desktop:
        return minTouchTarget;
    }
  }

  static double getAdaptiveIconSize(BuildContext context, double baseIconSize) {
    final screenSize = getScreenSize(context);

    switch (screenSize) {
      case ScreenSize.mobile:
        return baseIconSize * 1.1; // Slightly larger for better visibility
      case ScreenSize.tablet:
        return baseIconSize * 1.05;
      case ScreenSize.desktop:
        return baseIconSize;
    }
  }

  static double getAdaptiveSpacing(BuildContext context, double baseSpacing) {
    final screenSize = getScreenSize(context);

    switch (screenSize) {
      case ScreenSize.mobile:
        return baseSpacing * 0.8; // Tighter spacing on mobile
      case ScreenSize.tablet:
        return baseSpacing * 0.9;
      case ScreenSize.desktop:
        return baseSpacing;
    }
  }

  /// Returns [mobile]/[tablet]/[desktop] for the current screen, falling back
  /// to the next-smaller value when a larger one is omitted.
  static T getValue<T>(
    BuildContext context, {
    required T mobile,
    T? tablet,
    T? desktop,
  }) {
    final screenSize = getScreenSize(context);

    switch (screenSize) {
      case ScreenSize.mobile:
        return mobile;
      case ScreenSize.tablet:
        return tablet ?? mobile;
      case ScreenSize.desktop:
        return desktop ?? tablet ?? mobile;
    }
  }

  static Widget buildResponsive(
    BuildContext context, {
    required Widget mobile,
    Widget? tablet,
    Widget? desktop,
  }) {
    final screenSize = getScreenSize(context);

    switch (screenSize) {
      case ScreenSize.mobile:
        return mobile;
      case ScreenSize.tablet:
        return tablet ?? mobile;
      case ScreenSize.desktop:
        return desktop ?? tablet ?? mobile;
    }
  }

  static void triggerLightFeedback(BuildContext context) {
    if (isMobile(context)) {
      HapticFeedback.lightImpact();
    }
  }

  static void triggerMediumFeedback(BuildContext context) {
    if (isMobile(context)) {
      HapticFeedback.mediumImpact();
    }
  }

  static void triggerHeavyFeedback(BuildContext context) {
    if (isMobile(context)) {
      HapticFeedback.heavyImpact();
    }
  }

  static void triggerSelectionFeedback(BuildContext context) {
    if (isMobile(context)) {
      HapticFeedback.selectionClick();
    }
  }
}

/// Extension methods for easier access
extension ResponsiveContext on BuildContext {
  bool get isMobile => ResponsiveService.isMobile(this);
  bool get isTablet => ResponsiveService.isTablet(this);
  bool get isDesktop => ResponsiveService.isDesktop(this);
}

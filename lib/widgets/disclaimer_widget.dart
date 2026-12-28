import 'common/app_notice_bar.dart';
import 'package:flutter/material.dart';
import '../services/ui/responsive_service.dart';
import '../services/data/user_settings_service.dart';

enum DisclaimerType {
  general,
  guestMode,
}

class DisclaimerWidget extends StatelessWidget {
  final DisclaimerType type;
  final String? customText;
  final EdgeInsetsGeometry? padding;
  final bool showIcon;
  final IconData? icon;

  const DisclaimerWidget({
    super.key,
    this.type = DisclaimerType.general,
    this.customText,
    this.padding,
    this.showIcon = true,
    this.icon,
  });

  String get _disclaimerText {
    if (customText != null) return customText!;
    
    switch (type) {
      case DisclaimerType.general:
        return "Tabulr can make mistakes, and may show courses you can't take. Check your choices with your academic advisor.";
      case DisclaimerType.guestMode:
        return 'Guest timetables are saved in this browser only. Sign in to keep them on every device.';
    }
  }

  IconData get _disclaimerIcon {
    if (icon != null) return icon!;
    
    switch (type) {
      case DisclaimerType.general:
        return Icons.info_outline;
      case DisclaimerType.guestMode:
        return Icons.warning_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final effectivePadding = padding ?? _getDefaultPadding(context);
    
    return Container(
      padding: effectivePadding,
      decoration: _getDecoration(context),
      child: Row(
        children: [
          if (showIcon) ...[
            Icon(
              _disclaimerIcon,
              size: _getIconSize(context),
              color: _getIconColor(context),
            ),
            SizedBox(width: _getIconSpacing(context)),
          ],
          Expanded(
            child: Text(
              _disclaimerText,
              style: _getTextStyle(context),
            ),
          ),
        ],
      ),
    );
  }

  EdgeInsetsGeometry _getDefaultPadding(BuildContext context) {
    switch (type) {
      case DisclaimerType.general:
        return ResponsiveService.getAdaptivePadding(
          context,
          const EdgeInsets.all(12),
        );
      case DisclaimerType.guestMode:
        return EdgeInsets.zero;
    }
  }

  BoxDecoration? _getDecoration(BuildContext context) {
    switch (type) {
      case DisclaimerType.general:
        return BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          border: Border(
            top: BorderSide(
              color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.2),
              width: 1,
            ),
          ),
        );
      case DisclaimerType.guestMode:
        return null;
    }
  }

  double _getIconSize(BuildContext context) {
    switch (type) {
      case DisclaimerType.general:
        return ResponsiveService.getValue(
          context,
          mobile: 14.0,
          tablet: 16.0,
          desktop: 16.0,
        );
      case DisclaimerType.guestMode:
        return 16;
    }
  }

  double _getIconSpacing(BuildContext context) {
    switch (type) {
      case DisclaimerType.general:
        return ResponsiveService.getValue(
          context,
          mobile: 6.0,
          tablet: 8.0,
          desktop: 8.0,
        );
      case DisclaimerType.guestMode:
        return 8;
    }
  }

  Color _getIconColor(BuildContext context) {
    return Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
  }

  TextStyle _getTextStyle(BuildContext context) {
    switch (type) {
      case DisclaimerType.general:
        return Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
          fontSize: ResponsiveService.isMobile(context) ? 9 : 11,
        ) ?? const TextStyle();
      case DisclaimerType.guestMode:
        return Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
        ) ?? const TextStyle();
    }
  }
}

/// A specialized widget for bottom navigation bar disclaimers with action buttons
class BottomDisclaimerWidget extends StatefulWidget {
  final String? customText;

  const BottomDisclaimerWidget({
    super.key,
    this.customText,
  });

  @override
  State<BottomDisclaimerWidget> createState() => _BottomDisclaimerWidgetState();
}

class _BottomDisclaimerWidgetState extends State<BottomDisclaimerWidget> {
  bool _isTemporarilyHidden = false;
  final UserSettingsService _userSettingsService = UserSettingsService();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _userSettingsService,
      builder: (context, child) {
        // Don't show if user has permanently disabled it
        if (_userSettingsService.dontShowBottomDisclaimer) {
          return const SizedBox.shrink();
        }

        // Don't show if temporarily hidden this session
        if (_isTemporarilyHidden) {
          return const SizedBox.shrink();
        }

        return AppNoticeBar(
          icon: Icons.info_outline,
          atBottom: true,
          message: widget.customText ??
              "Tabulr can make mistakes, and may show courses you can't take. Check your choices with your academic advisor.",
          onDismiss: () => setState(() => _isTemporarilyHidden = true),
          onDisable: () => _userSettingsService.updateDontShowBottomDisclaimer(true),
        );
      },
    );
  }
}

class GuestModeDisclaimerWidget extends StatelessWidget {
  final String? customText;
  final TextAlign textAlign;

  const GuestModeDisclaimerWidget({
    super.key,
    this.customText,
    this.textAlign = TextAlign.center,
  });

  @override
  Widget build(BuildContext context) {
    return DisclaimerWidget(
      type: DisclaimerType.guestMode,
      customText: customText,
      showIcon: false,
      padding: EdgeInsets.zero,
    );
  }
}

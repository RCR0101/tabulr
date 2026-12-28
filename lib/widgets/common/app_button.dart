import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

enum AppButtonVariant { primary, secondary, ghost, danger }

class AppButton extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool isLoading;
  final bool expand;
  final bool compact;

  const AppButton({
    super.key,
    required this.label,
    this.onTap,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.isLoading = false,
    this.expand = false,
    this.compact = false,
  });

  @override
  State<AppButton> createState() => _AppButtonState();
}

class _AppButtonState extends State<AppButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final enabled = !widget.isLoading && widget.onTap != null;
    final (Color bg, Color fg, Color border) = switch (widget.variant) {
      AppButtonVariant.primary => (
        scheme.primary,
        scheme.onPrimary,
        scheme.primary,
      ),
      AppButtonVariant.secondary => (
        scheme.surfaceContainerHighest.withValues(alpha: 0.5),
        scheme.onSurface,
        scheme.outline.withValues(alpha: 0.3),
      ),
      AppButtonVariant.ghost => (
        Colors.transparent,
        scheme.onSurface.withValues(alpha: 0.7),
        Colors.transparent,
      ),
      AppButtonVariant.danger => (
        scheme.error.withValues(alpha: 0.1),
        scheme.error,
        scheme.error.withValues(alpha: 0.3),
      ),
    };

    final child = AnimatedSwitcher(
      duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
      switchInCurve: AppDesign.curveStandard,
      switchOutCurve: Curves.easeInCubic,
      child:
          widget.isLoading
              ? SizedBox(
                key: const ValueKey('btn-loading'),
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2, color: fg, semanticsLabel: widget.label,
                ),
              )
              : Row(
                key: const ValueKey('btn-content'),
                mainAxisSize: widget.expand ? MainAxisSize.max : MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 18),
                    const SizedBox(width: AppDesign.spacingSm),
                  ],
                  Flexible(
                    child: Text(widget.label, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
    );

    final button = Listener(
      onPointerDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onPointerUp: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      onPointerCancel: (_) {
        if (_pressed) setState(() => _pressed = false);
      },
      child: AnimatedScale(
        scale: (_pressed && enabled && !reduceMotion) ? 0.98 : 1.0,
        duration:
            reduceMotion ? Duration.zero : const Duration(milliseconds: 90),
        curve: AppDesign.curveStandard,
        child: FilledButton(
          onPressed: widget.isLoading ? null : widget.onTap,
          style: FilledButton.styleFrom(
            backgroundColor: bg,
            foregroundColor: fg,
            elevation: 0,
            side: BorderSide(color: enabled ? border : Colors.transparent),
            minimumSize: Size(
              0,
              widget.compact ? 38.0 : AppDesign.buttonHeight,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: AppDesign.buttonBorderRadius(context),
            ),
            padding:
                widget.compact
                    ? const EdgeInsets.symmetric(
                      horizontal: AppDesign.spacingSm + 4,
                      vertical: AppDesign.spacingSm,
                    )
                    : const EdgeInsets.symmetric(
                      horizontal: AppDesign.spacingMd,
                      vertical: AppDesign.spacingSm + 4,
                    ),
          ),
          child: child,
        ),
      ),
    );

    if (widget.expand) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}

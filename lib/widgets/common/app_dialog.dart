import 'package:flutter/material.dart';
import '../../models/app_theme.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import 'app_button.dart';

class AppDialog {
  AppDialog._();

  static Future<T?> adaptive<T>({
    required BuildContext context,
    required String title,
    required Widget content,
    List<Widget>? actions,
    IconData? icon,
    Color? iconColor,
    double? maxWidth,
  }) {
    if (ResponsiveService.isMobile(context)) {
      final dialogRadius = ThemeGeometry.of(context).dialogRadius;
      return showModalBottomSheet<T>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(dialogRadius),
          ),
        ),
        builder: (ctx) {
          final scheme = Theme.of(ctx).colorScheme;
          return ClipRRect(
            borderRadius: BorderRadius.vertical(
              top: Radius.circular(dialogRadius),
            ),
            child: Container(
              color: scheme.surface,
              child: SafeArea(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: 20,
                    right: 20,
                    top: 16,
                    bottom: MediaQuery.viewInsetsOf(ctx).bottom + 16,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 32,
                          height: 4,
                          decoration: BoxDecoration(
                            color: scheme.onSurface.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          if (icon != null) ...[
                            Container(
                              padding: const EdgeInsets.all(
                                AppDesign.spacingSm,
                              ),
                              decoration: BoxDecoration(
                                color: (iconColor ?? scheme.primary).withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: AppDesign.innerBorderRadius(ctx),
                              ),
                              child: Icon(
                                icon,
                                size: 20,
                                color: iconColor ?? scheme.primary,
                              ),
                            ),
                            const SizedBox(width: AppDesign.spacingSm + 4),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDesign.spacingMd),
                      // Long content scrolls; the title and actions stay put.
                      Flexible(child: SingleChildScrollView(child: content)),
                      if (actions != null) ...[
                        const SizedBox(height: AppDesign.spacingLg),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children:
                              actions
                                  .expand(
                                    (a) => [
                                      a,
                                      const SizedBox(
                                        width: AppDesign.spacingSm,
                                      ),
                                    ],
                                  )
                                  .toList()
                                ..removeLast(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      );
    }
    return show<T>(
      context: context,
      title: title,
      content: content,
      actions: actions,
      icon: icon,
      iconColor: iconColor,
      maxWidth: maxWidth,
    );
  }

  static Future<T?> show<T>({
    required BuildContext context,
    required String title,
    required Widget content,
    List<Widget>? actions,
    IconData? icon,
    Color? iconColor,
    double? maxWidth,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final isMobile = ResponsiveService.isMobile(context);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final capturedThemes = InheritedTheme.capture(
      from: context,
      to: navigator.context,
    );
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration:
          reduceMotion ? Duration.zero : const Duration(milliseconds: 180),
      transitionBuilder: (ctx, animation, _, child) {
        if (MediaQuery.disableAnimationsOf(ctx)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: AppDesign.curveStandard,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
            child: child,
          ),
        );
      },
      pageBuilder:
          (ctx, _, _) => capturedThemes.wrap(
            Dialog(
              shape: AppDesign.dialogShape(ctx),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth:
                      isMobile
                          ? MediaQuery.sizeOf(context).width * 0.92
                          : (maxWidth ?? AppDesign.maxDialogWidth),
                ),
                child: Padding(
                  padding: AppDesign.dialogPadding,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (icon != null) ...[
                            Container(
                              padding: const EdgeInsets.all(AppDesign.spacingSm),
                              decoration: BoxDecoration(
                                color: (iconColor ?? scheme.primary).withValues(
                                  alpha: 0.1,
                                ),
                                borderRadius: AppDesign.innerBorderRadius(ctx),
                              ),
                              child: Icon(
                                icon,
                                size: 20,
                                color: iconColor ?? scheme.primary,
                              ),
                            ),
                            const SizedBox(width: AppDesign.spacingSm + 4),
                          ],
                          Expanded(
                            child: Text(
                              title,
                              style: Theme.of(ctx).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppDesign.spacingMd),
                      // Long content scrolls; the title and actions stay put.
                      Flexible(child: SingleChildScrollView(child: content)),
                      if (actions != null) ...[
                        const SizedBox(height: AppDesign.spacingLg),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children:
                              actions
                                  .expand(
                                    (a) => [
                                      a,
                                      const SizedBox(width: AppDesign.spacingSm),
                                    ],
                                  )
                                  .toList()
                                ..removeLast(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
    );
  }

  static Future<bool> confirm({
    required BuildContext context,
    required String title,
    required String message,
    String confirmLabel = 'Confirm',
    String cancelLabel = 'Cancel',
    bool isDangerous = false,
    IconData? icon,
  }) async {
    final result = await adaptive<bool>(
      context: context,
      title: title,
      icon: icon ?? (isDangerous ? Icons.warning_amber_rounded : null),
      iconColor: isDangerous ? Theme.of(context).colorScheme.error : null,
      content: Text(message),
      actions: [
        AppButton(
          label: cancelLabel,
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(false),
        ),
        AppButton(
          label: confirmLabel,
          variant:
              isDangerous ? AppButtonVariant.danger : AppButtonVariant.primary,
          onTap: () => Navigator.of(context).pop(true),
        ),
      ],
    );
    return result ?? false;
  }

  static Future<String?> input({
    required BuildContext context,
    required String title,
    String? initialValue,
    String? hint,
    String confirmLabel = 'OK',
    String cancelLabel = 'Cancel',
    IconData? icon,
  }) async {
    final controller = TextEditingController(text: initialValue);
    final result = await adaptive<String>(
      context: context,
      title: title,
      icon: icon,
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: AppDesign.inputDecoration(context, label: hint ?? title),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        AppButton(
          label: cancelLabel,
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(null),
        ),
        AppButton(
          label: confirmLabel,
          onTap: () => Navigator.of(context).pop(controller.text),
        ),
      ],
    );
    controller.dispose();
    return result;
  }
}

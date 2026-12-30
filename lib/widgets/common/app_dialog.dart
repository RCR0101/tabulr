import 'package:flutter/material.dart';

import '../../models/app_theme.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/area_accent.dart';
import '../../utils/design_constants.dart';
import 'app_button.dart';
import 'app_tappable.dart';

/// Adaptive routes share the workspace colour, shape and dismissal behaviour.
/// Use [sheet] for interactions that always belong at the bottom.
class AppDialog {
  AppDialog._();

  static Future<T?> adaptive<T>({
    required BuildContext context,
    required String title,
    required Widget content,
    String? subtitle,
    List<Widget>? actions,
    IconData? icon,
    Color? iconColor,
    double? maxWidth,
  }) => open<T>(
    context: context,
    maxWidth: maxWidth,
    builder:
        (_) => AppDialogFrame(
          title: title,
          subtitle: subtitle,
          icon: icon,
          iconColor: iconColor,
          content: content,
          actions: actions,
        ),
  );

  /// A bounded workspace. The child owns scrolling (for example a tab view
  /// or a lazy list). Use [adaptive] for ordinary scrolling text and forms.
  static Future<T?> panel<T>({
    required BuildContext context,
    required String title,
    required WidgetBuilder builder,
    required double maxWidth,
    required double maxHeight,
    IconData? icon,
    double phoneFraction = .9,
  }) => open<T>(
    context: context,
    maxWidth: maxWidth,
    builder: (ctx) {
      final frame = AppDialogFrame.panel(
        title: title,
        icon: icon,
        content: Builder(builder: builder),
      );
      return ResponsiveService.isMobile(ctx)
          ? FractionallySizedBox(heightFactor: phoneFraction, child: frame)
          : SizedBox(width: maxWidth, height: maxHeight, child: frame);
    },
  );

  /// Use when a bottom sheet is part of the interaction even on desktop.
  /// The feature owns its scroll view, bottom insets and any custom handle.
  static Future<T?> sheet<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    bool dismissible = true,
    bool showDragHandle = true,
    bool isScrollControlled = true,
    BoxConstraints? constraints,
  }) {
    final area = context.getInheritedWidgetOfExactType<AreaAccent>()?.workspace;
    return showModalBottomSheet<T>(
      context: context,
      constraints: constraints,
      isScrollControlled: isScrollControlled,
      showDragHandle: showDragHandle && dismissible,
      useSafeArea: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      clipBehavior: Clip.antiAlias,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(ThemeGeometry.of(context).dialogRadius),
        ),
      ),
      builder:
          (_) => AreaAccent(workspace: area, child: Builder(builder: builder)),
    );
  }

  /// For a pop-up that keeps state of its own. [builder] returns an
  /// [AppDialogFrame], or a widget that builds one.
  static Future<T?> open<T>({
    required BuildContext context,
    required WidgetBuilder builder,
    double? maxWidth,
    bool dismissible = true,
  }) {
    if (ResponsiveService.isMobile(context)) {
      return sheet<T>(
        context: context,
        dismissible: dismissible,
        showDragHandle: false,
        builder:
            (ctx) => Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(ctx).bottom,
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(ctx).colorScheme.outlineVariant,
                        borderRadius: AppDesign.pillBorderRadius,
                      ),
                    ),
                    Flexible(child: Builder(builder: builder)),
                  ],
                ),
              ),
            ),
      );
    }

    // Pop-ups sit above the page, so its colour has to be carried over.
    final area = context.getInheritedWidgetOfExactType<AreaAccent>()?.workspace;
    Widget child(BuildContext ctx) =>
        AreaAccent(workspace: area, child: Builder(builder: builder));

    final navigator = Navigator.of(context, rootNavigator: true);
    final capturedThemes = InheritedTheme.capture(
      from: context,
      to: navigator.context,
    );
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: dismissible,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black54,
      transitionDuration:
          MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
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
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(
                  ThemeGeometry.of(ctx).dialogRadius,
                ),
                side: BorderSide(
                  color: Theme.of(ctx).colorScheme.outlineVariant,
                ),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: maxWidth ?? AppDesign.maxDialogWidth,
                ),
                child: child(ctx),
              ),
            ),
          ),
    );
  }

  /// Closes the pop-up [context] is in once its work is done, unless it was
  /// already closed: popping then would close the page behind it.
  static void closeIfOpen(BuildContext context) {
    if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? false)) {
      Navigator.of(context).pop();
    }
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
    // Taken now: the page can rebuild under the pop-up and lose [context].
    final navigator = Navigator.of(context);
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
          onTap: () => navigator.pop(false),
        ),
        AppButton(
          label: confirmLabel,
          variant:
              isDangerous ? AppButtonVariant.danger : AppButtonVariant.primary,
          onTap: () => navigator.pop(true),
        ),
      ],
    );
    return result ?? false;
  }

  /// Asks before unsaved work is lost. True when it is fine to go on: the
  /// student gave the changes up, or [save] kept them. [verb] is what they are
  /// about to do, as in "Save and leave".
  static Future<bool> confirmLeave({
    required BuildContext context,
    required String message,
    required Future<bool> Function() save,
    String verb = 'leave',
    VoidCallback? onDiscard,
  }) async {
    final navigator = Navigator.of(context);
    final keep = await adaptive<bool>(
      context: context,
      title: 'Unsaved changes',
      icon: Icons.warning_amber_rounded,
      iconColor: AppDesign.warning(context),
      content: Text(message),
      actions: [
        AppButton(
          label: 'Stay',
          variant: AppButtonVariant.ghost,
          onTap: () => navigator.pop(),
        ),
        AppButton(
          label: '${verb[0].toUpperCase()}${verb.substring(1)} without saving',
          variant: AppButtonVariant.danger,
          onTap: () => navigator.pop(false),
        ),
        AppButton(
          label: 'Save and $verb',
          onTap: () => navigator.pop(true),
        ),
      ],
    );
    if (keep == null) return false;
    if (!keep) {
      onDiscard?.call();
      return true;
    }
    final saved = await save();
    // A slow save can finish after they have left some other way.
    return saved &&
        context.mounted &&
        (ModalRoute.of(context)?.isCurrent ?? true);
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
    final navigator = Navigator.of(context);
    // Not disposed: the pop-up still uses it while it fades out.
    final controller = TextEditingController(text: initialValue);
    // Selected, so typing replaces a suggested name.
    void selectAll() => controller.selection =
        TextSelection(baseOffset: 0, extentOffset: controller.text.length);
    selectAll();
    var tapped = false;
    final result = await adaptive<String>(
      context: context,
      title: title,
      icon: icon,
      content: TextField(
        controller: controller,
        autofocus: true,
        // A phone's first tap is for the keyboard. Unselecting the name then
        // made typing add to it: "Timetable 2First plan".
        onTap: () {
          if (!tapped && controller.text == initialValue) selectAll();
          tapped = true;
        },
        decoration: AppDesign.inputDecoration(context, label: hint ?? title),
        onSubmitted: (value) => navigator.pop(value),
      ),
      actions: [
        AppButton(
          label: cancelLabel,
          variant: AppButtonVariant.ghost,
          onTap: () => navigator.pop(null),
        ),
        AppButton(
          label: confirmLabel,
          onTap: () => navigator.pop(controller.text),
        ),
      ],
    );
    return result;
  }
}

/// The inside of a pop-up. The title and buttons stay put while [content]
/// scrolls. With no [actions] there is a cross, so there is always a way out.
class AppDialogFrame extends StatelessWidget {
  const AppDialogFrame({
    super.key,
    required this.title,
    required this.content,
    this.subtitle,
    this.actions,
    this.icon,
    this.iconColor,
  }) : _panel = false;

  const AppDialogFrame.panel({
    super.key,
    required this.title,
    required this.content,
    this.subtitle,
    this.icon,
  }) : _panel = true,
       actions = null,
       iconColor = null;

  final bool _panel;
  final String title;
  final String? subtitle;
  final Widget content;

  /// Least important first, as they read left to right.
  final List<Widget>? actions;
  final IconData? icon;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = iconColor ?? AreaAccent.of(context);
    final mobile = ResponsiveService.isMobile(context);
    final side = mobile ? 20.0 : 24.0;
    final actions = this.actions ?? const <Widget>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            side,
            mobile ? 16 : 24,
            actions.isEmpty ? side - 8 : side,
            16,
          ),
          child: Row(
            crossAxisAlignment:
                subtitle == null
                    ? CrossAxisAlignment.center
                    : CrossAxisAlignment.start,
            children: [
              if (icon != null) ...[
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: AppDesign.buttonBorderRadius(context),
                  ),
                  child: Icon(icon, size: 22, color: color),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Their own nodes, or the web drops them for screen readers.
                    Semantics(
                      container: true,
                      namesRoute: true,
                      child: Text(title, style: theme.textTheme.titleLarge),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Semantics(
                        container: true,
                        child: Text(
                          subtitle!,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (actions.isEmpty)
                IconButton(
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
            ],
          ),
        ),
        if (_panel)
          Expanded(child: content)
        else
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(side, 0, side, 20),
              child: DefaultTextStyle.merge(
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
                child: content,
              ),
            ),
          ),
        if (actions.isNotEmpty)
          DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              border: Border(top: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: side, vertical: 14),
              child: mobile ? _wide(actions) : _row(actions),
            ),
          ),
      ],
    );
  }

  static Widget _row(List<Widget> actions) => OverflowBar(
    alignment: MainAxisAlignment.end,
    overflowAlignment: OverflowBarAlignment.end,
    overflowDirection: VerticalDirection.up,
    spacing: AppDesign.spacingSm,
    overflowSpacing: AppDesign.spacingSm,
    children: actions,
  );

  /// Full-width buttons for thumbs: two short ones side by side, otherwise
  /// stacked with the main one on top.
  static Widget _wide(List<Widget> actions) {
    final long = actions.any((a) => a is AppButton && a.label.length > 16);
    if (actions.length > 2 || (long && actions.length > 1)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDesign.spacingSm,
        children: actions.reversed.toList(),
      );
    }
    return Row(
      spacing: AppDesign.spacingSm,
      children: [for (final a in actions) Expanded(child: a)],
    );
  }
}

/// One thing to pick in a pop-up.
class AppDialogOption extends StatelessWidget {
  const AppDialogOption({
    super.key,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.color,
    this.selected = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;

  /// For an option to be careful with; it colours the words too.
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AreaAccent.of(context);
    final radius = AppDesign.buttonBorderRadius(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: AppTappable(
        onTap: onTap,
        borderRadius: radius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color:
                selected
                    ? accent.withValues(alpha: 0.12)
                    : scheme.surfaceContainerLow,
            borderRadius: radius,
            border: Border.all(
              color: selected ? accent : scheme.outlineVariant,
            ),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 20, color: color ?? accent),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: color,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (selected) Icon(Icons.check_rounded, size: 20, color: accent),
            ],
          ),
        ),
      ),
    );
  }
}

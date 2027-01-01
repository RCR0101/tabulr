import 'dart:async';
import 'dart:math' show max;
import 'package:flutter/material.dart';
import 'app_tappable.dart';
import '../../services/ui/responsive_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';

typedef _Toast = ({
  String message,
  ToastType type,
  String? actionLabel,
  VoidCallback? onAction,
  VoidCallback? onNever,
});

/// Short messages over the page, one at a time. Each leaves by itself, when it
/// is swiped or pressed, or when the next one comes.
class AppToast {
  AppToast._();

  static OverlayState? _overlay;
  static OverlayEntry? _entry;
  static Timer? _timer;
  static final _showing = ValueNotifier<_Toast?>(null);

  static void init(BuildContext context) {
    final overlay = Overlay.of(context, rootOverlay: true);
    if (_overlay != overlay) {
      _entry?.remove();
      _entry = null;
      _overlay = overlay;
    }
    ToastService.presenter = show;
    ToastService.dismisser = dismiss;
  }

  /// Long enough to read, and no longer: a moment to notice it, then about 17
  /// characters a second. An error or a button needs time to act on, and a
  /// warning with one most of all: at 5 s it left as people reached for it.
  static Duration durationFor(String message, ToastType type, {bool hasAction = false}) {
    final least = switch (type) {
      ToastType.warning when hasAction => 10000,
      _ when hasAction => 6000,
      ToastType.error => 5000,
      _ => 2500,
    };
    return Duration(
      milliseconds: (1200 + message.length * 60).clamp(least, max(least, 7000)),
    );
  }

  static void show({
    required String message,
    required ToastType type,
    String? actionLabel,
    VoidCallback? onAction,
    VoidCallback? onNever,
  }) {
    final overlay = _overlay;
    if (overlay == null || !overlay.mounted) return;
    if (_entry == null) {
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _ToastHost(
          onGone: () {
            if (identical(_entry, entry)) _entry = null;
          },
        ),
      );
      overlay.insert(_entry = entry);
    }
    _showing.value = (
      message: message,
      type: type,
      actionLabel: actionLabel,
      onAction: onAction,
      onNever: onNever,
    );
    _leaveAfter(durationFor(message, type, hasAction: onAction != null));
  }

  static void _leaveAfter(Duration time) {
    _timer?.cancel();
    _timer = Timer(time, dismiss);
  }

  /// A mouse resting on it is someone reading.
  static void _hold() => _timer?.cancel();
  static void _release() {
    if (_showing.value != null) _leaveAfter(const Duration(seconds: 2));
  }

  static void dismiss() {
    _timer?.cancel();
    _timer = null;
    _showing.value = null;
  }
}

class _ToastHost extends StatefulWidget {
  const _ToastHost({required this.onGone});

  /// The overlay it was in has closed: the next message needs another.
  final VoidCallback onGone;

  @override
  State<_ToastHost> createState() => _ToastHostState();
}

class _ToastHostState extends State<_ToastHost> {
  @override
  void dispose() {
    widget.onGone();
    AppToast._timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned(
    // Clear of a phone's menu and the buttons above it, which are pressed next.
    bottom: ResponsiveService.isMobile(context) ? 148 : 40,
    left: 16,
    right: 16,
    child: ValueListenableBuilder(
      valueListenable: AppToast._showing,
      builder: (context, toast, _) => AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : AppDesign.motionStandard,
        switchInCurve: AppDesign.curveStandard,
        switchOutCurve: Curves.easeInCubic,
        layoutBuilder: (current, leaving) => Stack(
          alignment: Alignment.bottomCenter,
          children: [
            // On its way out, it is neither read aloud again nor pressed.
            for (final old in leaving)
              ExcludeSemantics(key: old.key, child: IgnorePointer(child: old)),
            if (current != null) current,
          ],
        ),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, .4),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: toast == null
            ? const SizedBox.shrink()
            : _ToastCard(key: ObjectKey(toast), toast: toast),
      ),
    ),
  );
}

class _ToastCard extends StatelessWidget {
  const _ToastCard({super.key, required this.toast});

  final _Toast toast;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isError = toast.type == ToastType.error;
    // One quiet surface for all. Only an error takes its colour: it is the one
    // that must not be missed.
    final surface = isError ? scheme.error : scheme.inverseSurface;
    final ink = isError ? scheme.onError : scheme.onInverseSurface;
    final (String kind, IconData icon) = switch (toast.type) {
      ToastType.success => ('Success', Icons.check_circle_outline),
      ToastType.error => ('Error', Icons.error_outline),
      ToastType.warning => ('Warning', Icons.warning_amber_rounded),
      ToastType.info => ('Info', Icons.info_outline),
    };
    final radius = AppDesign.cardBorderRadius(context);
    final action = toast.onAction;
    Widget press(String label, VoidCallback then) => TextButton(
      onPressed: () {
        // First, so the action's own message isn't dismissed.
        AppToast.dismiss();
        then();
      },
      style: TextButton.styleFrom(
        foregroundColor: ink,
        textStyle: Theme.of(context).textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
          decoration: TextDecoration.underline,
          decorationColor: ink,
        ),
      ),
      child: Text(label),
    );
    final never = toast.onNever;
    final button = action == null
        ? null
        : never == null
        ? press(toast.actionLabel ?? 'Open', action)
        : Wrap(
            alignment: WrapAlignment.end,
            children: [
              press('Don’t show again', never),
              press(toast.actionLabel ?? 'Open', action),
            ],
          );
    // A sentence keeps the whole width, with its button under it.
    final below = button != null && (never != null || toast.message.length > 42);

    return Semantics(
      liveRegion: true,
      label: '$kind: ${toast.message}',
      child: MouseRegion(
        onEnter: (_) => AppToast._hold(),
        onExit: (_) => AppToast._release(),
        child: GestureDetector(
          onHorizontalDragEnd: (_) => AppToast.dismiss(),
          onVerticalDragEnd: (_) => AppToast.dismiss(),
          child: Material(
            color: surface,
            elevation: 6,
            borderRadius: radius,
            child: AppTappable(
              borderRadius: radius,
              onColor: ink,
              onTap: AppToast.dismiss,
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420, minHeight: 48),
                padding: EdgeInsets.fromLTRB(16, 6, action == null ? 16 : 6, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(top: below ? 8 : 0),
                      child: Row(
                        mainAxisSize: below ? MainAxisSize.max : MainAxisSize.min,
                        children: [
                          Icon(icon, color: ink, size: 20),
                          const SizedBox(width: 12),
                          Flexible(
                            child: Text(
                              toast.message,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: ink, height: 1.35),
                            ),
                          ),
                          if (button != null && !below) ...[
                            const SizedBox(width: 8),
                            button,
                          ],
                        ],
                      ),
                    ),
                    if (button != null && below) button,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

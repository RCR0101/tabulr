import 'package:flutter/services.dart';

enum ToastType { success, error, info, warning }

typedef ToastPresenter = void Function({
  required String message,
  required ToastType type,
  String? actionLabel,
  VoidCallback? onAction,
  VoidCallback? onNever,
});

/// Says something to the user from anywhere. What draws it is AppToast, which
/// signs up here, so services don't depend on widgets.

abstract final class ToastService {
  static ToastPresenter? presenter;
  static VoidCallback? dismisser;

  /// Copies [text] and says [done]. Browsers inside other apps can refuse.
  static Future<void> copy(String text, String done) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      showSuccess(done);
    } catch (_) {
      showError('This browser would not copy. Select the text and copy it instead.');
    }
  }

  static void showSuccess(String message, {String? actionLabel, VoidCallback? onAction}) =>
      presenter?.call(message: message, type: ToastType.success, actionLabel: actionLabel, onAction: onAction);

  /// Pass [actionLabel] + [onAction] to attach a button (e.g. "Override").
  /// Actionable toasts stay on screen longer so there is time to press it.
  static void showError(String message, {String? actionLabel, VoidCallback? onAction}) =>
      presenter?.call(message: message, type: ToastType.error, actionLabel: actionLabel, onAction: onAction);

  static void showInfo(String message, {String? actionLabel, VoidCallback? onAction}) =>
      presenter?.call(message: message, type: ToastType.info, actionLabel: actionLabel, onAction: onAction);

  /// [onNever] adds "Don't show again", for a message that would come back.
  static void showWarning(String message, {String? actionLabel, VoidCallback? onAction, VoidCallback? onNever}) =>
      presenter?.call(message: message, type: ToastType.warning, actionLabel: actionLabel, onAction: onAction, onNever: onNever);

  static void cancel() => dismisser?.call();
}

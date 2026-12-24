import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// A modal spinner over the current route, with an optional [message]. Dismiss
/// it with [hide].
class AppLoadingOverlay {
  AppLoadingOverlay._();

  /// Shows the overlay. Pair every call with a matching [hide].
  static void show(BuildContext context, {String? message}) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: Center(
          child: Dialog(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Padding(
              padding: const EdgeInsets.all(AppDesign.spacingLg),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  if (message != null) ...[
                    const SizedBox(width: 20),
                    Flexible(child: Text(message)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Dismisses an overlay previously shown with [show].
  static void hide(BuildContext context) {
    Navigator.of(context).pop();
  }
}

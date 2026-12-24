import 'package:flutter/material.dart';
import '../utils/error_messages.dart';
import 'common/app_dialog.dart';
import 'common/app_button.dart';

class ErrorDialog {
  /// Shows [message] in the standard error dialog, translated by
  /// [getUserFriendlyError]. Pass `translate: false` when it is already written
  /// for the user.
  static void show(BuildContext context, String message,
      {bool translate = true}) {
    final userMessage = translate ? getUserFriendlyError(message) : message;
    AppDialog.adaptive(
      context: context,
      title: 'Something went wrong',
      icon: Icons.error_outline,
      iconColor: Theme.of(context).colorScheme.error,
      content: Text(userMessage),
      actions: [
        AppButton(
          label: 'OK',
          variant: AppButtonVariant.primary,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

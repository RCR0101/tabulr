import 'package:flutter/material.dart';
import 'app_notice.dart';
import '../../utils/design_constants.dart';

class InlineErrorCard extends StatelessWidget {
  final String message;
  final VoidCallback? onDismiss;

  const InlineErrorCard({super.key, required this.message, this.onDismiss});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppDesign.spacingMd),
    child: AppNotice(
      message,
      tone: NoticeTone.error,
      action:
          onDismiss == null
              ? null
              : IconButton(
                tooltip: 'Dismiss error',
                icon: const Icon(Icons.close, size: 18),
                onPressed: onDismiss,
              ),
    ),
  );
}

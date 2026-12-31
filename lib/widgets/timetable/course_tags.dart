import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// Keep each course and its section together when an import or plan wraps.
class CourseTags extends StatelessWidget {
  const CourseTags(this.codes, {super.key, this.label});
  final Iterable<String> codes;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              '$label · ${codes.length}',
              style: theme.textTheme.titleSmall,
            ),
          ),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final code in codes)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest,
                  borderRadius: AppDesign.chipBorderRadius(context),
                ),
                child: Text(code, style: theme.textTheme.labelMedium),
              ),
          ],
        ),
      ],
    );
  }
}

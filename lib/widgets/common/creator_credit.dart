import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';

/// "Created by Aryan", the name opening their LinkedIn.
class CreatorCredit extends StatelessWidget {
  const CreatorCredit({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Created by', style: style),
        Semantics(
          link: true,
          child: Tooltip(
            message: 'Open LinkedIn',
            child: InkWell(
              onTap: () => launchUrl(
                Uri.parse(AppUrls.creatorLinkedIn),
                mode: LaunchMode.externalApplication,
              ),
              borderRadius: AppDesign.innerBorderRadius(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                child: Text(
                  'Aryan',
                  style: style?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

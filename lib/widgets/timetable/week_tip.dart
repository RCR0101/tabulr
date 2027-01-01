import 'dart:async';

import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../services/data/user_settings_service.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';

/// The two things a week can do that nothing on it shows. Shown once, and gone
/// by itself: it covers part of the week.
class WeekTip extends StatefulWidget {
  const WeekTip({super.key});

  @override
  State<WeekTip> createState() => _WeekTipState();
}

class _WeekTipState extends State<WeekTip> {
  Timer? _leave;

  @override
  void dispose() {
    _leave?.cancel();
    super.dispose();
  }

  void _done() =>
      UserSettingsService().markTutorialCompleted(TutorialSections.weekTip);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: UserSettingsService(),
    builder: (context, _) {
      final settings = UserSettingsService();
      if (!settings.isReady ||
          ResponsiveService.isShort(context) ||
          settings.isTutorialCompleted(TutorialSections.weekTip)) {
        return const SizedBox.shrink();
      }
      _leave ??= Timer(const Duration(seconds: 10), _done);
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      // Over the week and not above it: a shorter week loses its buttons.
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            elevation: 4,
            color: scheme.inverseSurface,
            borderRadius: AppDesign.cardBorderRadius(context),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      ResponsiveService.isMobile(context)
                          ? 'Tap a free hour to see what fits, or a class to switch its section.'
                          : 'Click a free hour to see what fits, or drag a class to switch its section.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onInverseSurface),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Hide tip',
                    color: scheme.onInverseSurface,
                    onPressed: _done,
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

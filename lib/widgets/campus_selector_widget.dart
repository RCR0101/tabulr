import 'dart:async';
import 'package:flutter/material.dart';
import '../services/data/campus_service.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import 'common/app_menu_choice.dart';

class CampusSelectorWidget extends StatefulWidget {
  final Function(Campus)? onCampusChanged;
  final Future<bool> Function()? confirmSwitch;

  const CampusSelectorWidget({
    super.key,
    this.onCampusChanged,
    this.confirmSwitch,
  });

  /// The switcher as an entry in an overflow menu, for phones. Disabled so the
  /// tap reaches the switcher inside.
  static PopupMenuItem<T> menuEntry<T>(
    BuildContext context, {
    Future<bool> Function()? confirmSwitch,
    void Function(Campus)? onCampusChanged,
  }) {
    return PopupMenuItem<T>(
      enabled: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDesign.spacingXs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Campus',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context)
                    .colorScheme
                    .onSurface
                    .withValues(alpha: AppDesign.opacityMedium),
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppDesign.spacingXs),
            CampusSelectorWidget(
              confirmSwitch: confirmSwitch,
              onCampusChanged: (campus) {
                Navigator.pop(context);
                onCampusChanged?.call(campus);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  State<CampusSelectorWidget> createState() => _CampusSelectorWidgetState();
}

class _CampusSelectorWidgetState extends State<CampusSelectorWidget> {
  late StreamSubscription<Campus> _campusSubscription;
  
  @override
  void initState() {
    super.initState();
    _campusSubscription = CampusService.campusChangeStream.listen((_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _campusSubscription.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<Campus>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.chipBorderRadius(context),
      position: PopupMenuPosition.under,
      menuPadding: const EdgeInsets.symmetric(vertical: 4),
      offset: const Offset(0, 4),
      tooltip: 'Select campus',
      onSelected: (Campus campus) async {
        if (campus != CampusService.currentCampus) {
          if (widget.confirmSwitch != null) {
            final confirmed = await widget.confirmSwitch!();
            if (!confirmed) return;
          }
          await CampusService.setCampus(campus);
          if (mounted) setState(() {});
          widget.onCampusChanged?.call(campus);
        }
      },
      itemBuilder: (_) => [
        for (final campus in CampusService.allCampuses)
          AppMenuChoice(
            value: campus,
            label: campus.displayName,
            icon: Icons.location_city,
            selected: campus == CampusService.currentCampus,
          ),
      ],
      // Ink, so the hover tint shows over the fill.
      child: Ink(
        padding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: ResponsiveService.isMobile(context) ? 13 : 6,
        ),
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.outline.withValues(alpha: 0.3),
            width: 1,
          ),
          borderRadius: AppDesign.chipBorderRadius(context),
          color: Theme.of(context).colorScheme.surface,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.location_city,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 6),
            Text(
              CampusService.currentCampusDisplayName,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              size: 16,
              color: Theme.of(context).colorScheme.primary,
            ),
          ],
        ),
      ),
    );
  }
}
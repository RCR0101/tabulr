import '../common/app_button_styles.dart';
import 'package:flutter/material.dart';

import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import '../app_tools.dart';
import '../common/app_button.dart';
import '../tutorial_service.dart';

/// The folded course panel: a narrow rail that restores it. Carries the build
/// actions too, which otherwise sit under the open panel.
class CollapsedCoursesRail extends StatelessWidget {
  const CollapsedCoursesRail({
    super.key,
    required this.onExpand,
    required this.onAddSwap,
    required this.onGenerate,
  });

  final VoidCallback onExpand;
  final VoidCallback onAddSwap;
  final VoidCallback onGenerate;

  @override
  Widget build(BuildContext context) {
      final scheme = Theme.of(context).colorScheme;
      return Padding(
        padding: const EdgeInsets.all(8),
        child: Material(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: AppDesign.cardBorderRadius(context),
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            width: 44,
            child: Column(
              children: [
                const SizedBox(height: 4),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  tooltip: 'Expand courses panel',
                  visualDensity: VisualDensity.compact,
                  onPressed: onExpand,
                ),
                Expanded(
                  child: InkWell(
                    onTap: onExpand,
                    child: Center(
                      child: RotatedBox(
                        quarterTurns: 3,
                        child: Text(
                          'Courses',
                          style: Theme.of(
                            context,
                          ).textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.5,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 8, endIndent: 8),
                IconButton(
                  icon: const Icon(Icons.swap_horiz),
                  tooltip: 'Add / Replace',
                  visualDensity: VisualDensity.compact,
                  onPressed: onAddSwap,
                ),
                IconButton(
                  icon: Icon(Icons.auto_awesome_mosaic, color: scheme.primary),
                  tooltip: 'Timetable Generator',
                  visualDensity: VisualDensity.compact,
                  onPressed: onGenerate,
                ),
                const SizedBox(height: 4),
              ],
            ),
          ),
        ),
      );
  }
}

/// The "build my timetable" actions, docked under the courses panel on wide
/// layouts so they never cover the grid.
class BuildActionsBar extends StatelessWidget {
  const BuildActionsBar({
    super.key,
    required this.onAddSwap,
    required this.onGenerate,
  });

  final VoidCallback onAddSwap;
  final VoidCallback onGenerate;

  @override
  Widget build(BuildContext context) {
      final scheme = Theme.of(context).colorScheme;
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        decoration: BoxDecoration(
          color: scheme.surface,
          border: Border(
            top: BorderSide(color: scheme.outline.withValues(alpha: 0.12)),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: TutorialKeys.addSwapFab,
                onPressed: onAddSwap,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Add / Replace'),
                style: AppButtonStyles.toolbar.copyWith(
                  side: WidgetStatePropertyAll(BorderSide(
                    color: scheme.outline.withValues(alpha: 0.25),
                  )),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                key: TutorialKeys.generatorFab,
                onPressed: onGenerate,
                icon: const Icon(Icons.auto_awesome_mosaic_outlined, size: 18),
                label: const Text('Generate'),
                style: AppButtonStyles.toolbar,
              ),
            ),
          ],
        ),
      );
  }
}

/// What a new student sees on an empty grid: the step most of them need first.
class EmptyTimetableCard extends StatelessWidget {
  const EmptyTimetableCard({
    super.key,
    required this.onCompulsory,
    required this.onSamples,
    required this.onGenerate,
    required this.onAddSwap,
  });

  final VoidCallback onCompulsory;
  final VoidCallback onSamples;
  final VoidCallback onGenerate;
  final VoidCallback onAddSwap;

  @override
  Widget build(BuildContext context) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final samples = AppTools.of(AppTool.sampleTimetables);
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Card(
          margin: const EdgeInsets.all(AppDesign.spacingLg),
          elevation: 6,
          shape: RoundedRectangleBorder(
            borderRadius: AppDesign.cardBorderRadius(context),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppDesign.spacingLg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Start your timetable',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppDesign.spacingSm),
                Text(
                  'Most people add their compulsory courses first, then electives.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: AppDesign.spacingLg),
                AppButton(
                  label: 'Add my compulsory courses',
                  icon: Icons.school_outlined,
                  expand: true,
                  onTap: onCompulsory,
                ),
                if (samples.isReachable) ...[
                  const SizedBox(height: AppDesign.spacingSm),
                  AppButton(
                    label: 'See ready-made timetables',
                    icon: samples.icon,
                    variant: AppButtonVariant.secondary,
                    expand: true,
                    onTap: onSamples,
                  ),
                ],
                const SizedBox(height: AppDesign.spacingSm),
                AppButton(
                  label: 'Generate one for me',
                  icon: Icons.auto_awesome_mosaic,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onTap: onGenerate,
                ),
                const SizedBox(height: AppDesign.spacingSm),
                AppButton(
                  label: 'Pick courses myself',
                  icon: Icons.search_rounded,
                  variant: AppButtonVariant.secondary,
                  expand: true,
                  onTap: onAddSwap,
                ),
              ],
            ),
          ),
        ),
      );
  }
}

/// The phone's bottom bar: courses, build and save.
class MobileEditorDock extends StatelessWidget {
  const MobileEditorDock({
    super.key,
    required this.unsaved,
    required this.saving,
    required this.onCourses,
    required this.onBuild,
    this.onRegister,
    required this.onSave,
  });

  final bool unsaved;
  final bool saving;
  final VoidCallback onCourses;
  final VoidCallback onBuild;
  final VoidCallback? onRegister;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
      final scheme = Theme.of(context).colorScheme;
      final short = ResponsiveService.isShort(context);
      Widget action(String label, IconData icon, VoidCallback tap, {Key? key}) => Expanded(
        child: TextButton(
          key: key,
          onPressed: tap,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            minimumSize: Size(0, short ? 40 : 52),
          ),
          child: Flex(
            direction: short ? Axis.horizontal : Axis.vertical,
            mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 20),
            SizedBox(height: 2, width: short ? 8 : 0),
            FittedBox(fit: BoxFit.scaleDown, child: Text(label,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ]),
        ),
      );
      return Material(
        color: scheme.surface,
        child: SafeArea(
          top: false,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: short ? 2 : 5),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: scheme.outline.withValues(alpha: 0.14)),
              ),
            ),
            child: Row(
              children: [
                action('Courses', Icons.library_books_outlined, onCourses, key: TutorialKeys.courseBrowser),
                action('Build', Icons.auto_awesome_mosaic_outlined, onBuild, key: TutorialKeys.generatorFab),
                if (onRegister != null) action('Register', Icons.fact_check_outlined, onRegister!),
                const SizedBox(width: 8),
                IconButton.outlined(
                  key: const ValueKey('mobile-editor-save'),
                  onPressed:
                      unsaved && !saving ? onSave : null,
                  icon:
                      saving
                          ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                          : Icon(
                            unsaved
                                ? Icons.save_outlined
                                : Icons.check_rounded,
                          ),
                  tooltip: unsaved ? 'Save timetable' : 'Saved',
                ),
              ],
            ),
          ),
        ),
      );
  }
}

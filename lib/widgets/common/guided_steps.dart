import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// One question at a time: how far along, the question, and what to do next.
/// The practice run, choosing backups and the generator's questions share it.
class GuidedSteps extends StatelessWidget {
  const GuidedSteps({
    super.key,
    required this.progress,
    required this.progressLabel,
    required this.step,
    required this.child,
    required this.actions,
  });

  /// A colour per step.
  final List<Color> progress;
  final String progressLabel;

  /// Changes with the question, so the next one fades in from its top.
  final Object step;
  final Widget child;
  final Widget actions;

  static Color waiting(BuildContext context) =>
      Theme.of(context).colorScheme.onSurface.withAlpha(28);

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Semantics(
          label: progressLabel,
          child: Row(
            children: [
              for (final color in progress)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: AppDesign.pillBorderRadius,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      Expanded(
        child: AnimatedSwitcher(
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppDesign.motionFast,
          layoutBuilder:
              (now, before) => Stack(
                fit: StackFit.expand,
                children: [...before, if (now != null) now],
              ),
          child: SingleChildScrollView(
            key: ValueKey(step),
            primary: false,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
            child: child,
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: actions,
      ),
    ],
  );
}

/// The one thing a step is about, large, between two quiet lines.
class StepHeading extends StatelessWidget {
  const StepHeading(this.title, {super.key, this.over, this.under, this.color});
  final String title;
  final String? over, under;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      children: [
        if (over case final text?) ...[
          Text(text, style: quiet, textAlign: TextAlign.center),
          const SizedBox(height: 6),
        ],
        Text(
          title,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        if (under case final text? when text.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(text, style: quiet, textAlign: TextAlign.center),
        ],
      ],
    );
  }
}

/// Two buttons of the same width.
class StepButtons extends StatelessWidget {
  const StepButtons(this.first, this.second, {super.key});
  final Widget first, second;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth <
          20 * MediaQuery.textScalerOf(context).scale(14)) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [second, first],
        );
      }
      return Row(
        spacing: 12,
        children: [Expanded(child: first), Expanded(child: second)],
      );
    },
  );
}

/// An answer to tap. [strong] marks the suggested or chosen one.
class ChoiceCard extends StatelessWidget {
  const ChoiceCard({
    super.key,
    required this.title,
    required this.onTap,
    this.detail = '',
    this.leading,
    this.trailing,
    this.strong = false,
    this.selected,
  });

  final String title, detail;
  final Widget? leading, trailing;
  final bool strong;

  /// Null where a tap answers at once and nothing stays chosen.
  final bool? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color:
              strong
                  ? scheme.primary.withAlpha(24)
                  : AppDesign.cardColor(context),
          shape: RoundedRectangleBorder(
            borderRadius: AppDesign.cardBorderRadius(context),
            side: BorderSide(
              color: strong ? scheme.primary : scheme.outline.withAlpha(70),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  if (leading case final widget?) ...[
                    widget,
                    const SizedBox(width: 14),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (detail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            detail,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (trailing case final widget?) ...[
                    const SizedBox(width: 12),
                    widget,
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

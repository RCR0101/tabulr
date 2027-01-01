import 'package:flutter/material.dart';

import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import 'timetable_blocks.dart';

/// Splits one slot between the sections that meet in it: side by side, then in
/// rows.
class GhostTiles extends StatelessWidget {
  const GhostTiles({super.key, required this.children, this.onMore});

  final List<Widget> children;

  /// Shows them all as a list, for when the slot is too small.
  final VoidCallback? onMore;

  /// Enough for a section id like "T10".
  static const double _minWidth = 36;
  static const double _minHeight = 20;

  Widget _more(BuildContext context, int n) => Semantics(
        label: '$n more sections',
        button: true,
        excludeSemantics: true,
        onTap: onMore,
        child: AppTappable(
          onTap: onMore,
          borderRadius: AppDesign.innerBorderRadius(context),
          child: Center(
            child: FittedBox(
              child: Text(
                '+$n',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final all = this.children;
          final columns = (box.maxWidth ~/ _minWidth).clamp(1, all.length);
          final room = columns * (box.maxHeight ~/ _minHeight).clamp(1, all.length);
          final children = onMore == null || all.length <= room
              ? all
              : [
                  ...all.take(room - 1),
                  _more(context, all.length - room + 1),
                ];
          return Column(
            children: [
              for (var i = 0; i < children.length; i += columns)
                Expanded(
                  child: Row(
                    children: [
                      for (final child in children.skip(i).take(columns))
                        Expanded(child: child),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

/// Where an alternative section would sit: a dashed card, in the error colour
/// when it would clash.
class GhostCard extends StatelessWidget {
  const GhostCard({
    super.key,
    required this.section,
    required this.accent,
    required this.clashes,
    this.courseCode,
    this.onTap,
    this.from,
    this.assess,
  });

  final Section section;
  final Color accent;
  final bool clashes;

  /// Named on a preview, whose course may not be on the grid yet.
  final String? courseCode;

  /// Null on a preview, which is added from the list it came from.
  final VoidCallback? onTap;

  /// The section that may be dropped here, which does what a tap does.
  final String? from;
  final String? Function()? assess;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final radius = AppDesign.blockBorderRadius(context, height: bounds.maxHeight, width: bounds.maxWidth);
      if (from == null) return _card(context, radius, over: false);
      return DragTarget<String>(
        onWillAcceptWithDetails: (d) => d.data == from,
        onAcceptWithDetails: (_) => onTap?.call(),
        builder: (_, held, _) => _card(context, radius, over: held.isNotEmpty),
      );
    },
  );

  Widget _card(BuildContext context, BorderRadius radius, {required bool over}) {
    final scheme = Theme.of(context).colorScheme;
    final status = over ? assess?.call() : null;
    final tint = switch (status) {
      'Fits' => AppDesign.success(context),
      'Repair' => AppDesign.warning(context),
      null => clashes ? scheme.error : accent,
      _ => scheme.error,
    };
    return Semantics(
      label:
          '${onTap == null ? 'Preview of $courseCode' : 'Switch to'} ${section.sectionId}${clashes ? ', clashes' : ''}',
      button: onTap != null,
      child: AppTappable(
          onTap: onTap,
          borderRadius: radius,
          child: Padding(
            padding: const EdgeInsets.all(1.5),
            child: CustomPaint(
              painter: _DashedBorderPainter(
                color: tint.withValues(alpha: 0.9),
                fill: tint.withValues(alpha: over ? 0.32 : 0.10),
                radius: radius.topLeft.x,
              ),
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(3),
                  // Shrinks with its share of the slot rather than cutting the
                  // id short, which is the one thing that tells these apart.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (courseCode case final code?)
                          Text(
                            code,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.2,
                              fontWeight: FontWeight.w700,
                              color: tint,
                            ),
                          ),
                        Text(
                          section.sectionId,
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: tint,
                          ),
                        ),
                        if (clashes || status != null)
                          Text(
                            status ?? 'clash',
                            style: TextStyle(
                              fontSize: 11,
                              height: 1.2,
                              fontWeight: FontWeight.w600,
                              color: tint,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
    );
  }
}

/// Where the week this one is compared with has a class.
class FormerTile extends StatelessWidget {
  const FormerTile({super.key, required this.slot, required this.week, required this.accent});

  final TimetableSlot slot;
  final String week;
  final Color accent;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Padding(
      padding: const EdgeInsets.all(3),
      child: CustomPaint(
        painter: _DashedBorderPainter(
          color: accent.withValues(alpha: .8),
          // Hides the edges of the empty hours under it.
          fill: Color.alphaBlend(accent.withValues(alpha: .05), Theme.of(context).scaffoldBackgroundColor),
          radius: AppDesign.blockBorderRadius(context, height: box.maxHeight, width: box.maxWidth).topLeft.x,
        ),
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
              TextSpan(
                // A phone's closed day has room for one word a line.
                text: box.maxWidth < 70
                    ? '${slot.courseCode} ${slot.sectionId}'.replaceAll(' ', '\n')
                    : '${slot.courseCode} ${slot.sectionId}',
                style: TextStyle(fontWeight: FontWeight.w700, color: accent),
                children: [
                  if (box.maxWidth >= 70)
                  TextSpan(
                    text: '\nhere in $week',
                    style: TextStyle(
                      fontWeight: FontWeight.w400,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11.5, height: 1.3),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Brings a preview into view when it first appears outside the visible part of
/// the week. Does nothing when it is already on screen.
class ScrollIntoView extends StatefulWidget {
  const ScrollIntoView({super.key, required this.child});

  final Widget child;

  @override
  State<ScrollIntoView> createState() => _ScrollIntoViewState();
}

class _ScrollIntoViewState extends State<ScrollIntoView> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      for (final policy in [
        ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
        ScrollPositionAlignmentPolicy.keepVisibleAtStart,
      ]) {
        if (!mounted) return;
        await Scrollable.ensureVisible(
          context,
          duration:
              MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : AppDesign.motionFast,
          alignmentPolicy: policy,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _DashedBorderPainter extends CustomPainter {
  const _DashedBorderPainter({
    required this.color,
    required this.fill,
    required this.radius,
  });

  final Color color;
  final Color fill;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = fill);
    final path = Path()..addRRect(rrect);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    const dash = 5.0, gap = 4.0;
    for (final metric in path.computeMetrics()) {
      double d = 0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + dash), stroke);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) =>
      old.color != color || old.fill != fill || old.radius != radius;
}

/// A class as it looks under the pointer while it is being dragged.
class SectionTile extends StatelessWidget {
  const SectionTile({
    super.key,
    required this.block,
    required this.color,
    required this.width,
    required this.height,
  });

  final CourseBlock block;
  final Color color;
  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    elevation: 6,
    borderRadius: AppDesign.blockBorderRadius(context, height: height, width: width),
    child: SizedBox(
      width: width,
      height: height,
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '${block.slot.courseCode}\n${block.slot.sectionId}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.surface,
            ),
          ),
        ),
      ),
    ),
  );
}

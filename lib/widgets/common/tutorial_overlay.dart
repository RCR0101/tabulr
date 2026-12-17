import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../utils/design_constants.dart';

enum TutorialHighlightShape { rRect, circle }

enum TutorialCardAlign { auto, top, bottom, left, right }

class TutorialStep {
  const TutorialStep({
    required this.targetKey,
    required this.title,
    required this.description,
    this.shape = TutorialHighlightShape.rRect,
    this.align = TutorialCardAlign.auto,
    this.maxWidth = 380,
    this.initialRect,
  });

  final GlobalKey targetKey;
  final String title;
  final String description;
  final TutorialHighlightShape shape;
  final TutorialCardAlign align;
  final double maxWidth;
  final Rect? initialRect;
}

/// Interactive onboarding overlay whose spotlight cutout glides smoothly from
/// target to target without fading the backdrop to black between steps, and
/// whose explanation card stays clamped inside the viewport regardless of
/// target size or screen-edge alignment.
class TutorialOverlay extends StatefulWidget {
  const TutorialOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
    required this.onSkip,
  });

  final List<TutorialStep> steps;
  final VoidCallback onFinish;
  final VoidCallback onSkip;

  @override
  State<TutorialOverlay> createState() => TutorialOverlayState();
}

class TutorialOverlayState extends State<TutorialOverlay>
    with TickerProviderStateMixin, WidgetsBindingObserver {
  int _index = 0;
  bool _exiting = false;
  Size? _lastViewport;

  late Rect _fromRect;
  late Rect _toRect;
  late TutorialHighlightShape _fromShape;
  late TutorialHighlightShape _toShape;

  late final AnimationController _entryController;
  late final AnimationController _morphController;
  late final Animation<double> _morphCurve;
  final FocusNode _keyboardFocus = FocusNode(debugLabel: 'tutorial_overlay');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _entryController = AnimationController(
      vsync: this,
      duration: AppDesign.motionStandard,
    );
    _morphController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1.0,
    );
    _morphCurve = CurvedAnimation(
      parent: _morphController,
      curve: AppDesign.curveStandard,
    );

    final firstRect = _resolveRect(widget.steps.first);
    _fromRect = firstRect;
    _toRect = firstRect;
    _fromShape = widget.steps.first.shape;
    _toShape = widget.steps.first.shape;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final reduceMotion = MediaQuery.disableAnimationsOf(context);
      _entryController.duration =
          reduceMotion ? Duration.zero : AppDesign.motionStandard;
      _syncTargetRect();
      _entryController.forward();
      _keyboardFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _entryController.dispose();
    _morphController.dispose();
    _keyboardFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTargetRect();
    });
  }

  void _syncTargetRect() {
    if (!mounted || _morphController.isAnimating) return;
    final resolved = _resolveRect(widget.steps[_index]);
    if (resolved != _toRect) {
      setState(() {
        _fromRect = resolved;
        _toRect = resolved;
      });
    }
  }

  Rect _resolveRect(TutorialStep step) {
    final ctx = step.targetKey.currentContext;
    if (ctx != null) {
      final render = ctx.findRenderObject();
      if (render is RenderBox &&
          render.attached &&
          render.hasSize &&
          !render.debugNeedsLayout) {
        final origin = render.localToGlobal(Offset.zero);
        return origin & render.size;
      }
    }
    return step.initialRect ?? const Rect.fromLTWH(0, 0, 120, 48);
  }

  /// Exposed for tests verifying continuous transition without scrim reset.
  int get currentIndex => _index;

  /// Exposed for tests inspecting overlay animation progress.
  double get backdropOpacity => _entryController.value * 0.78;

  void next() {
    if (_exiting) return;
    if (_index + 1 >= widget.steps.length) {
      _dismiss(completed: true);
      return;
    }
    _moveTo(_index + 1);
  }

  void previous() {
    if (_exiting || _index <= 0) return;
    _moveTo(_index - 1);
  }

  void skip() {
    if (_exiting) return;
    _dismiss(completed: false);
  }

  void _moveTo(int nextIndex) {
    final currentStep = widget.steps[_index];
    final nextStep = widget.steps[nextIndex];
    final currentAnimated =
        Rect.lerp(_fromRect, _toRect, _morphCurve.value) ?? _toRect;

    _fromRect = currentAnimated;
    _fromShape = currentStep.shape;
    _toRect = _resolveRect(nextStep);
    _toShape = nextStep.shape;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    _morphController.duration =
        reduceMotion ? Duration.zero : const Duration(milliseconds: 280);

    setState(() => _index = nextIndex);
    _morphController.forward(from: 0.0);
  }

  Future<void> _dismiss({required bool completed}) async {
    _exiting = true;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (!reduceMotion) {
      _entryController.duration = AppDesign.motionFast;
      await _entryController.reverse();
    }
    if (!mounted) return;
    if (completed) {
      widget.onFinish();
    } else {
      widget.onSkip();
    }
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final step = widget.steps[_index];

    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        if (event.logicalKey == LogicalKeyboardKey.escape) {
          skip();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowRight ||
            event.logicalKey == LogicalKeyboardKey.enter) {
          next();
          return KeyEventResult.handled;
        }
        if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
          previous();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Material(
        type: MaterialType.transparency,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final viewport = constraints.biggest;
            if (_lastViewport != viewport) {
              _lastViewport = viewport;
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) _syncTargetRect();
              });
            }

            return AnimatedBuilder(
              animation: Listenable.merge([_entryController, _morphCurve]),
              builder: (context, child) {
                final t = _morphCurve.value;
                final activeRect =
                    (Rect.lerp(_fromRect, _toRect, t) ?? _toRect).inflate(8);
                final isCircle =
                    t < 0.5
                        ? _fromShape == TutorialHighlightShape.circle
                        : _toShape == TutorialHighlightShape.circle;
                final scrimOpacity = _entryController.value * 0.78;
                final cardOpacity = _entryController.value;

                return Stack(
                  children: [
                    Positioned.fill(
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapDown: (details) {
                          if (activeRect.contains(details.localPosition)) {
                            next();
                          }
                        },
                        child: CustomPaint(
                          painter: _SpotlightScrimPainter(
                            hole: activeRect,
                            isCircle: isCircle,
                            opacity: scrimOpacity,
                            ringColor: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(
                              alpha: 0.7 * _entryController.value,
                            ),
                          ),
                        ),
                      ),
                    ),
                    CustomSingleChildLayout(
                      delegate: _TutorialCardLayoutDelegate(
                        targetRect: activeRect,
                        preferredAlign: step.align,
                        maxCardWidth: step.maxWidth,
                        viewport: viewport,
                      ),
                      child: Opacity(
                        opacity: cardOpacity,
                        child: child,
                      ),
                    ),
                  ],
                );
              },
              child: _TutorialCard(
                step: step,
                index: _index,
                total: widget.steps.length,
                reduceMotion: reduceMotion,
                onSkip: skip,
                onBack: _index > 0 ? previous : null,
                onNext: next,
              ),
            );
          },
        ),
      ),
    );
  }
}

class _TutorialCard extends StatelessWidget {
  const _TutorialCard({
    required this.step,
    required this.index,
    required this.total,
    required this.reduceMotion,
    required this.onSkip,
    required this.onBack,
    required this.onNext,
  });

  final TutorialStep step;
  final int index;
  final int total;
  final bool reduceMotion;
  final VoidCallback onSkip;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isLast = index == total - 1;

    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: step.maxWidth),
      child: Container(
        key: const ValueKey('tutorial-card'),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: scheme.surface.withValues(alpha: 0.97),
          borderRadius: AppDesign.cardBorderRadius(context),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.3),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
            AnimatedSwitcher(
              duration:
                  reduceMotion ? Duration.zero : AppDesign.motionFast,
              switchInCurve: AppDesign.curveStandard,
              switchOutCurve: Curves.easeInCubic,
              layoutBuilder:
                  (currentChild, previousChildren) => Stack(
                    alignment: AlignmentDirectional.topStart,
                    children: [
                      ...previousChildren,
                      if (currentChild != null) currentChild,
                    ],
                  ),
              child: Column(
                key: ValueKey(index),
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          step.title,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: scheme.primary,
                          ),
                        ),
                      ),
                      if (total > 1) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer.withValues(
                              alpha: 0.65,
                            ),
                            borderRadius: AppDesign.chipBorderRadius(context),
                          ),
                          child: Text(
                            '${index + 1} / $total',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: scheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    step.description,
                    style: TextStyle(
                      fontSize: 14,
                      color: scheme.onSurface.withValues(
                        alpha: AppDesign.opacityHigh,
                      ),
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: onSkip,
                  child: Text(
                    'Skip',
                    style: TextStyle(
                      color: scheme.onSurface.withValues(
                        alpha: AppDesign.opacityMedium,
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onBack != null) ...[
                      OutlinedButton(
                        onPressed: onBack,
                        style: OutlinedButton.styleFrom(
                          side: BorderSide(
                            color: scheme.outline.withValues(alpha: 0.35),
                          ),
                        ),
                        child: const Text('Back'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    FilledButton(
                      onPressed: onNext,
                      child: Text(isLast ? 'Done' : 'Next'),
                    ),
                  ],
                ),
              ],
            ),
          ],
          ),
        ),
      ),
    );
  }
}

class _SpotlightScrimPainter extends CustomPainter {
  const _SpotlightScrimPainter({
    required this.hole,
    required this.isCircle,
    required this.opacity,
    required this.ringColor,
  });

  final Rect hole;
  final bool isCircle;
  final double opacity;
  final Color ringColor;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final cutout = Path();
    if (isCircle) {
      final diameter = math.max(hole.width, hole.height);
      final circleRect = Rect.fromCenter(
        center: hole.center,
        width: diameter,
        height: diameter,
      );
      cutout.addOval(circleRect);
    } else {
      cutout.addRRect(
        RRect.fromRectAndRadius(hole, const Radius.circular(12)),
      );
    }

    final scrimPath = Path.combine(PathOperation.difference, full, cutout);
    canvas.drawPath(
      scrimPath,
      Paint()..color = Colors.black.withValues(alpha: opacity),
    );

    final ringPaint =
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = ringColor;
    if (isCircle) {
      final diameter = math.max(hole.width, hole.height);
      canvas.drawOval(
        Rect.fromCenter(
          center: hole.center,
          width: diameter,
          height: diameter,
        ),
        ringPaint,
      );
    } else {
      canvas.drawRRect(
        RRect.fromRectAndRadius(hole, const Radius.circular(12)),
        ringPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_SpotlightScrimPainter oldDelegate) =>
      oldDelegate.hole != hole ||
      oldDelegate.isCircle != isCircle ||
      oldDelegate.opacity != opacity ||
      oldDelegate.ringColor != ringColor;
}

class _TutorialCardLayoutDelegate extends SingleChildLayoutDelegate {
  const _TutorialCardLayoutDelegate({
    required this.targetRect,
    required this.preferredAlign,
    required this.maxCardWidth,
    required this.viewport,
  });

  final Rect targetRect;
  final TutorialCardAlign preferredAlign;
  final double maxCardWidth;
  final Size viewport;

  static const double _gap = 16.0;
  static const double _margin = 16.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final safeMaxW = math.max(
      200.0,
      math.min(maxCardWidth, viewport.width - _margin * 2),
    );
    final safeMaxH = math.max(120.0, viewport.height - _margin * 2);
    return BoxConstraints(maxWidth: safeMaxW, maxHeight: safeMaxH);
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = _margin;
    final maxX = math.max(minX, viewport.width - childSize.width - _margin);
    final minY = _margin;
    final maxY = math.max(minY, viewport.height - childSize.height - _margin);

    final spaceBelow = viewport.height - targetRect.bottom - _gap - _margin;
    final spaceAbove = targetRect.top - _gap - _margin;
    final spaceRight = viewport.width - targetRect.right - _gap - _margin;
    final spaceLeft = targetRect.left - _gap - _margin;

    final fitsBelow = spaceBelow >= childSize.height;
    final fitsAbove = spaceAbove >= childSize.height;
    final fitsRight = spaceRight >= childSize.width;
    final fitsLeft = spaceLeft >= childSize.width;

    // Choose placement in priority order without pushing the card offscreen.
    final order = switch (preferredAlign) {
      TutorialCardAlign.right => [
        TutorialCardAlign.right,
        TutorialCardAlign.left,
        TutorialCardAlign.bottom,
        TutorialCardAlign.top,
      ],
      TutorialCardAlign.left => [
        TutorialCardAlign.left,
        TutorialCardAlign.right,
        TutorialCardAlign.bottom,
        TutorialCardAlign.top,
      ],
      TutorialCardAlign.top => [
        TutorialCardAlign.top,
        TutorialCardAlign.bottom,
        TutorialCardAlign.left,
        TutorialCardAlign.right,
      ],
      TutorialCardAlign.bottom => [
        TutorialCardAlign.bottom,
        TutorialCardAlign.top,
        TutorialCardAlign.left,
        TutorialCardAlign.right,
      ],
      TutorialCardAlign.auto => [
        if (targetRect.height > viewport.height * 0.45) ...[
          TutorialCardAlign.right,
          TutorialCardAlign.left,
          TutorialCardAlign.bottom,
          TutorialCardAlign.top,
        ] else ...[
          TutorialCardAlign.bottom,
          TutorialCardAlign.top,
          TutorialCardAlign.left,
          TutorialCardAlign.right,
        ],
      ],
    };

    TutorialCardAlign chosen = order.first;
    var foundFit = false;
    for (final candidate in order) {
      final ok = switch (candidate) {
        TutorialCardAlign.bottom => fitsBelow,
        TutorialCardAlign.top => fitsAbove,
        TutorialCardAlign.right => fitsRight,
        TutorialCardAlign.left => fitsLeft,
        TutorialCardAlign.auto => false,
      };
      if (ok) {
        chosen = candidate;
        foundFit = true;
        break;
      }
    }

    // If nothing fits with full margin, pick whichever side has the most room.
    if (!foundFit) {
      final bestSpace = <TutorialCardAlign, double>{
        TutorialCardAlign.bottom: spaceBelow,
        TutorialCardAlign.top: spaceAbove,
        TutorialCardAlign.right: spaceRight,
        TutorialCardAlign.left: spaceLeft,
      };
      chosen =
          bestSpace.entries.reduce((a, b) => a.value >= b.value ? a : b).key;
    }

    // Center horizontally over/under the target when top/bottom; clamp into
    // viewport so edge targets (like the rightmost tools button) stay neatly
    // tucked on screen instead of clipping off the right edge.
    double dx;
    double dy;
    switch (chosen) {
      case TutorialCardAlign.right:
        dx = (targetRect.right + _gap).clamp(minX, maxX);
        dy = targetRect.top.clamp(minY, maxY);
      case TutorialCardAlign.left:
        dx = (targetRect.left - childSize.width - _gap).clamp(minX, maxX);
        dy = targetRect.top.clamp(minY, maxY);
      case TutorialCardAlign.bottom:
        dx = (targetRect.center.dx - childSize.width / 2).clamp(minX, maxX);
        dy = (targetRect.bottom + _gap).clamp(minY, maxY);
      case TutorialCardAlign.top:
        dx = (targetRect.center.dx - childSize.width / 2).clamp(minX, maxX);
        dy = (targetRect.top - childSize.height - _gap).clamp(minY, maxY);
      case TutorialCardAlign.auto:
        dx = minX;
        dy = minY;
    }

    return Offset(dx, dy);
  }

  @override
  bool shouldRelayout(_TutorialCardLayoutDelegate oldDelegate) =>
      oldDelegate.targetRect != targetRect ||
      oldDelegate.preferredAlign != preferredAlign ||
      oldDelegate.maxCardWidth != maxCardWidth ||
      oldDelegate.viewport != viewport;
}

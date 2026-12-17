import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Asserts that rendered text, icons, and badges in the current widget tree are
/// not silently clipped by non-scroll ancestors (for example a tight `AppBar`
/// `toolbarHeight` or a fixed-height `Container`/`ClipRRect`).
///
/// Unlike Flutter's built-in `RenderFlex` overflow check, which only fires on
/// overflowing `Row`/`Column` children, checking actual painted bounds against
/// non-viewport clipping ancestors and verifying `RenderParagraph` geometry
/// catches silent clipping (like a pill squeezed inside a 44 px toolbar).
void expectNoUnexpectedClipping(WidgetTester tester) {
  final rootView = tester.binding.renderViews.first;
  final issues = <String>[];

  void visit(RenderObject node, List<(RenderBox box, String label)> clips) {
    final nextClips = List<(RenderBox, String)>.from(clips);

    // Stop tracking outer clips once inside a scrollable viewport, because
    // scroll views intentionally clip offscreen items along their scroll axis.
    if (node is RenderAbstractViewport) {
      node.visitChildren((child) => visit(child, const []));
      return;
    }

    if (node is RenderBox && node.hasSize) {
      final parentWidget = (node.debugCreator as DebugCreator?)?.element.widget;
      final isToolbarOrClip =
          node is RenderClipRect ||
          node is RenderClipRRect ||
          node is RenderClipPath ||
          node is RenderPhysicalModel ||
          node is RenderPhysicalShape ||
          (parentWidget is NavigationToolbar) ||
          (parentWidget is AppBar);

      if (node is RenderParagraph) {
        final text = node.text.toPlainText().trim();
        if (text.isNotEmpty) {
          final isIntentionalEllipsis =
              node.overflow == TextOverflow.ellipsis ||
              node.overflow == TextOverflow.fade;
          if (node.didExceedMaxLines && !isIntentionalEllipsis) {
            issues.add(
              'Text "$text" exceeded maxLines (${node.maxLines}) without '
              'ellipsis/fade (size=${node.size}).',
            );
          }
          // Single-line intrinsic height check catches vertical crushing inside
          // fixed-height containers or tight AppBar action constraints.
          final minHeight = node.getMinIntrinsicHeight(node.size.width);
          if (node.size.height + 0.5 < minHeight && !isIntentionalEllipsis) {
            issues.add(
              'Text "$text" vertically clipped: rendered height '
              '${node.size.height.toStringAsFixed(1)} < intrinsic '
              '${minHeight.toStringAsFixed(1)}.',
            );
          }
        }
      }

      if (node is RenderParagraph ||
          (parentWidget is Container && parentWidget.decoration != null)) {
        final globalRect = MatrixUtils.transformRect(
          node.getTransformTo(rootView),
          Offset.zero & node.size,
        );
        for (final (clipBox, clipLabel) in clips) {
          final clipRect = MatrixUtils.transformRect(
            clipBox.getTransformTo(rootView),
            Offset.zero & clipBox.size,
          );
          if (globalRect.top < clipRect.top - 0.5 ||
              globalRect.bottom > clipRect.bottom + 0.5 ||
              globalRect.left < clipRect.left - 0.5 ||
              globalRect.right > clipRect.right + 0.5) {
            final label =
                node is RenderParagraph
                    ? 'Text("${node.text.toPlainText().trim()}")'
                    : '${parentWidget.runtimeType}';
            issues.add(
              '$label ($globalRect) extends outside $clipLabel ($clipRect).',
            );
          }
        }
      }

      if (isToolbarOrClip && _actuallyClips(node, parentWidget)) {
        final label = parentWidget?.runtimeType.toString() ?? '${node.runtimeType}';
        nextClips.add((node, label));
      }
    }

    node.visitChildren((child) => visit(child, nextClips));
  }

  visit(rootView, const []);

  expect(
    issues,
    isEmpty,
    reason: 'Unexpected UI clipping detected:\n${issues.join('\n')}',
  );
}

bool _actuallyClips(RenderObject node, Widget? widget) {
  if (widget is NavigationToolbar || widget is AppBar) return true;
  if (node is RenderClipRect) return node.clipBehavior != Clip.none;
  if (node is RenderClipRRect) return node.clipBehavior != Clip.none;
  if (node is RenderClipPath) return node.clipBehavior != Clip.none;
  if (node is RenderPhysicalModel) return node.clipBehavior != Clip.none;
  if (node is RenderPhysicalShape) return node.clipBehavior != Clip.none;
  return false;
}

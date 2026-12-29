import 'package:flutter/material.dart';

/// Scrolls, with a bar that stays: something is cut off, so there is more below.
class ScrollCue extends StatefulWidget {
  const ScrollCue({super.key, required this.storageKey, required this.child});

  /// Remembers how far it was scrolled.
  final PageStorageKey<String> storageKey;
  final Widget child;

  @override
  State<ScrollCue> createState() => _ScrollCueState();
}

class _ScrollCueState extends State<ScrollCue> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _scroll,
    thumbVisibility: true,
    child: SingleChildScrollView(
      key: widget.storageKey,
      controller: _scroll,
      child: widget.child,
    ),
  );
}

part of 'timetable_grid.dart';

/// Moving between classes with the arrow keys, and the slide to a new slot.
extension _GridKeys on _TimetableGridState {
  static String idOf(CourseBlock block) =>
      '${block.day.name} ${block.startHour} ${block.sectionKey}';

  /// Every class drawn, top to bottom and then across the days.
  List<CourseBlock> get _inOrder => [
    for (final day in DayOfWeek.values) ..._on(day),
  ];

  List<CourseBlock> _on(DayOfWeek day) => [
    for (final laid in [..._blocks.laidOutFor(day)]..sort((a, b) {
      final byTime = a.block.startHour.compareTo(b.block.startHour);
      return byTime != 0 ? byTime : a.lane.compareTo(b.lane);
    }))
      laid.block,
  ];

  void _onWeekKey() {
    switch (widget.keys?.last) {
      case WeekKey.dismiss:
        _selectSection(null);
      case WeekKey.enter:
        final all = _inOrder;
        final today = _todayOfWeek(_today);
        final start =
            all.where((b) => idOf(b) == _lastFocused).firstOrNull ??
            all.where((b) => b.day == today).firstOrNull ??
            all.firstOrNull;
        if (start != null) _focusOn(start);
      case null:
    }
  }

  void _focusOn(CourseBlock block, {bool back = false}) {
    final node = _nodes[idOf(block)];
    final at = node?.context;
    if (node == null || at == null) return;
    node.requestFocus();
    Scrollable.ensureVisible(
      at,
      alignmentPolicy:
          back
              ? ScrollPositionAlignmentPolicy.keepVisibleAtStart
              : ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
    );
  }

  /// The class [step] places along [block]'s day, or on the nearest day with
  /// one, at about the same time.
  CourseBlock? _neighbour(CourseBlock block, int step, {required bool sameDay}) {
    if (sameDay) {
      final day = _on(block.day);
      final at = day.indexWhere((b) => idOf(b) == idOf(block));
      return at < 0 ? null : day.elementAtOrNull(at + step < 0 ? day.length : at + step);
    }
    for (var d = block.day.index + step; d >= 0 && d < DayOfWeek.values.length; d += step) {
      final day = _on(DayOfWeek.values[d]);
      if (day.isEmpty) continue;
      return day.reduce(
        (a, b) =>
            (b.startHour - block.startHour).abs() <
                    (a.startHour - block.startHour).abs()
                ? b
                : a,
      );
    }
    return null;
  }

  KeyEventResult _onBlockKey(CourseBlock block, KeyEvent event) {
    final keyboard = HardwareKeyboard.instance;
    if (event is KeyUpEvent ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final vertical = widget.layout == TimetableLayout.vertical;
    final (int, bool)? move = switch (key) {
      LogicalKeyboardKey.arrowUp => (-1, vertical),
      LogicalKeyboardKey.arrowDown => (1, vertical),
      LogicalKeyboardKey.arrowLeft => (-1, !vertical),
      LogicalKeyboardKey.arrowRight => (1, !vertical),
      _ => null,
    };
    if (move != null) {
      final to = _neighbour(block, move.$1, sameDay: move.$2);
      if (to != null) _focusOn(to, back: move.$1 < 0);
      return KeyEventResult.handled; // at an edge too, or the page scrolls
    }
    if (event is KeyRepeatEvent) return KeyEventResult.ignored;
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space) {
      _press(block);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.keyO && _canGhost) {
      _toggleGhosts(block);
      return KeyEventResult.handled;
    }
    final remove = widget.onRemoveSection;
    if ((key == LogicalKeyboardKey.delete ||
            key == LogicalKeyboardKey.backspace) &&
        remove != null) {
      // On to the next class first, or the arrows have nowhere to start from.
      final all = _inOrder;
      final at = all.indexWhere((b) => idOf(b) == idOf(block));
      final next =
          [...all.skip(at + 1), ...all.take(at).toList().reversed]
              .where((b) => b.sectionKey != block.sectionKey)
              .firstOrNull;
      if (next != null) _focusOn(next);
      remove(block.slot.courseCode, block.slot.sectionId);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _press(CourseBlock block) {
    _selectSection(block.sectionKey);
    widget.onSlotTap?.call(block);
  }

  /// How far each class has come since the last build, when its course changed
  /// section. The nth class of the week comes from where the nth one was.
  Map<CourseBlock, Offset> _slidesFrom(_GridGeometry geo) {
    if (!_canGhost || _ghostKey.value != null || _preview != null) return const {};
    final now = <String, (String, List<Offset>)>{};
    final moved = <CourseBlock, Offset>{};
    for (final (column, day) in geo.days.indexed) {
      for (final laid in _blocks.laidOutFor(day)) {
        final block = laid.block;
        final id = block.slot.sectionId;
        if (id.isEmpty || !geo.hours.contains(block.startHour)) continue;
        final role = '${block.slot.courseCode} ${id[0]}';
        final at =
            _rectOf(laid, geo).topLeft +
            (geo.vertical
                ? Offset(column * geo.columnExtent, 0)
                : Offset(0, column * geo.rowExtent));
        final (_, places) = now[role] ??= (block.sectionKey, []);
        final was = _places[role];
        if (was != null && was.$1 != block.sectionKey) {
          moved[block] = was.$2[min(places.length, was.$2.length - 1)] - at;
        }
        places.add(at);
      }
    }
    _places = now;
    return moved;
  }

  /// [laid]'s place within its own day.
  Rect _rectOf(LaidOutBlock laid, _GridGeometry geo) {
    final block = laid.block;
    // Clamp against the visible tail so a cropped grid cannot overflow.
    final span =
        block.endHour.clamp(block.startHour, geo.hours.last) -
        block.startHour +
        1;
    final along = (block.startHour - geo.hours.first).toDouble();
    final share = 1.0 / laid.laneCount;
    final width = geo.columnExtent * (geo.vertical ? share : span);
    final height = geo.rowExtent * (geo.vertical ? span : share);
    return Rect.fromLTWH(
      geo.vertical ? laid.lane * width : along * geo.columnExtent,
      geo.vertical ? along * geo.rowExtent : laid.lane * height,
      width,
      height,
    );
  }
}

/// Makes one class reachable by keyboard, and findable by [id] in [nodes].
class _BlockFocus extends StatefulWidget {
  const _BlockFocus({
    required this.id,
    required this.nodes,
    required this.skip,
    required this.onKey,
    required this.onFocus,
    required this.child,
  });

  final String id;
  final Map<String, FocusNode> nodes;

  /// Left out of Tab: one stop for the week, then the arrows.
  final bool skip;
  final KeyEventResult Function(KeyEvent) onKey;
  final ValueChanged<bool> onFocus;
  final Widget child;

  @override
  State<_BlockFocus> createState() => _BlockFocusState();
}

class _BlockFocusState extends State<_BlockFocus> {
  final _node = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.nodes[widget.id] = _node;
  }

  @override
  void didUpdateWidget(_BlockFocus oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.id == widget.id) return;
    if (widget.nodes[oldWidget.id] == _node) widget.nodes.remove(oldWidget.id);
    widget.nodes[widget.id] = _node;
  }

  @override
  void dispose() {
    if (widget.nodes[widget.id] == _node) widget.nodes.remove(widget.id);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _node,
    skipTraversal: widget.skip,
    onKeyEvent: (_, event) => widget.onKey(event),
    onFocusChange: widget.onFocus,
    child: widget.child,
  );
}

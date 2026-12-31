part of 'timetable_grid.dart';

/// One class block, with content chosen from the space available.
class _BlockCard extends StatelessWidget {
  const _BlockCard({
    super.key,
    required this.block,
    required this.accent,
    required this.width,
    required this.height,
    required this.isHovered,
    required this.isSelected,
    required this.isTouch,
    required this.isForExport,
    required this.sharesCell,
    required this.textScaler,
    required this.visibleFields,
    required this.incompleteWarning,
    required this.onEnter,
    required this.onExit,
    required this.onTap,
    required this.onDragCancel,
    required this.onRemove,
    this.clashPulse,
    this.isGhostSource = false,
    this.isQuiet = false,
    this.onAlternatives,
    this.showsFocus = false,
    required this.focus,
    required this.onMenu,
  });

  /// The keyboard is on this class.
  final bool showsFocus;

  /// Makes its argument reachable by keyboard.
  final Widget Function(Widget child) focus;
  final ValueChanged<Offset>? onMenu;

  final CourseBlock block;
  final Color accent;
  final double width;
  final double height;
  final bool isHovered;
  final bool isSelected;
  final bool isTouch;
  final bool isForExport;
  final bool sharesCell;
  final TextScaler textScaler;
  final Set<TimetableField> visibleFields;
  final String? incompleteWarning;
  final VoidCallback onEnter;
  final VoidCallback onExit;
  final VoidCallback onTap;
  final VoidCallback onDragCancel;
  final VoidCallback? onRemove;

  /// Non-null while this block shares its cell with another section.
  final Animation<double>? clashPulse;

  /// True while this block's alternatives are being shown as ghosts.
  final bool isGhostSource;

  /// True while another class's sections are showing: it steps back, but its
  /// words stay dark enough to read.
  final bool isQuiet;

  /// Long-press, a drag or the hover chip to show the course's other sections.
  final VoidCallback? onAlternatives;

  bool _shows(TimetableField field) => visibleFields.contains(field);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final slot = block.slot;
    final accent =
        isQuiet ? scheme.onSurface.withValues(alpha: 0.75) : this.accent;

    final inset = height < 44 ? 1.5 : 2.5;
    final metrics = _CardMetrics.forHeight(height, textScaler);

    final emphasis = isSelected ? 0.10 : (isHovered ? 0.06 : 0.0);
    // Solid, so the current-time line behind stays behind.
    Color tint(Color color, double alpha) => Color.alphaBlend(
        color.withValues(alpha: alpha), theme.scaffoldBackgroundColor);
    final fill = tint(
      accent,
      isQuiet ? 0.05 : (isDark ? 0.16 : 0.10) + emphasis,
    );

    // Hover never fires for a finger, so selection shows the button too. A thin
    // lane fits only one: close while other sections show, else remove.
    final oneButton = width < 46;
    // Too small to press: a phone's tile opens its details, which has both.
    final tiny = isTouch && width < 66;
    final showsRemove = onRemove != null &&
        !isForExport &&
        !tiny &&
        (isHovered || isSelected) &&
        !(oneButton && isGhostSource);
    final showsSwap = onAlternatives != null &&
        !tiny &&
        (isHovered || isSelected) &&
        (!oneButton || isGhostSource || onRemove == null);

    final blockRadius = AppDesign.blockBorderRadius(context, height: height, width: width);
    final restBorder =
        accent.withValues(alpha: isSelected ? 0.6 : (isHovered ? 0.42 : 0.24));

    final reduceMotion =
        isForExport || MediaQuery.disableAnimationsOf(context);
    final decoration = BoxDecoration(
      color: fill,
      borderRadius: blockRadius,
      border: Border.all(
        color: isGhostSource || showsFocus ? scheme.primary : restBorder,
        width: showsFocus ? 2.4 : isSelected || isGhostSource ? 1.4 : 1.0,
      ),
    );

    Widget shell(Widget child) {
      final pulse = clashPulse;
      if (pulse == null) {
        if (isForExport || reduceMotion) {
          return Container(
            margin: EdgeInsets.all(inset),
            clipBehavior: Clip.antiAlias,
            decoration: decoration,
            child: child,
          );
        }
        return AnimatedContainer(
          duration: AppDesign.motionFast,
          curve: AppDesign.curveStandard,
          margin: EdgeInsets.all(inset),
          clipBehavior: Clip.antiAlias,
          decoration: decoration,
          child: child,
        );
      }
      // Clashing blocks breathe between their own accent and the error colour
      // so the collision is findable at a glance without a banner.
      return AnimatedBuilder(
        animation: pulse,
        builder: (context, child) {
          final t = Curves.easeInOut.transform(pulse.value);
          return Container(
            margin: EdgeInsets.all(inset),
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Color.lerp(fill, tint(scheme.error, 0.14), t),
              borderRadius: blockRadius,
              border: showsFocus
                  ? decoration.border
                  : Border.all(
                      color: Color.lerp(restBorder, scheme.error, 0.35 + 0.65 * t)!,
                      width: 1.4,
                    ),
            ),
            child: child,
          );
        },
        child: child,
      );
    }

    final buttonSize = isTouch && width >= 66 && height >= 44 ? 28.0 : 18.0;
    final actions = <Widget>[
      if (showsSwap)
        _cornerButton(
          icon: Icons.swap_horiz_rounded,
          fill: scheme.primary,
          foreground: scheme.onPrimary,
          label: 'Show other sections of ${slot.courseCode}',
          tooltip: 'Other sections',
          size: buttonSize,
          onTap: onAlternatives!,
          reduceMotion: reduceMotion,
        ),
      if (showsRemove)
        _cornerButton(
          icon: Icons.close_rounded,
          fill: scheme.error,
          foreground: scheme.onError,
          label: 'Remove ${slot.courseCode} ${slot.sectionId}',
          size: buttonSize,
          onTap: onRemove!,
          reduceMotion: reduceMotion,
        ),
    ];
    // On a card sharing its slot the code stacks ("MATH" over "F211") and the
    // buttons go along the bottom, so neither squeezes the other.
    final narrow = width < 100 && height >= 60;
    // The text makes room for the buttons rather than running underneath.
    final reserved = actions.isEmpty
        ? 0.0
        : narrow
            ? buttonSize + 2
            : actions.length * (buttonSize + 3) - 3;

    final card = shell(
      Stack(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // One accent rule per *block*, not per hour — the visible payoff
              // of merging contiguous hours.
              Container(width: 3, color: accent),
              Expanded(
                child: Padding(
                  padding: width < 36 ? const EdgeInsets.all(2) : EdgeInsets.fromLTRB(
                    metrics.padding,
                    metrics.padding * 0.7,
                    metrics.padding,
                    metrics.padding * 0.7 + (narrow ? reserved : 0),
                  ),
                  // Measured: subtracting padding missed the border and
                  // overflowed.
                  child: LayoutBuilder(
                    builder: (context, constraints) => _content(
                      context,
                      scheme,
                      metrics,
                      _ContentPlan.fit(
                        metrics,
                        // Less the second line a narrow card's code may take.
                        constraints.maxHeight -
                            (narrow ? metrics.codeLine : 0),
                        constraints.maxWidth,
                        preferCode: sharesCell && _shows(TimetableField.courseCode),
                      ),
                      // Keep the course hue while maintaining legibility on
                      // its tinted background, including hover and selection.
                      accent: readableAccent(accent, fill),
                      stackCode: narrow,
                      codeInset: narrow ? 0 : reserved,
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Its own corner, clear of the buttons and of the course code.
          if (incompleteWarning != null && !(narrow && actions.isNotEmpty))
            Positioned(
              bottom: 2,
              right: 2,
              child: Tooltip(
                message: incompleteWarning!,
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: scheme.secondary,
                ),
              ),
            ),
          if (actions.isNotEmpty)
            Positioned(
              top: narrow ? null : 2,
              bottom: narrow ? 2 : null,
              right: 2,
              // One strip, so swap and remove each keep a place.
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 3,
                children: actions,
              ),
            ),
        ],
      ),
    );

    if (isForExport) return card;

    return Semantics(
      // One element for good: when the buttons appear a new one would be made,
      // and Chrome drops the focus with the old.
      container: true,
      label:
          '${slot.courseCode} ${slot.sectionId}, ${block.timeRangeLabel}, ${slot.instructor}, ${slot.room}',
      button: true,
      child: focus(RightClick(
        onMenu: onMenu,
        child: MouseRegion(
          onEnter: (_) => onEnter(),
          onExit: (_) => onExit(),
          cursor: SystemMouseCursors.click,
          child: _draggable(
            GestureDetector(
              onTap: onTap,
              onLongPress: onAlternatives,
              child: card,
            ),
          ),
        ),
      )),
    );
  }

  Widget _draggable(Widget child) {
    final toggle = onAlternatives;
    if (toggle == null) return child;
    return SectionDrag(
      sectionKey: block.sectionKey,
      isShowing: isGhostSource,
      onShow: () => isGhostSource ? null : toggle(),
      onHide: onDragCancel,
      onClick: onTap,
      feedback: SectionTile(
        block: block,
        color: accent,
        width: width,
        height: height,
      ),
      child: child,
    );
  }

  Widget _cornerButton({
    required IconData icon,
    required Color fill,
    required Color foreground,
    required String label,
    required VoidCallback onTap,
    required bool reduceMotion,
    required double size,
    String? tooltip,
  }) {
    final button = AppTappable(
      onTap: onTap,
      borderRadius: AppDesign.pillBorderRadius,
      onColor: foreground,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
        child: Icon(icon, size: size * 0.66, color: foreground),
      ),
    );
    return _popBadge(
      reduceMotion: reduceMotion,
      child: Semantics(
        label: label,
        button: true,
        child: tooltip == null
            ? button
            : Tooltip(message: tooltip, child: button),
      ),
    );
  }

  Widget _popBadge({required bool reduceMotion, required Widget child}) {
    if (reduceMotion) return child;
    return _PopBadge(child: child);
  }

  Widget _content(
    BuildContext context,
    ColorScheme scheme,
    _CardMetrics metrics,
    _ContentPlan plan, {
    required Color accent,
    required double codeInset,
    required bool stackCode,
  }) {
    final slot = block.slot;
    // Half a phone's day: across it a code shrinks to nothing, along it, not.
    if (width < 36 && height > width) {
      return Center(
        child: RotatedBox(
          quarterTurns: 3,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              slot.courseCode,
              textScaler: TextScaler.noScaling,
              maxLines: 1,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
            ),
          ),
        ),
      );
    }
    final lines = <Widget>[];

    if (_shows(TimetableField.courseCode)) {
      // A small laptop's rows have height for the code alone, but width for the
      // room beside it.
      final beside = [
        if (!plan.showsMeta && !stackCode && width >= 104 && height >= 22) ...[
          if (_shows(TimetableField.sectionId)) slot.sectionId,
          if (_shows(TimetableField.room) && slot.room.isNotEmpty) slot.room,
        ],
      ].join(' · ');
      lines.add(
        Padding(
          padding: EdgeInsets.only(right: codeInset),
          // Shrinks to fit instead of breaking inside "MATH".
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text.rich(
              TextSpan(
                text: stackCode
                    ? slot.courseCode.replaceFirst(' ', '\n')
                    : slot.courseCode,
                children: [
                  if (beside.isNotEmpty)
                    TextSpan(
                      text: '  $beside',
                      style: TextStyle(
                        fontSize: metrics.metaSize,
                        fontWeight: FontWeight.w500,
                        color: scheme.onSurface.withValues(alpha: 0.72),
                      ),
                    ),
                ],
              ),
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: metrics.codeSize,
                fontWeight: FontWeight.w700,
                color: accent,
                height: 1.12,
              ),
            ),
          ),
        ),
      );
    }

    if (plan.showsTitle &&
        _shows(TimetableField.courseTitle) &&
        slot.courseTitle.isNotEmpty) {
      lines.add(
        Text(
          slot.courseTitle,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: metrics.metaSize,
            color: scheme.onSurface.withValues(alpha: 0.9),
            height: 1.18,
          ),
          maxLines: plan.titleMaxLines,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    final trailing = <String>[
      if (plan.showsMeta && _shows(TimetableField.sectionId)) slot.sectionId,
      // Too narrow for both, the room would only cut the section short.
      if (width >= (sharesCell ? 72 : 52) &&
          plan.showsMeta &&
          _shows(TimetableField.room) &&
          slot.room.isNotEmpty)
        slot.room,
    ];
    if (trailing.isNotEmpty) {
      lines.add(
        Text(
          trailing.join('  ·  '),
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: metrics.metaSize,
            fontWeight: FontWeight.w500,
            color: scheme.onSurface.withValues(alpha: 0.72),
            height: 1.15,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    if (plan.showsInstructor &&
        _shows(TimetableField.instructor) &&
        slot.instructor.isNotEmpty) {
      lines.add(
        Text(
          slot.instructor,
          textScaler: TextScaler.noScaling,
          style: TextStyle(
            fontSize: metrics.metaSize,
            color: scheme.onSurface.withValues(alpha: 0.6),
            height: 1.15,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      );
    }

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < lines.length; i++) ...[
          if (i > 0) SizedBox(height: metrics.gap),
          lines[i],
        ],
      ],
    );
  }
}

class _PopBadge extends StatefulWidget {
  final Widget child;
  const _PopBadge({required this.child});

  @override
  State<_PopBadge> createState() => _PopBadgeState();
}

class _PopBadgeState extends State<_PopBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 110),
  )..forward();
  late final Animation<double> _curved = CurvedAnimation(
    parent: _controller,
    curve: AppDesign.curveStandard,
  );
  late final Animation<double> _scale = Tween<double>(
    begin: 0.72,
    end: 1.0,
  ).animate(_curved);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _curved,
      child: ScaleTransition(scale: _scale, child: widget.child),
    );
  }
}

class _CardMetrics {
  const _CardMetrics({
    required this.codeSize,
    required this.metaSize,
    required this.padding,
    required this.gap,
  });

  final double codeSize;
  final double metaSize;
  final double padding;
  final double gap;

  // Matches the TextStyles in _BlockCard.
  static const double codeLineHeight = 1.12;
  static const double metaLineHeight = 1.18;

  double get codeLine => codeSize * codeLineHeight;
  double get metaLine => metaSize * metaLineHeight;

  factory _CardMetrics.forHeight(double height, TextScaler scaler) {
    if (height < 40) {
      return _CardMetrics(
        codeSize: scaler.scale(10.5),
        metaSize: scaler.scale(9.0),
        padding: 3,
        gap: 1,
      );
    }
    if (height < 96) {
      return _CardMetrics(
        codeSize: scaler.scale(12.5),
        metaSize: scaler.scale(10.0),
        padding: 5,
        gap: 2,
      );
    }
    return _CardMetrics(
      codeSize: scaler.scale(13.5),
      metaSize: scaler.scale(11.0),
      padding: 8,
      gap: 3,
    );
  }
}

/// Which lines fit on a card, added in order of usefulness while there is room.
class _ContentPlan {
  const _ContentPlan({
    required this.showsTitle,
    required this.titleMaxLines,
    required this.showsMeta,
    required this.showsInstructor,
  });

  final bool showsTitle;
  final int titleMaxLines;

  /// Section and room, joined onto one line.
  final bool showsMeta;

  final bool showsInstructor;

  static _ContentPlan fit(
    _CardMetrics metrics,
    double height,
    double width, {
    required bool preferCode,
  }) {
    // Under these a title or an instructor name is a row of ellipses, so the
    // space is better spent on fewer, readable lines.
    final narrow = width < 78;
    final veryNarrow = width < 48;

    var remaining = height - metrics.codeLine;

    // Painted lines are slightly taller than `fontSize * height`.
    const rounding = 1.0;

    bool take(double lineHeight) {
      if (remaining - metrics.gap - lineHeight < rounding) return false;
      remaining -= metrics.gap + lineHeight;
      return true;
    }

    // Overlaps and short rows can leave room for just a code and one line,
    // and the room is worth more than the title. Exports with course codes
    // hidden still need their title to identify the class.
    final oneLine =
        remaining - 2 * (metrics.gap + metrics.metaLine) < rounding;
    final showsTitle =
        !veryNarrow &&
        (!(narrow || oneLine) || !preferCode) &&
        take(metrics.metaLine);
    final showsMeta = width >= 24 && take(metrics.metaLine);
    // The instructor is offered a line before the title is allowed a second
    // one, so a long title never crowds out who is teaching.
    final showsInstructor = !narrow && take(metrics.metaLine);
    final titleMaxLines = showsTitle && !narrow && take(metrics.metaLine) ? 2 : 1;

    return _ContentPlan(
      showsTitle: showsTitle,
      titleMaxLines: titleMaxLines,
      showsMeta: showsMeta,
      showsInstructor: showsInstructor,
    );
  }
}

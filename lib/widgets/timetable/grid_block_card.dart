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
    this.isOpen,
    this.isUpNext = false,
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

  /// On a phone, whether the class is in the wide day. Null elsewhere.
  final bool? isOpen;

  /// Today's current or next class: the one solid card of the week.
  final bool isUpNext;

  bool _shows(TimetableField field) => visibleFields.contains(field);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final slot = block.slot;
    // A phone's week, and a lane too thin to lay out, keep their own content.
    final roomy = isOpen == null && width >= 62 && height >= 30;
    final accent =
        isQuiet ? scheme.onSurface.withValues(alpha: 0.75) : this.accent;

    final inset = height < 44 || isOpen != null ? 1.5 : 2.5;
    final metrics = _CardMetrics.forHeight(height, textScaler);

    final emphasis = isSelected ? 0.10 : (isHovered ? 0.06 : 0.0);
    // Solid, so the current-time line behind stays behind.
    Color tint(Color color, double alpha) => Color.alphaBlend(
        color.withValues(alpha: alpha), theme.scaffoldBackgroundColor);
    // A clash breathes between two pale colours, so it is never solid.
    final solid = isUpNext && !isQuiet && clashPulse == null;
    final fill = solid
        ? accent
        : tint(accent, isQuiet ? 0.05 : (isDark ? 0.16 : 0.10) + emphasis);

    final warning = incompleteWarning == null
        ? null
        : Tooltip(
            message: incompleteWarning!,
            child: Icon(
              Icons.warning_amber_rounded,
              size: 14,
              color: scheme.secondary,
            ),
          );

    // Hover never fires for a finger, so selection shows the button too. A thin
    // lane fits only one: close while other sections show, else remove.
    final oneButton = width < 46;
    // Too small to press: a phone's tile opens its details, which has both.
    final tiny = isTouch && (width < 66 || isOpen != null);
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
        // A phone has no hover to ease, and redraws the week to open a day.
        if (isForExport || reduceMotion || isOpen != null) {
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
    final narrow = roomy || width < 100 && height >= 60;
    // The text makes room for the buttons rather than running underneath.
    final reserved = actions.isEmpty
        ? 0.0
        : narrow
            ? buttonSize + 2
            : actions.length * (buttonSize + 3) - 3;

    final kind = slot.sectionId.isEmpty ? '' : slot.sectionId[0];
    final card = shell(
      Stack(
        children: [
          if (kind == 'P' || kind == 'T')
            Positioned.fill(
              child: CustomPaint(
                painter: _KindPattern(kind == 'T', solid ? scheme.surface : scheme.onSurface),
              ),
            ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // One accent rule per *block*, not per hour — the visible payoff
              // of merging contiguous hours.
              if (isOpen == null && !roomy) Container(width: 3, color: accent),
              Expanded(
                child: isOpen != null && !sharesCell && height >= 40
                    ? _phoneContent(scheme, solid ? scheme.surface : null,
                        readableAccent(accent, fill))
                    : roomy
                    ? _roomyContent(
                        metrics: metrics,
                        accent: solid ? scheme.surface : readableAccent(accent, fill),
                        ink: solid ? scheme.surface : scheme.onSurface,
                        buttons:
                            actions.length * (buttonSize + 3) +
                            (warning == null ? 0 : 17),
                      )
                    : Padding(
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
                      accent: solid ? scheme.surface : readableAccent(accent, fill),
                      ink: solid ? scheme.surface : scheme.onSurface,
                      stackCode: narrow,
                      codeInset: narrow ? 0 : reserved,
                    ),
                  ),
                ),
              ),
            ],
          ),
          // Its own corner. The buttons come up beside it: under the mouse, a
          // press on the warning removed the class.
          if (warning != null && (!narrow || actions.isEmpty))
            Positioned(bottom: 2, right: 2, child: warning),
          if (actions.isNotEmpty)
            Positioned(
              top: narrow ? null : 2,
              bottom: narrow ? 2 : null,
              right: 2,
              // One strip, so swap and remove each keep a place.
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 3,
                children: [
                  ...actions,
                  if (warning != null && narrow && width >= 46) warning,
                ],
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

  /// Everything in the same place on every card: the course at the top, the
  /// room at the bottom, who teaches it above the room. Short cards put the
  /// teacher beside the room and drop the name before either.
  Widget _roomyContent({
    required _CardMetrics metrics,
    required Color accent,
    required Color ink,
    required double buttons,
  }) {
    final slot = block.slot;
    final title = _shows(TimetableField.courseTitle)
        ? Course.usableTitle(slot.courseCode, slot.courseTitle) ?? ''
        : '';
    final code = _shows(TimetableField.courseCode) ? slot.courseCode : '';
    final teacher = _shows(TimetableField.instructor) ? slot.instructor.trim() : '';
    final room = _shows(TimetableField.room) ? slot.room.trim() : '';
    // "Lab P1" and "Tutorial T1" where there is room for the word.
    final section = !_shows(TimetableField.sectionId)
        ? ''
        : width >= 150 && !slot.sectionId.startsWith('L')
        ? sectionLabel(slot.sectionId)
        : slot.sectionId;

    TextStyle style(double size, FontWeight weight, [double alpha = 1, Color? color]) => TextStyle(
      fontSize: size,
      height: 1.18,
      fontWeight: weight,
      color: (color ?? ink).withValues(alpha: alpha),
    );
    final pad = metrics.padding.clamp(4.0, 9.0);
    Widget text(String words, TextStyle look, {int most = 1}) => Text(
      words,
      textScaler: TextScaler.noScaling,
      maxLines: most,
      overflow: TextOverflow.ellipsis,
      // Small enough for its longest word: a name broken inside is hard to read.
      style: most == 1 ? look : look.copyWith(fontSize: look.fontSize! * _wordFit(words, look, width - 8 - pad * 2)),
    );
    Widget fitted(String words, TextStyle look) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: text(words, look),
    );
    Widget spread(Widget left, String right, TextStyle look) => Row(
      children: [
        Expanded(child: left),
        if (right.isNotEmpty) ...[const SizedBox(width: 4), text(right, look)],
      ],
    );

    final small = style(metrics.metaSize, FontWeight.w500, .74);
    final strong = style(metrics.codeSize, FontWeight.w700);
    // Painted lines are slightly taller than the font's own height.
    final line = metrics.metaLine + 1, head = metrics.codeSize * 1.18 + 1;
    // Less borders, margins and padding.
    var left = height - 9 - pad * 1.5 - head * 2;
    // No height for a second line: the room joins the first.
    final single = left < 0;
    bool take() {
      if (left < line) return false;
      left -= line;
      return true;
    }

    // Who teaches it comes before a name its code already stands for.
    final teaches = teacher.isNotEmpty && take();
    var names = title.isNotEmpty && take() ? 1 : 0;
    var teachers = 1;
    // What is left goes to whichever is still cut short, a line at a time.
    final wraps = width < 190 && title.contains(' ');
    if (teaches && take()) teachers++;
    if (names > 0 && wraps && take()) names++;
    if (teaches && width < 150 && take()) teachers++;
    if (names > 0 && wraps && width < 150 && take()) names++;
    // No line of its own: beside the room instead.
    final beside = teacher.isNotEmpty && !teaches && width >= 110;

    final naming = style(metrics.metaSize, FontWeight.w600, .95);
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: pad, vertical: pad * .75),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          spread(
            fitted(code.isEmpty ? title : code, strong.copyWith(color: accent)),
            single
                ? [if (width >= 120) section, room].where((s) => s.isNotEmpty).join(' · ')
                : width < 74
                ? ''
                : section,
            small,
          ),
          // One long word is made smaller rather than broken in two.
          if (names > 0)
            title.contains(' ') ? text(title, naming, most: names) : fitted(title, naming),
          const Spacer(),
          if (teaches) text(teacher, small, most: teachers),
          if (!single)
            Padding(
              padding: EdgeInsets.only(right: buttons),
              child: beside
                  ? Text.rich(
                      TextSpan(children: [
                        TextSpan(text: room, style: strong),
                        TextSpan(text: '  $teacher', style: small),
                      ]),
                      textScaler: TextScaler.noScaling,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : fitted(room.isEmpty ? section : room, strong),
            ),
        ],
      ),
    );
  }

  /// How much smaller [words] must be for the longest to fit in [room], at most
  /// a quarter.
  static double _wordFit(String words, TextStyle look, double room) {
    final longest = words.split(' ').reduce((a, b) => a.length >= b.length ? a : b);
    final painter = TextPainter(
      text: TextSpan(text: longest, style: look),
      textDirection: TextDirection.ltr,
    )..layout();
    final fit = (room / (painter.width + 1)).clamp(.75, 1.0);
    painter.dispose();
    return fit;
  }

  /// A phone's card. Closed, the code over the room; open, the room is largest
  /// and the course has its name. Lines are added while there is height.
  Widget _phoneContent(ColorScheme scheme, Color? ink, Color accent) {
    final slot = block.slot;
    final open = isOpen!;
    final room = roomOf(slot.room);
    final text = ink ?? scheme.onSurface;
    // A long day on a short screen: smaller words, so the room still fits.
    final tight = (open && width < 90) ||
        height < (open ? 74 : 56) * textScaler.scale(1);
    final edge = height >= 64 ? 4.0 : 1.0;
    var left = height - 3 - 2 - edge * 2; // margins, border and padding
    final top = <Widget>[], foot = <Widget>[];

    // Asked for in order of use; [low] ones go above what is already at the foot.
    void add(String words, double size, FontWeight weight, Color color,
        {int most = 1, bool shrinks = true, bool low = false}) {
      final font = textScaler.scale(tight ? size * .9 : size);
      // Painted lines are slightly taller than the font's own height.
      final each = (font * (tight ? 1.08 : 1.18)).ceilToDouble();
      final fits = (left / each).floor().clamp(0, most);
      if (words.isEmpty || fits == 0) return;
      final line = Text(
        words,
        textScaler: TextScaler.noScaling,
        maxLines: fits,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: font, height: tight ? 1.05 : 1.16, fontWeight: weight, color: color),
      );
      left -= each * (shrinks ? 1 : _linesOf(line, fits));
      // Held to the height counted: fonts round up by different amounts.
      final held = ConstrainedBox(
        constraints: BoxConstraints(maxHeight: each * fits),
        child: shrinks
            ? FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: line)
            : line,
      );
      low ? foot.insert(0, held) : top.add(held);
    }

    if (open) {
      final name = '${slot.courseCode} ${slot.sectionId}';
      // Too short for three lines: the room moves up, so the teacher still fits.
      if (left < textScaler.scale(40) && slot.instructor.isNotEmpty) {
        add([width < 90 ? slot.courseCode : name, if (room.isNotEmpty) room].join(' · '), 12.5, FontWeight.w700, ink ?? accent);
      } else {
        add(name, 12, FontWeight.w700, ink ?? accent);
        add(room, 16, FontWeight.w700, text, low: true);
      }
      // Who teaches it before its title, which the code already stands for.
      add(slot.instructor, 11, FontWeight.w500, text, most: block.span > 1 ? 4 : 2, shrinks: false, low: true);
      if (slot.courseTitle != slot.courseCode) {
        add(slot.courseTitle, 11, FontWeight.w400, text, most: width < 90 ? 1 : 3, shrinks: false);
      }
    } else {
      final [department, ...number] = slot.courseCode.split(' ');
      add(department, number.isEmpty ? 12 : 10.5, FontWeight.w600, ink ?? accent);
      add(number.join(' '), 12, FontWeight.w700, ink ?? accent);
      add(room, 11, FontWeight.w600, text, low: true);
      if (!tight) add(slot.sectionId, 11, FontWeight.w500, text);
    }
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: open ? 7 : 3, vertical: edge),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: top),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: foot),
        ],
      ),
    );
  }

  /// How many lines [line] takes in an open day's card.
  int _linesOf(Text line, int most) {
    final painter = TextPainter(
      text: TextSpan(text: line.data, style: line.style),
      textDirection: TextDirection.ltr,
      maxLines: most,
    )..layout(maxWidth: max(0, width - 3 - 2 - 14));
    final lines = painter.computeLineMetrics().length;
    painter.dispose();
    return lines;
  }

  Widget _content(
    BuildContext context,
    ColorScheme scheme,
    _CardMetrics metrics,
    _ContentPlan plan, {
    required Color accent,
    required Color ink,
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
                        color: ink.withValues(alpha: 0.72),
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
            color: ink.withValues(alpha: 0.9),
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
            color: ink.withValues(alpha: 0.72),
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
            color: ink.withValues(alpha: 0.6),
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

/// What kind of class it is, without colour: a lab is striped, a tutorial
/// dotted, a lecture plain.
class _KindPattern extends CustomPainter {
  const _KindPattern(this.dots, this.ink);
  final bool dots;
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (dots) {
      final paint = Paint()
        ..color = ink.withValues(alpha: .11)
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawPoints(PointMode.points, [
        for (var (y, row) = (4.0, 0); y < size.height; y += 8, row++)
          for (var x = row.isEven ? 4.0 : 9.0; x < size.width; x += 10) Offset(x, y),
      ], paint);
      return;
    }
    final paint = Paint()
      ..color = ink.withValues(alpha: .045)
      ..strokeWidth = 3;
    for (var x = -size.height; x < size.width; x += 11) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_KindPattern old) => old.dots != dots || old.ink != ink;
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

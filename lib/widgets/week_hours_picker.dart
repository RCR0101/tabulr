import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/course.dart';
import '../services/core/week_options.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'common/app_tappable.dart';

/// A week of hours, each open or closed. A mouse held down paints a block of
/// them; a finger taps one, as dragging scrolls the page. Either can press a day
/// or an hour's name for the whole line.
class WeekHoursPicker extends StatefulWidget {
  const WeekHoursPicker({
    super.key,
    required this.closed,
    required this.onChanged,
    this.busy = const {},
    this.hours = 12,
    this.touch = false,
  });

  final Set<(DayOfWeek, int)> closed;
  final ValueChanged<Set<(DayOfWeek, int)>> onChanged;

  /// Hours with a class on the timetable already, in its colour.
  final Map<(DayOfWeek, int), Color> busy;
  final int hours;

  /// Tall enough for a finger.
  final bool touch;

  @override
  State<WeekHoursPicker> createState() => _WeekHoursPickerState();
}

class _WeekHoursPickerState extends State<WeekHoursPicker> {
  static const _days = DayOfWeek.values;

  /// Where the mouse went down, and the hours as they would be if let go now.
  (int, int)? _from;
  Set<(DayOfWeek, int)>? _draft;

  Set<(DayOfWeek, int)> get _closed => _draft ?? widget.closed;

  (int, int) _cellAt(Offset at, Size size) => (
    (at.dx / size.width * _days.length).floor().clamp(0, _days.length - 1),
    (at.dy / size.height * widget.hours).floor().clamp(0, widget.hours - 1),
  );

  /// Every hour between where it went down and [to] becomes what the first did.
  void _paint((int, int) to) {
    final from = _from!;
    final opens = widget.closed.contains((_days[from.$1], from.$2 + 1));
    final block = {
      for (var d = min(from.$1, to.$1); d <= max(from.$1, to.$1); d++)
        for (var h = min(from.$2, to.$2); h <= max(from.$2, to.$2); h++)
          (_days[d], h + 1),
    };
    final next = opens ? widget.closed.difference(block) : widget.closed.union(block);
    if (_draft?.length != next.length || !next.containsAll(_draft!)) {
      setState(() => _draft = next);
    }
  }

  void _release() {
    final draft = _draft;
    setState(() => _from = _draft = null);
    if (draft != null) widget.onChanged(draft);
  }

  void _toggle(Iterable<(DayOfWeek, int)> slots) {
    final line = slots.toSet();
    widget.onChanged(
      line.any(widget.closed.contains)
          ? widget.closed.difference(line)
          : widget.closed.union(line),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final scaler = MediaQuery.textScalerOf(context);
    final lead = scaler.scale(46);
    final row = max(widget.touch ? 32.0 : 21.0, scaler.scale(18));
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    Widget name(String text, String label, Iterable<(DayOfWeek, int)> slots, Alignment at) =>
        Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          onTap: () => _toggle(slots),
          child: AppTappable(
            borderRadius: AppDesign.innerBorderRadius(context),
            behavior: HitTestBehavior.opaque,
            onTap: () => _toggle(slots),
            child: Container(
              alignment: at,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(text, maxLines: 1, softWrap: false, style: quiet),
              ),
            ),
          ),
        );

    final cells = Column(
      children: [
        for (var h = 1; h <= widget.hours; h++)
          Expanded(
            child: Row(
              children: [
                for (final day in _days)
                  Expanded(
                    child: Semantics(
                      button: true,
                      checked: !_closed.contains((day, h)),
                      label: '${getDayName(day)} ${WeekShape.clock(h)}',
                      onTap: () => _toggle([(day, h)]),
                      child: Container(
                        margin: const EdgeInsets.all(1.5),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _closed.contains((day, h))
                              ? scheme.onSurface.withValues(alpha: .07)
                              : scheme.primary.withValues(alpha: .55),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: switch (widget.busy[(day, h)]) {
                          final colour? => FractionallySizedBox(
                            widthFactor: .6,
                            heightFactor: .36,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: colour,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: scheme.surface),
                              ),
                            ),
                          ),
                          null => null,
                        },
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );

    return Column(
      children: [
        SizedBox(
          height: max(widget.touch ? 32 : 22, scaler.scale(18)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: lead),
              for (final day in _days)
                Expanded(
                  child: name(
                    getDayName(day, abbreviated: true),
                    'All ${getDayName(day)}',
                    [for (var h = 1; h <= 12; h++) (day, h)],
                    Alignment.center,
                  ),
                ),
            ],
          ),
        ),
        SizedBox(
          height: row * widget.hours,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: lead,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var h = 1; h <= widget.hours; h++)
                      Expanded(
                        child: name(
                          WeekShape.clock(h),
                          'Every ${WeekShape.clock(h)}',
                          [for (final day in _days) (day, h)],
                          Alignment.centerRight,
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Listener(
                      onPointerDown: (e) {
                        if (e.kind != PointerDeviceKind.mouse || e.buttons != kPrimaryButton) return;
                        _from = _cellAt(e.localPosition, box.biggest);
                        _paint(_from!);
                      },
                      onPointerMove: (e) {
                        if (_from != null) _paint(_cellAt(e.localPosition, box.biggest));
                      },
                      onPointerUp: (_) => _from == null ? null : _release(),
                      onPointerCancel: (_) => setState(() => _from = _draft = null),
                      child: RawGestureDetector(
                        // Lists scroll under a dragged mouse, this one included.
                        gestures: {
                          EagerGestureRecognizer:
                              GestureRecognizerFactoryWithHandlers<
                                EagerGestureRecognizer
                              >(
                                () => EagerGestureRecognizer(
                                  supportedDevices: const {
                                    PointerDeviceKind.mouse,
                                  },
                                ),
                                (_) {},
                              ),
                        },
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (e) {
                            if (e.kind == PointerDeviceKind.mouse) return;
                            final (d, h) = _cellAt(e.localPosition, box.biggest);
                            _toggle([(_days[d], h + 1)]);
                          },
                          child: cells,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

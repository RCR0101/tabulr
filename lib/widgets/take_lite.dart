import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/week_options.dart';
import '../services/data/campus_service.dart';
import '../services/data/user_settings_service.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import 'common/app_dialog.dart';
import 'common/tabulr_mark.dart';
import 'timetable/course_palette.dart';
import 'week_print.dart';

part 'take_lite_painter.dart';
part 'take_lite_campus.dart';
part 'take_lite_landscapes.dart';
part 'take_lite_pair.dart';
part 'take_lite_minute.dart';
part 'take_lite_pilani.dart';
part 'take_lite_goa.dart';
part 'take_lite_hyderabad.dart';

/// A gap in the *drawing* only. There is deliberately no Section or editor link.
typedef LiteBreak = ({DayOfWeek day, int start, int length});

class TakeLite extends StatefulWidget {
  const TakeLite._(this.sections, this.planName, this.campus);
  final Campus campus;

  final List<SelectedSection> sections;
  final String? planName;

  static Timetable? savedWeek(List<Timetable> plans) {
    if (plans.isEmpty) return null;
    final preferred = UserSettingsService().defaultTimetableId;
    Timetable? latest;
    for (final plan in plans) {
      if (plan.campus != CampusService.currentCampus) continue;
      if (plan.id == preferred) return plan;
      if (latest == null || plan.updatedAt.isAfter(latest.updatedAt)) {
        latest = plan;
      }
    }
    return latest;
  }

  static Future<void> show(BuildContext context, Timetable? plan) {
    final campus = CampusService.currentCampus;
    final snapshot = List<SelectedSection>.unmodifiable(
      plan?.selectedSections ?? const [],
    );
    final duration =
        MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 280);
    return Navigator.of(context, rootNavigator: true).push<void>(
      PageRouteBuilder<void>(
        fullscreenDialog: true,
        transitionDuration: duration,
        reverseTransitionDuration: duration == Duration.zero
            ? Duration.zero : const Duration(milliseconds: 760),
        pageBuilder: (_, __, ___) => TakeLite._(snapshot, plan?.name, campus),
        transitionsBuilder: (_, fade, _, child) => FadeTransition(
          opacity: fade.drive(CurveTween(curve: Curves.easeInOut)),
          child: child,
        ),
      ),
    );
  }

  /// Find a weekday break, keeping Saturday visible in the miniature week. Prefer Friday on a tie.
  @visibleForTesting
  static LiteBreak? longestBreak(WeekShape week, int rows) {
    LiteBreak? best;
    for (final day in DayOfWeek.values) {
      if (day == DayOfWeek.S) continue;
      var run = 0;
      for (int h = ScheduleConstants.firstHour; h <= rows; h++) {
        if (week.hours[day]!.contains(h)) {
          run = 0;
          continue;
        }
        run++;
        if (best == null ||
            run > best.length ||
            (run == best.length && day == DayOfWeek.F && best.day != day)) {
          best = (day: day, start: h - run + 1, length: run);
        }
      }
    }
    return best;
  }

  @override
  State<TakeLite> createState() => _TakeLiteState();
}

class _TakeLiteState extends State<TakeLite>
    with TickerProviderStateMixin {
  _LitePlace get place => widget.campus.place;
  final _seconds = ValueNotifier(0);
  bool _cinema = false;
  late final _minute = AnimationController(
    vsync: this,
    duration: const Duration(minutes: 1),
    animationBehavior: AnimationBehavior.preserve,
  );
  bool _onLawn = false;
  late final _camera = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
    reverseDuration: const Duration(milliseconds: 1050),
  )..addStatusListener((status) {
    if (status == AnimationStatus.dismissed && !_onLawn) _minute.reset();
  });
  late final _focus = _camera.drive(CurveTween(curve: Curves.easeInOutCubic));

  void _lawn(bool start) {
    if (_closing) return;
    _scroll.jumpTo(0);
    _motion.value = 1;
    setState(() { _onLawn = start; _cinema = false; });
    if (start) {
      _minute.forward(from: 0);
    } else {
      _minute.stop();
    }
    if (_still!) {
      _camera.value = start ? 1 : 0;
    } else if (start) {
      _camera.forward();
    } else {
      _camera.reverse();
    }
  }

  late final _motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6200),
  );
  late final _week = WeekShape.of(widget.sections.map((s) => s.section));
  late final _rows = WeekPrint.rowsFor(widget.sections.map((s) => s.section));
  late final _gap = TakeLite.longestBreak(_week, _rows);
  late final _unknown = widget.sections.any((s) => s.section.isUnscheduled);
  bool? _still;
  bool _closing = false;
  final _scenery = _SceneryCache();
  final _scroll = ScrollController();
  final _finished = ValueNotifier(false);

  @override
  void initState() {
    super.initState();
    _minute.addListener(() {
      _seconds.value = (_minute.value * 60).floor();
      if (_cinema && _seconds.value >= 60) setState(() => _cinema = false);
    });
    _motion.addStatusListener((status) {
      _finished.value = status == AnimationStatus.completed;
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (_still == still) return;
    _still = still;
    if (still) {
      _camera.value = _onLawn ? 1 : 0;
      _motion.value = 1;
    } else {
      _motion.forward();
    }
  }

  @override
  void dispose() {
    _camera.dispose();
    _minute.dispose();
    _seconds.dispose();
    _motion.dispose();
    _finished.dispose();
    _scroll.dispose();
    _scenery.dispose();
    super.dispose();
  }

  void _bunk() {
    if (_closing) return;
    _closing = true;
    // Leave the night sky in place while the course fades into the route
    // underneath. Rewinding the entire intro here made the exit feel rushed.
    AppDialog.closeIfOpen(context);
  }

  String get _message {
    if (widget.sections.isEmpty) return 'An empty week? You’re a natural.';
    if (_gap == null) return 'No room left. Class postponed indefinitely.';
    if (_week.earlyDays.length >= 5) {
      return 'Even the timetable generator thinks you need a break.';
    }
    if (_unknown) return 'Some class times are missing. Daydream responsibly.';
    if (_week.freeDays.contains(DayOfWeek.F)) {
      return 'A free Friday? Congratulations. You’ve already mastered this course.';
    }
    return 'Your longest break finally has a syllabus.';
  }

  String get _when {
    final gap = _gap;
    if (gap == null) return 'After hours';
    String time(int slot) {
      final h = slot + 7;
      return '${(h - 1) % 12 + 1} ${h < 12 ? "AM" : "PM"}';
    }

    return '${getDayName(gap.day)} · ${time(gap.start)} – ${time(gap.start + gap.length)}';
  }

  Animation<double> _during(double start, double end) => _motion.drive(
    CurveTween(curve: Interval(start, end, curve: Curves.easeOutCubic)),
  );

  Widget _reveal(double start, Widget child) {
    final progress = _during(start, start + .19);
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, .15),
          end: Offset.zero,
        ).animate(progress),
        child: child,
      ),
    );
  }

  Widget _weekView(BuildContext context, double width) {
    final palette = CoursePalette.forSections(context, widget.sections);
    final tiles = WeekPrint.tilesOf(
      widget.sections,
      colorOf: (s) => palette.colorFor(s.courseCode),
      clash: Theme.of(context).colorScheme.error,
    );
    final name = widget.planName;
    return Semantics(
      image: true,
      label:
          'Imaginary class. $_when. ${name ?? ""} Your timetable is unchanged.',
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: width,
            height: width * 192 / 316,
            child: RepaintBoundary(
              child: FittedBox(
                child: SizedBox(
                  width: 316,
                  height: 192,
                  child: CustomPaint(
                    painter: _LitePainter(
                      place: place,
                      animation: _motion,
                      tiles: tiles,
                      rows: _rows,
                      gap: _gap,
                    ),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(23, 11, 23, 0),
                        child: FadeTransition(
                          opacity: _during(.25, .48),
                          child: Row(
                            children: [
                              for (final day in DayOfWeek.values)
                                Expanded(
                                  child: Text(
                                    getDayName(day, abbreviated: true),
                                    textAlign: TextAlign.center,
                                    textScaler: TextScaler.noScaling,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11,
                                      color:
                                          day == _gap?.day
                                              ? _LitePainter._gold
                                              : const Color(0xffc9d5ff),
                                    ),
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
            ),
          ),
          _reveal(
            .57,
            Column(
              children: [
                Text(
                  _when,
                  textAlign: TextAlign.center,
                  style: AppDesign.tabular(
                    TextStyle(
                      color: place.accent,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
                if (name != null && name.trim().isNotEmpty)
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xffccdaff),
                      fontSize: 14,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _course(bool wide) {
    final align = wide ? TextAlign.left : TextAlign.center;
    const soft = Color(0xffd5dfff);
    // Both entry actions keep the scene's silhouette across app themes.
    const actionShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(16)),
    );
    const actionPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 14);
    const actionSize = Size(0, 52);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment:
          wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        _reveal(
          .38,
          Wrap(
            alignment: wide ? WrapAlignment.start : WrapAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Text(
                'LITE F000',
                style: TextStyle(
                  color: place.accent,
                  letterSpacing: 1.5,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              const Text(
                '0 units · Attendance optional',
                style: TextStyle(color: soft, fontSize: 14),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _reveal(
          .47,
          Text(
            'Advanced Doing Nothing',
            textAlign: align,
            style: TextStyle(
              fontFamily: 'SpaceGrotesk',
              fontWeight: FontWeight.w700,
              fontSize: wide ? 56 : 37,
              letterSpacing: wide ? -2.6 : -1.5,
              height: 1.02,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 14),
        _reveal(
          .58,
          Text(
            _message,
            textAlign: align,
            style: TextStyle(
              color: soft,
              height: 1.35,
              fontSize: wide ? 18 : 16,
            ),
          ),
        ),
        const SizedBox(height: 20),
        _reveal(
          .66,
          ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 248 * MediaQuery.textScalerOf(context).scale(1),
            ),
            child: Table(
              columnWidths: const {0: IntrinsicColumnWidth()},
              children: [
                for (final (label, value) in [
                  ('Instructor', 'Yourself'),
                  ('Prerequisite', 'Surviving midsems'),
                ])
                  TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(right: 16, bottom: 5),
                        child: Text(
                          label,
                          style: const TextStyle(color: soft, fontSize: 14),
                        ),
                      ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          value,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        _reveal(
          .78,
          ValueListenableBuilder<bool>(
            valueListenable: _finished,
            builder:
                (_, done, child) => ExcludeFocus(
                  excluding: !done,
                  child: IgnorePointer(ignoring: !done, child: child),
                ),
            child: SizedBox(
              width: 258,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    foregroundColor: const Color(0xff101940),
                    backgroundColor: place.accent,
                    minimumSize: actionSize,
                    padding: actionPadding,
                    textStyle: const TextStyle(fontFamily: 'Inter',
                        fontWeight: FontWeight.w700, fontSize: 16),
                    shape: actionShape,
                  ),
                  onPressed: _bunk,
                  icon: const Icon(Icons.bedtime_outlined, size: 20),
                  label: const Text('Bunk this class', textAlign: TextAlign.center),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: const Color(0xaa101937),
                    side: BorderSide(color: place.accent.withAlpha(172)),
                    minimumSize: actionSize,
                    padding: actionPadding,
                    textStyle: const TextStyle(fontFamily: 'Inter',
                        fontWeight: FontWeight.w600, fontSize: 15),
                    shape: actionShape,
                  ),
                  icon: Icon(place.icon, color: place.accent, size: 20),
                  onPressed: () => _lawn(true),
                  label: Text(place.invite, textAlign: TextAlign.center),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _controls() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
    child: Row(
      children: [
        const Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            heightFactor: 1,
            child: TabulrWordmark(height: 29),
          ),
        ),
        if (_onLawn)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: const Color(0xcc111932),
              side: BorderSide(color: place.accent.withAlpha(130)),
              minimumSize: const Size(0, 42),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            icon: Icon(Icons.arrow_back_rounded, size: 18, color: place.accent),
            label: const Text('Back to class'),
            onPressed: () => _lawn(false),
          ),
        if (_still == false && !_onLawn)
          ValueListenableBuilder<bool>(
            valueListenable: _finished,
            builder: (_, done, __) {
              return IconButton(
                tooltip: done ? 'Replay animation' : 'Skip animation',
                onPressed: () {
                  if (_closing) return;
                  if (done) {
                    _scroll.jumpTo(0);
                    _motion.forward(from: 0);
                  } else {
                    _motion.value = 1;
                  }
                },
                icon: Icon(
                  done ? Icons.replay_rounded : Icons.skip_next_rounded,
                ),
              );
            },
          ),
        IconButton(
          tooltip: 'Close',
          onPressed: () => AppDialog.closeIfOpen(context),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );

  // Fade the outgoing scene down before changing its layout. Keeping both
  // layouts in a Stack would let the taller one push the horizon off screen.
  Widget _scene(Widget course, bool horizontal) {
    final minute = _LiteMinute(_minute, _seconds, _still!, () => _lawn(true), place, horizontal);
    return AnimatedBuilder(
      animation: _camera,
      builder: (_, _) {
        final t = _camera.value;
        final near = t >= .24;
        final opacity = near
            ? const Interval(.24, .54, curve: Curves.easeOut).transform(t)
            : 1 - const Interval(0, .24, curve: Curves.easeInOut).transform(t);
        final inactive = near != _onLawn || opacity < .5;
        return IgnorePointer(
          ignoring: inactive,
          child: ExcludeFocus(
            excluding: inactive,
            child: Opacity(opacity: opacity, child: near ? minute : course),
          ),
        );
      },
    );
  }

  Widget _stage(BuildContext context, BoxConstraints bounds) {
    final wide = bounds.maxWidth >= 850;
    final w = math.min(1320.0, bounds.maxWidth - 40);
    final bottom = 161 * _CampusNight.scaleOf(bounds.biggest);
    final top = MediaQuery.paddingOf(context).top + 72;
    final horizontal = w >= 515 * MediaQuery.textScalerOf(context).scale(1);
    final framing = _CampusNight.framing(bounds.biggest, widget.campus, top, horizontal);
    final route = ModalRoute.of(context)!.animation!;
    final leave = route.drive(CurveTween(curve: const Interval(.42, 1, curve: Curves.easeInOut)));
    final opening = _during(.13, .43);
    final week = SlideTransition(
      position: Tween(
        begin: wide ? const Offset(.41, .04) : const Offset(0, .44),
        end: Offset.zero,
      ).animate(opening),
      child: _weekView(context, wide ? w * .55 : math.min((bounds.maxHeight - 510).clamp(254.0, 460.0), w)),
    );
    final content =
        wide
            ? Row(
              children: [
                Expanded(flex: 55, child: week),
                SizedBox(width: w * .04),
                Expanded(flex: 41, child: _course(true)),
              ],
            )
            : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                week,
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: _course(false),
                ),
              ],
            );
    // Keep the skyline below the credits even with large text or a short screen.
    return SingleChildScrollView(
      controller: _scroll,
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: bounds.maxHeight),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: Semantics(
                image: true,
                label: '${place.landmark} at dusk. A couple sits close together. '
                    'She wears an olive green dress and rests her head on his shoulder. '
                    'A butterfly clip holds back her long hair. '
                    'An open book lies beside her and a phone beside him.',
                child: RepaintBoundary(
                  child: CustomPaint(painter: _CampusNight(
                      _motion, _minute, _focus, framing.zoom, framing.foreground, _still!, widget.campus, _scenery)),
                ),
              ),
            ),
            SafeArea(
              top: false,
              bottom: false,
              child: AnimatedBuilder(
                animation: _focus,
                builder: (_, child) => Padding(
                  padding: EdgeInsets.only(top: top, bottom: ui.lerpDouble(bottom, framing.height, _focus.value)!),
                  child: child,
                ),
                child: Center(child: SizedBox(
                  width: w,
                  child: FadeTransition(
                    opacity: leave,
                    child: SlideTransition(
                      position: Tween(begin: const Offset(0, -.045), end: Offset.zero).animate(leave),
                      child: IgnorePointer(ignoring: _cinema, child: AnimatedOpacity(
                        opacity: _cinema ? 0 : 1,
                        duration: Duration(milliseconds: _still! ? 0 : 320),
                        child: _scene(content, horizontal),
                      )),
                    ),
                  ),
                )),
              ),
            ),
            if (_onLawn)
              Positioned(bottom: 0, left: 0, right: 0, child: ValueListenableBuilder<int>(
                valueListenable: _seconds,
                builder: (_, seconds, _) => seconds >= 60 ? const SizedBox.shrink() :
                  SizedBox(height: framing.height, width: double.infinity, child: Semantics(
                    label: _cinema ? 'Show breathing timer' : 'Hide breathing timer',
                    button: true,
                    child: GestureDetector(
                      key: const ValueKey('cinema-toggle'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _cinema = !_cinema),
                    ),
                  )),
              )),
            if (!_onLawn)
              Positioned.fill(child: LayoutBuilder(builder: (_, size) {
                final scale = _CampusNight.scaleOf(size.biggest);
                return Stack(alignment: Alignment.bottomCenter, children: [
                  Positioned(
                    // A tall, scrollable stage can be scaled differently
                    // from the viewport. Keep the whole shortcut below the
                    // minute button, inside the space reserved for scenery.
                    bottom: (place.hitHeight * scale - 40).clamp(0.0, bottom - 80),
                    width: 68, height: 80,
                    child: IconButton(
                      onPressed: () => _lawn(true),
                      tooltip: 'Start a study break at the ${place.landmark}',
                      icon: const SizedBox.shrink(),
                    ),
                  ),
                ]);
              })),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape):
            () => AppDialog.closeIfOpen(context),
      },
      child: Focus(
        autofocus: true,
        child: Theme(
          data: theme.copyWith(
            colorScheme: theme.colorScheme.copyWith(
              brightness: Brightness.dark,
              onSurface: Colors.white,
            ),
            iconButtonTheme: const IconButtonThemeData(
              style: ButtonStyle(
                foregroundColor: WidgetStatePropertyAll(Colors.white),
                minimumSize: WidgetStatePropertyAll(Size.square(48)),
              ),
            ),
          ),
          child: Material(
            color: const Color(0xff0b1030),
            child: Stack(
              fit: StackFit.expand,
              children: [
                LayoutBuilder(builder: _stage),
                Align(
                  alignment: Alignment.topCenter,
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xff080e28),
                          Color(0xee080e28),
                          Color(0x00080e28),
                        ],
                        stops: [0, .72, 1],
                      ),
                    ),
                    child: SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: FadeTransition(opacity: ModalRoute.of(context)!.animation!
                            .drive(CurveTween(curve: const Interval(.65, 1))), child: _controls()),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

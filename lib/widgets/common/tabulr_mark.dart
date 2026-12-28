import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';

/// The logo's own tiles, without the calendar around them.
class TabulrMark extends StatelessWidget {
  const TabulrMark({super.key, this.height = 32});

  final double height;

  // Also the starting positions for the Take Lite animation.
  static const rows = [(2, 4), (0, 4), (0, 4), (0, 3)];

  static Color tileColor(int x, int y, {required bool dark}) {
    final t = ((x + (3 - y) * 0.5) / 5).clamp(0.0, 1.0);
    final color =
        Color.lerp(const Color(0xFF236792), const Color(0xFF1F2CF1), t)!;
    return dark ? Color.lerp(color, Colors.white, 0.35)! : color;
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tabulr logo',
    image: true,
    child: CustomPaint(
      size: Size(height * 116 / 92, height),
      painter: _MarkPainter(
        dark: Theme.of(context).brightness == Brightness.dark,
      ),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter({required this.dark});

  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    // Tiles of 20 with gaps of 4, on a mark of 116 by 92.
    canvas.scale(size.height / 92);
    for (final (y, (from, to)) in TabulrMark.rows.indexed) {
      for (var x = from; x <= to; x++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x * 24, y * 24, 20, 20),
            const Radius.circular(6),
          ),
          // The logo's deep blue sinks into a dark page.
          Paint()..color = TabulrMark.tileColor(x, y, dark: dark),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.dark != dark;
}

/// The mark with the name beside it.
class TabulrWordmark extends StatelessWidget {
  const TabulrWordmark({super.key, this.height = 32});

  final double height;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Tabulr',
    excludeSemantics: true,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TabulrMark(height: height * 0.8),
          SizedBox(width: height * 0.26),
          Text(
            'tabulr',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: 'SpaceGrotesk',
              fontSize: height * 0.94,
              height: 1,
              fontWeight: FontWeight.w700,
              letterSpacing: height * -0.036,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Classes dropping into a week, in place of a spinner.
class TileLoader extends StatefulWidget {
  const TileLoader({super.key, this.size = 48});

  final double size;

  @override
  State<TileLoader> createState() => _TileLoaderState();
}

class _TileLoaderState extends State<TileLoader>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion gets the week already full, and still.
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 0.7;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Loading',
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _LoaderPainter(
            progress: _controller,
            colors: AppDesign.timetableColors(context),
            free: scheme.onSurface.withValues(alpha: 0.08),
          ),
        ),
      ),
    );
  }
}

class _LoaderPainter extends CustomPainter {
  _LoaderPainter({
    required this.progress,
    required this.colors,
    required this.free,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final List<Color> colors;
  final Color free;

  /// Day, first row, last row and course, in the order they land.
  static const _classes = [
    (0, 1, 1, 0), (2, 1, 1, 0), (4, 1, 1, 0), //
    (1, 0, 0, 1), (3, 0, 0, 1),
    (0, 3, 4, 2), (3, 2, 2, 3), (1, 3, 3, 3), (4, 3, 4, 4),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final cell = size.width / 5;
    final gap = cell * 0.16;
    final radius = Radius.circular(cell * 0.24);
    void tile(int day, double top, int rows, Color color) => canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          day * cell + gap / 2,
          top * cell + gap / 2,
          cell - gap,
          rows * cell - gap,
        ),
        radius,
      ),
      Paint()..color = color,
    );

    for (var day = 0; day < 5; day++) {
      for (var row = 0; row < 5; row++) {
        tile(day, row.toDouble(), 1, free);
      }
    }
    // Lands over the first half, rests, then fades to start again.
    final fade = ((1 - progress.value) / 0.15).clamp(0.0, 1.0);
    for (final (i, (day, from, to, course)) in _classes.indexed) {
      final t = ((progress.value - i * 0.05) / 0.16).clamp(0.0, 1.0);
      if (t == 0) continue;
      final eased = Curves.easeOutCubic.transform(t);
      tile(
        day,
        from - (1 - eased) * 1.2,
        to - from + 1,
        colors[course % colors.length].withValues(alpha: eased * fade),
      );
    }
  }

  @override
  bool shouldRepaint(_LoaderPainter old) =>
      old.free != free || old.colors != colors;
}

/// Two classes in one hour: two tiles, and the hour they share in red.
class ClashMark extends StatelessWidget {
  const ClashMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = AppDesign.timetableColors(context);
    return CustomPaint(
      size: Size(size * 1.3, size),
      painter: _ClashPainter(
        first: colors[0],
        second: colors[1 % colors.length],
        shared: scheme.error,
        cross: scheme.onError,
        surface: scheme.surface,
      ),
    );
  }
}

class _ClashPainter extends CustomPainter {
  const _ClashPainter({
    required this.first,
    required this.second,
    required this.shared,
    required this.cross,
    required this.surface,
  });

  final Color first, second, shared, cross, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.height;
    final radius = Radius.circular(s * 0.18);
    void tile(Rect rect, Color color) => canvas.drawRRect(
      RRect.fromRectAndRadius(rect, radius),
      Paint()..color = color,
    );
    tile(Rect.fromLTWH(0, 0, s * 0.85, s * 0.72), first);
    tile(Rect.fromLTWH(s * 0.45, s * 0.28, s * 0.85, s * 0.72), second);
    final hour = Rect.fromCenter(
      center: Offset(s * 0.65, s * 0.5),
      width: s * 0.5,
      height: s * 0.5,
    );
    tile(hour.inflate(s * 0.07), surface);
    tile(hour, shared);
    final x = hour.deflate(s * 0.15);
    final line =
        Paint()
          ..color = cross
          ..strokeWidth = s * 0.075
          ..strokeCap = StrokeCap.round;
    canvas.drawLine(x.topLeft, x.bottomRight, line);
    canvas.drawLine(x.topRight, x.bottomLeft, line);
  }

  @override
  bool shouldRepaint(_ClashPainter old) =>
      old.first != first ||
      old.second != second ||
      old.shared != shared ||
      old.surface != surface;
}

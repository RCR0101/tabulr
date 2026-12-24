import 'dart:async';
import 'dart:ui';

/// Runs only the last of a burst of calls, after [duration]. Call [dispose]
/// from the owner's `dispose()`.
class Debouncer {
  Debouncer({this.duration = const Duration(milliseconds: 300)});

  final Duration duration;
  Timer? _timer;

  /// Schedules [action], cancelling any call still waiting.
  void run(VoidCallback action) {
    _timer?.cancel();
    _timer = Timer(duration, action);
  }

  /// Drops a pending call without running it.
  void cancel() => _timer?.cancel();

  bool get isActive => _timer?.isActive ?? false;

  void dispose() => _timer?.cancel();
}

import 'package:flutter/foundation.dart';

enum WeekKey {
  /// Put away whatever is showing: other sections, details, the highlight.
  dismiss,

  /// Move the keyboard onto a class.
  enter,
}

/// Keys pressed in the editor that are for the week on screen.
class WeekKeys extends ChangeNotifier {
  WeekKey? last;

  void send(WeekKey key) {
    last = key;
    notifyListeners();
  }
}

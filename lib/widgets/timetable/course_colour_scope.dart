import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/core/plan_journal.dart';
import '../../utils/course_code.dart';

/// Shared above the navigator so library previews, dialogs and export overlays
/// see the same choices as the editor.
class CourseColourScope extends StatefulWidget {
  const CourseColourScope({super.key, required this.store, required this.child});

  final StudentStore store;
  final Widget child;

  @override
  State<CourseColourScope> createState() => _CourseColourScopeState();
}

class _CourseColourScopeState extends State<CourseColourScope> {
  StreamSubscription<List<String>>? _watch;
  Map<String, int> _colors = const {};
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(CourseColourScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store.scope != widget.store.scope ||
        oldWidget.store.sync != widget.store.sync) {
      _listen();
    }
  }

  void _listen() {
    _watch?.cancel();
    _colors = const {};
    final store = widget.store;
    _watch = store.synced('colors')?.watch((rows) {
      if (mounted && widget.store.sync == store.sync && widget.store.scope == store.scope) {
        _apply(rows);
      }
    });
    _reload();
  }

  Future<void> _reload() async {
    if (!mounted) return;
    final revision = ++_revision;
    final rows = await widget.store.list('colors');
    if (mounted && revision == _revision) _apply(rows);
  }

  void _apply(List<String> rows) {
    _revision++;
    setState(() => _colors = decodeCourseColours(rows));
  }

  @override
  Widget build(BuildContext context) => WeekStyle(
    colors: _colors,
    scope: widget.store.scope,
    refresh: _reload,
    child: widget.child,
  );

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}

Map<String, int> decodeCourseColours(List<String> rows) {
  final result = <String, int>{};
  for (final row in rows) {
    final pair = row.split('|');
    if (pair.length != 2) continue;
    final slot = int.tryParse(pair.last);
    if (slot != null && slot >= 0) result[pair.first] = slot;
  }
  return result;
}

class WeekStyle extends InheritedWidget {
  const WeekStyle({
    super.key,
    required this.colors,
    this.avoid = const {},
    this.scope,
    this.refresh,
    required super.child,
  });

  final Map<String, int> colors;
  final Set<String> avoid;
  final String? scope;
  final Future<void> Function()? refresh;

  Map<String, int> get byCode => {
    for (final entry in colors.entries) normalizeCourseCode(entry.key): entry.value,
  };

  static WeekStyle? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WeekStyle>();

  @override
  bool updateShouldNotify(WeekStyle oldWidget) =>
      scope != oldWidget.scope || colors != oldWidget.colors || avoid != oldWidget.avoid;
}

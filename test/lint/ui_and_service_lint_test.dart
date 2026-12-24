import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Architecture & UI safety lints that catch recurring bug classes at lint speed:
/// 1. Vertical Padding inside AppDesign.appBar actions (cuts off pills in 44 px desktop bar).
/// 2. Arrow-bodied .whenComplete(() => map.remove(...)) returning the removed Future (hangs).
/// 3. Regression guards on web multi-tab persistence and release-only perf telemetry.
void main() {
  test('AppDesign.appBar actions do not apply vertical padding directly', () {
    final offenders = <String>[];
    final appBarCall = RegExp(r'AppDesign\.appBar\s*\(');

    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final match in appBarCall.allMatches(src)) {
        final sliceEnd = (match.end + 1200).clamp(0, src.length);
        final snippet = src.substring(match.end, sliceEnd);
        final actionsIdx = snippet.indexOf('actions:');
        if (actionsIdx < 0) continue;
        final actionsSlice = snippet.substring(
          actionsIdx,
          (actionsIdx + 450).clamp(0, snippet.length),
        );
        if (RegExp(
          r'Padding\s*\(\s*padding:\s*(?:const\s+)?EdgeInsets\.symmetric\(\s*vertical:',
        ).hasMatch(actionsSlice)) {
          final line = '\n'.allMatches(src.substring(0, match.start)).length + 1;
          offenders.add('${f.path}:$line');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'AppDesign.appBar shrinks to 44 px on desktop; use Center instead '
          'of fixed vertical Padding in actions.',
    );
  });

  test('whenComplete callbacks do not return map.remove(...) Futures', () {
    final offenders = <String>[];
    final cyclePattern = RegExp(
      r'\.whenComplete\s*\(\s*\([^)]*\)\s*=>\s*[^;]*\.remove\s*\(',
    );

    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final src = f.readAsStringSync();
      for (final match in cyclePattern.allMatches(src)) {
        final line = '\n'.allMatches(src.substring(0, match.start)).length + 1;
        offenders.add('${f.path}:$line');
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Arrow-returning map.remove() from Future.whenComplete returns the '
          'removed Future itself, creating a self-await deadlock.',
    );
  });

  test('debugNeedsLayout and debugNeedsPaint are only read inside an assert', () {
    // They throw in release builds: this blanked the app for new students.
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (!RegExp(r'\.debugNeeds(Layout|Paint)\b').hasMatch(lines[i])) continue;
        if (!lines.sublist(i < 2 ? 0 : i - 2, i).any((l) => l.contains('assert('))) {
          offenders.add('${f.path}:${i + 1}');
        }
      }
    }
    expect(offenders, isEmpty);
  });

  test('pages are never served from a stale browser cache', () {
    final hosting =
        (jsonDecode(File('firebase.json').readAsStringSync()) as Map)['hosting'] as Map;
    final first = (hosting['headers'] as List).first as Map;
    expect(first['source'], '**');
    expect(first['headers'], contains(equals({'key': 'Cache-Control', 'value': 'no-cache'})));
  });

  test('web tabs never share a Firestore cache', () {
    final mainSrc = File('lib/main.dart').readAsStringSync();
    expect(mainSrc, contains('if (!kIsWeb)'));
    expect(mainSrc, contains('persistenceEnabled: true'));

    final htmlSrc = File('web/index.html').readAsStringSync();
    expect(htmlSrc, contains('fs.memoryLocalCache()'));
    expect(htmlSrc, isNot(contains('persistentLocalCache')));
  });

  test('PerformanceMonitor stays gated out of debug builds and context is sanitized', () {
    final mainSrc = File('lib/main.dart').readAsStringSync();
    expect(mainSrc, contains('enabled: !kDebugMode'));

    final loggerSrc = File('lib/services/ui/secure_logger.dart').readAsStringSync();
    expect(loggerSrc, contains('_sanitizeContext(context)'));
  });

  test('UI controllers, FocusNodes, StreamSubscriptions, and Debouncers are disposed', () {
    final offenders = <String>[];
    final fieldDecl = RegExp(
      r'(?:final|late\s+final|late)?\s*(?:TextEditingController|ScrollController|TabController|AnimationController|FocusNode|StreamSubscription[^\s]*|Debouncer)\s+(_[a-zA-Z0-9_]+)',
    );

    for (final dir in [Directory('lib/screens'), Directory('lib/widgets')]) {
      for (final f in dir.listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final src = f.readAsStringSync();
        for (final match in fieldDecl.allMatches(src)) {
          final name = match.group(1)!;
          final disposed =
              src.contains('$name.dispose(') ||
              src.contains('$name?.dispose(') ||
              src.contains('$name.cancel(') ||
              src.contains('$name?.cancel(');
          if (!disposed) {
            offenders.add('${f.path}:$name');
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason: 'Every UI controller/subscription must be disposed or cancelled.',
    );
  });

  test('deferred shell screens are not eagerly imported by startup or navigation code', () {
    final deferredScreens = [
      'calendar_screen.dart',
      'cgpa_calculator_screen.dart',
      'exam_seating_screen.dart',
      'professors_screen.dart',
      'course_announcements_screen.dart',
      'bug_report_screen.dart',
      'faq_screen.dart',
      'minors_screen.dart',
      'admin_screen.dart',
      'free_slot_finder_screen.dart',
    ];
    final offenders = <String>[];

    for (final root in [
      File('lib/main.dart'),
      ...Directory('lib/utils').listSync(recursive: true).whereType<File>(),
      ...Directory('lib/widgets').listSync(recursive: true).whereType<File>(),
    ]) {
      if (!root.path.endsWith('.dart')) continue;
      final lines = root.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (!line.trimLeft().startsWith('import ')) continue;
        for (final screen in deferredScreens) {
          if (line.contains(screen) && !line.contains('deferred as')) {
            // Merge adjacent multiline import before flagging.
            final next = i + 1 < lines.length ? lines[i + 1] : '';
            if (!next.contains('deferred as')) {
              offenders.add('${root.path}:${i + 1} ($screen)');
            }
          }
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Deferred secondary screens keep startup bundles small and must not be '
          'imported eagerly from main/utils/widgets.',
    );
  });
}

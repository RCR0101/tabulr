import 'dart:convert';
import 'dart:io';

const frameScenarios = [
  'palette',
  'repair',
  'registration',
  'take_lite',
  'grid',
  'minute_hyderabad',
  'minute_pilani',
  'minute_goa',
];

/// Run on a profile build on the same reference device. Samples are microseconds.
/// Each phase has its own 60 Hz frame budget. Ignore occasional startup outliers.
List<String> checkFrames(Map<String, dynamic> data, {int budget = 16667}) {
  final issues = <String>[];
  for (final scenario in frameScenarios) {
    final row = data[scenario];
    for (final phase in ['frame_build_times', 'frame_rasterizer_times']) {
      final values = row is Map ? row[phase] : null;
      final times = values is List ? values.whereType<num>().toList() : <num>[];
      if (times.length < 10 ||
          times.length != values.length ||
          times.any((n) => !n.isFinite || n < 0)) {
        issues.add('$scenario $phase has insufficient or invalid samples');
        continue;
      }
      times.sort();
      final p95 = times[(times.length * .95).ceil() - 1];
      if (p95 > budget) {
        issues.add('$scenario $phase p95 $p95µs exceeds $budgetµs');
      }
    }
  }
  return issues;
}

void main(List<String> args) {
  if (args.length != 1) {
    stderr.writeln(
      'Usage: dart tool/frame_budget.dart <integration report.json>',
    );
    exitCode = 64;
    return;
  }
  final issues = checkFrames(jsonDecode(File(args.single).readAsStringSync()));
  if (issues.isEmpty) {
    stdout.writeln(
      'All ${frameScenarios.length} scenarios have build and raster p95 within 16.67 ms.',
    );
  } else {
    stderr.writeln(issues.join('\n'));
    exitCode = 1;
  }
}

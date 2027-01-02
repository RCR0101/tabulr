import 'dart:async';
import 'dart:convert';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:http/http.dart' as http;
import '../../constants/app_constants.dart';
import 'remote_log_sink.dart';

class PerformanceMonitor {
  static final PerformanceMonitor _instance = PerformanceMonitor._();
  factory PerformanceMonitor() => _instance;
  PerformanceMonitor._();

  final List<Map<String, dynamic>> _buffer = [];
  Timer? _flushTimer;
  AppLifecycleListener? _lifecycle;
  bool _initialized = false;
  bool _enabled = false;
  String _workerUrl = AppUrls.perfLoggerWorker;
  String? _apiKey;

  void initialize({String? workerUrl, String? apiKey, bool? enabled}) {
    if (_initialized) return;
    _initialized = true;

    // Disabled in release mode unless explicitly enabled
    _enabled = enabled ?? true;
    if (!_enabled) return;

    if (workerUrl != null) _workerUrl = workerUrl;
    _apiKey = apiKey;
    // Most visits are short, so the start goes out early. After that a batch
    // can wait: it also leaves when the page is hidden or closed.
    _flushTimer = Timer(AppDurations.perfFirstFlush, () {
      flush();
      _flushTimer = Timer.periodic(AppDurations.perfFlushInterval, (_) => flush());
    });
    _lifecycle = AppLifecycleListener(onHide: flush);
  }

  bool get isEnabled => _enabled;

  void record(String operation, int durationMs, String classification, [Map<String, dynamic>? metadata]) {
    if (!_enabled) return;

    _buffer.add({
      'operation': operation,
      'duration_ms': durationMs,
      'classification': classification,
      'timestamp': DateTime.now().toUtc().toIso8601String(),
      if (metadata != null) ...metadata,
    });

    if (_buffer.length >= AppLimits.perfFlushThreshold) {
      flush();
    }
  }

  Future<void> flush() async {
    if (!_enabled || _buffer.isEmpty) return;

    final batch = List<Map<String, dynamic>>.from(_buffer);
    _buffer.clear();

    try {
      await http.post(
        Uri.parse('$_workerUrl/perf'),
        headers: RemoteLogSink.plainText,
        body: jsonEncode({
          if (_apiKey != null) 'key': _apiKey,
          'type': 'performance',
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'metrics': batch,
          'metadata': RemoteLogSink.metadata,
        }),
      );
    } catch (_) {
      // Timings are optional. Logging this as an error buried the real ones.
    }
  }

  void dispose() {
    _flushTimer?.cancel();
    _lifecycle?.dispose();
    if (_enabled) flush();
  }
}

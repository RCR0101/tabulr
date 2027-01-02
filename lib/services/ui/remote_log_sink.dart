import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../constants/app_constants.dart';
import '../../utils/web_utils.dart' as web_utils;

/// Signature for the network call that ships a batch of log entries. Injectable
/// so tests can capture payloads without hitting the network.
typedef LogPoster = Future<void> Function(
  Uri url,
  Map<String, String> headers,
  String body,
);

/// Buffers logs and sends them to the Cloudflare logger worker, which stores
/// them in R2. Must never call SecureLogger on failure: that would recurse.
class RemoteLogSink {
  static final RemoteLogSink _instance = RemoteLogSink._();
  factory RemoteLogSink() => _instance;
  RemoteLogSink._();

  final List<Map<String, dynamic>> _buffer = [];
  Timer? _flushTimer;
  bool _initialized = false;
  bool _enabled = false;
  String _workerUrl = AppUrls.perfLoggerWorker;
  String? _apiKey;

  /// The app's user id (e.g. "f20220123H"), never the Firebase UID. Null when
  /// signed out. Set by AuthService.
  String? _userId;
  void setUserId(String? userId) => _userId = userId;

  /// Which build this is and which visit, sent with every batch.
  static final Map<String, dynamic> metadata = {
    'version': AppMeta.version,
    'commit': AppMeta.commit,
    'session': Random().nextInt(0x7fffffff).toRadixString(36),
    'platform': defaultTargetPlatform.name,
    'isWeb': kIsWeb,
    // Chromium gets the Wasm build, every other browser the JS one.
    if (kIsWeb) 'build': kIsWasm ? 'wasm' : 'js',
    if (web_utils.userAgent case final ua?) 'userAgent': ua,
    'debugMode': kDebugMode,
  };

  /// Records below this level are dropped before buffering. Defaults to info so
  /// debug spam never reaches R2.
  int minLevelIndex = 1; // LogLevel.info

  /// With this alone the browser sends a batch straight away. JSON, or the key
  /// in a header, makes it ask the Worker first: two requests for a batch, of
  /// the 100,000 a day that every Worker shares.
  static const plainText = {'Content-Type': 'text/plain'};

  /// Overridable network sender. Defaults to a real HTTP POST.
  @visibleForTesting
  LogPoster poster = _defaultPoster;

  static Future<void> _defaultPoster(
      Uri url, Map<String, String> headers, String body) async {
    await http.post(url, headers: headers, body: body);
  }

  /// Configure and start the periodic flush. Idempotent.
  void initialize({
    String? workerUrl,
    String? apiKey,
    bool enabled = true,
    int? minLevelIndex,
  }) {
    if (_initialized) return;
    _initialized = true;
    _enabled = enabled;
    if (workerUrl != null) _workerUrl = workerUrl;
    _apiKey = apiKey;
    if (minLevelIndex != null) this.minLevelIndex = minLevelIndex;
    if (!_enabled) return;
    _flushTimer = Timer.periodic(AppDurations.logFlushInterval, (_) => flush());
  }

  bool get isEnabled => _enabled;

  @visibleForTesting
  int get bufferLength => _buffer.length;

  /// Queue a single structured record. [levelIndex] mirrors `LogLevel.index`
  /// (debug=0, info=1, warning=2, error=3, critical=4).
  void enqueue(Map<String, dynamic> record, {int levelIndex = 1}) {
    if (!_enabled) return;
    if (levelIndex < minLevelIndex) return;

    // Stamp the current app-user id so every entry is attributable, whichever
    // source enqueued it (SecureLogger, admin audit, perf). Absent for guests.
    if (_userId != null) record['userId'] = _userId;

    _buffer.add(record);

    if (_buffer.length % AppLimits.logFlushThreshold == 0) {
      flush();
    }
  }

  Future<void> flush() async {
    if (!_enabled || _buffer.isEmpty) return;

    final batch = List<Map<String, dynamic>>.from(_buffer);
    _buffer.clear();

    try {
      await poster(
        Uri.parse('$_workerUrl/log'),
        plainText,
        jsonEncode({
          if (_apiKey != null) 'key': _apiKey,
          'timestamp': DateTime.now().toUtc().toIso8601String(),
          'entries': batch,
          'metadata': metadata,
        }),
      );
    } catch (e) {
      // Kept for the next try: errors cluster when the connection is bad.
      _buffer.insertAll(0, batch);
      const most = AppLimits.logFlushThreshold * 4;
      if (_buffer.length > most) _buffer.removeRange(0, _buffer.length - most);
      // Never route through SecureLogger here — it would recurse into enqueue().
      // Console output only in local dev (no device/web release noise).
      if (kDebugMode) {
        debugPrint('[RemoteLogSink] flush failed: $e');
      }
    }
  }

  void dispose() {
    _flushTimer?.cancel();
    _flushTimer = null;
    if (_enabled) flush();
  }

  @visibleForTesting
  void resetForTest() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _buffer.clear();
    _initialized = false;
    _enabled = false;
    _apiKey = null;
    _userId = null;
    minLevelIndex = 1;
    poster = _defaultPoster;
  }
}

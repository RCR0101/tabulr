import 'dart:async';
import 'dart:convert';
import '../ui/secure_logger.dart';
import '../../constants/app_constants.dart';
import 'dart:io';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'server_reads.dart';

/// Persistent cache for collections that change rarely. Files on native,
/// SharedPreferences on web.
class LocalCacheService {
  static final LocalCacheService _instance = LocalCacheService._();
  factory LocalCacheService() => _instance;
  LocalCacheService._();

  static const _maxAgeHours = 72;

  /// How old a copy may be when the server can't be reached to ask for a newer
  /// one.
  static const lastResortHours = 24 * 60;
  static const _webKeyPrefix = 'fs_cache_';
  String? _cacheDir;
  final Map<String, Future<DocumentSnapshot<Map<String, dynamic>>>>
  _inflightMetadata = {};

  Future<String> get _dir async {
    if (_cacheDir != null) return _cacheDir!;
    final appDir = await getApplicationSupportDirectory();
    final dir = '${appDir.path}/firestore_cache';
    // Remembered only once it exists, or a second caller writes too early.
    await Directory(dir).create(recursive: true);
    return _cacheDir = dir;
  }

  String _fileName(String key) => key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

  // --- storage primitives (web: SharedPreferences, native: files) ---

  Future<String?> _readRaw(String cacheKey) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('$_webKeyPrefix${_fileName(cacheKey)}');
    }
    final file = File('${await _dir}/${_fileName(cacheKey)}.json');
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  Future<void> _writeRaw(String cacheKey, String content) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_webKeyPrefix${_fileName(cacheKey)}', content);
      return;
    }
    final dir = await _dir;
    // Write-then-rename so a crash mid-write can't leave a corrupt cache file.
    final tmpFile = File('$dir/${_fileName(cacheKey)}.tmp');
    final finalFile = File('$dir/${_fileName(cacheKey)}.json');
    await tmpFile.writeAsString(content);
    await tmpFile.rename(finalFile.path);
  }

  Future<void> _deleteRaw(String cacheKey) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_webKeyPrefix${_fileName(cacheKey)}');
      return;
    }
    final file = File('${await _dir}/${_fileName(cacheKey)}.json');
    if (file.existsSync()) await file.delete();
  }

  /// [value] with the Firestore types JSON has no form for turned into text.
  static dynamic sanitize(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    if (value is Timestamp) return value.toDate().toIso8601String();
    if (value is DateTime) return value.toIso8601String();
    if (value is Map) {
      return {for (final e in value.entries) e.key.toString(): sanitize(e.value)};
    }
    if (value is List) return value.map(sanitize).toList();
    return value;
  }

  /// The payload if it is within [maxAge] hours, with the stamp it was saved
  /// under. Null when expired; throws on a corrupt file.
  ({List<Map<String, dynamic>> data, String? stamp})? _decode(
    String? content,
    int maxAge,
  ) {
    if (content == null) return null;
    final envelope = jsonDecode(content) as Map<String, dynamic>;
    final cachedAt = DateTime.parse(envelope['cachedAt'] as String);
    if (DateTime.now().difference(cachedAt).inHours >= maxAge) return null;
    final data = (envelope['data'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    return (data: data, stamp: envelope['stamp'] as String?);
  }

  /// What the server's marker said, and when, for each cache key. [write]
  /// saves it with the copy.
  final Map<String, ({String stamp, DateTime at})> _seen = {};

  /// Why [readIfFresh] last missed, for [readShared]'s log line.
  final Map<String, String> _missed = {};

  static String _stampOf(Object? value) => switch (value) {
    null => '',
    final Timestamp t => '${t.seconds}.${t.nanoseconds}',
    _ => '$value',
  };

  /// Reads cached data by age alone, for sources with no metadata doc.
  /// [maxAgeHours] overrides the default 72h.
  Future<List<Map<String, dynamic>>?> read(
    String cacheKey, {
    int? maxAgeHours,
  }) async {
    try {
      final decoded =
          _decode(await _readRaw(cacheKey), maxAgeHours ?? _maxAgeHours);
      return decoded?.data;
    } catch (_) {
      return null;
    }
  }

  /// Reads cached data if it is within [maxAgeHours] and was saved under the
  /// stamp [metadataRef] has now, which costs one read. Null means fetch; any
  /// error counts as stale.
  ///
  /// Stamps are matched, not compared as times: a wrong clock, or an upload
  /// landing during a load, once kept old data looking new.
  ///
  /// The stamp is what says a copy is current, so every write must move
  /// [metadataRef]. Lower [maxAgeHours] for one that doesn't.
  /// [onMetadata] hands back that document. [onMiss] gets the reason: `empty`,
  /// `expired`, `stale`, `timeout` or `error`.
  ///
  /// With [onUnverified], a server that can't be asked is no longer a miss: the
  /// copy is handed back, and the call says nothing vouches for it.
  Future<List<Map<String, dynamic>>?> readIfFresh(
    String cacheKey, {
    required DocumentReference<Map<String, dynamic>> metadataRef,
    String metadataField = 'lastUpdated',
    int maxAgeHours = lastResortHours,
    void Function(Map<String, dynamic>? metadata)? onMetadata,
    void Function(String reason)? onMiss,
    void Function()? onUnverified,
  }) async {
    ({List<Map<String, dynamic>> data, String? stamp})? saved;
    String? miss;
    String? raw;
    var reached = false;
    try {
      raw = await _readRaw(cacheKey);
      saved = _decode(raw, maxAgeHours);
      if (saved == null) miss = raw == null ? 'empty' : 'expired';
    } catch (_) {
      miss = 'error';
    }
    try {
      // Read even on a miss: the copy about to be fetched is saved under it.
      final metadata = await _readMetadata(metadataRef);
      reached = true;
      final stamp = _stampOf(metadata?[metadataField]);
      _seen[cacheKey] = (stamp: stamp, at: DateTime.now());
      onMetadata?.call(metadata);
      if (saved != null && saved.stamp != stamp) miss = 'stale';
    } on TimeoutException {
      miss ??= 'timeout';
    } catch (_) {
      miss ??= 'error';
    }
    if (miss == null) return saved!.data;
    _missed[cacheKey] = miss;
    onMiss?.call(miss);
    if (reached || onUnverified == null) return null;
    try {
      final old = _decode(raw, lastResortHours);
      if (old == null || old.data.isEmpty) return null;
      ConnectionWatch.lost();
      onUnverified();
      return old.data;
    } catch (_) {
      return null;
    }
  }

  /// Every row of a shared list, after [readIfFresh] missed for [cacheKey], and
  /// saves them unless [keep] says no. They come from the one-document copy in
  /// `bundles/` (functions/bundles.js) when it was made from the marker just
  /// read, and otherwise from [scan], which costs a read a row.
  Future<List<Map<String, dynamic>>> readShared(
    String cacheKey, {
    required FirebaseFirestore firestore,
    required String bundle,
    required Future<List<Map<String, dynamic>>> Function() scan,
    bool Function()? keep,
  }) async {
    final sw = Stopwatch()..start();
    final readAt = DateTime.now();
    final bundled =
        await _readBundle(firestore, bundle, _seen[cacheKey]?.stamp);
    final rows = bundled ?? await scan();
    SecureLogger.performance('load_shared', sw.elapsed, {
      // Without the campus: the log hides any word of 20 letters as an id.
      'list': bundle.split('_').first,
      'source': bundled == null ? 'scan' : 'bundle',
      'docs': bundled == null ? rows.length : 1,
      'miss_reason': _missed[cacheKey] ?? 'none',
    });
    if (keep?.call() ?? true) await write(cacheKey, rows, readAt: readAt);
    return rows;
  }

  Future<List<Map<String, dynamic>>?> _readBundle(
    FirebaseFirestore firestore,
    String name,
    String? stamp,
  ) async {
    if (stamp == null || stamp.isEmpty) return null;
    try {
      final data =
          (await firestore.collection(FirestoreCollections.bundles).doc(name).read()).data();
      if (data == null || _stampOf(data['stamp']) != stamp) return null;
      return [
        for (final row in jsonDecode(data['json'] as String) as List)
          Map<String, dynamic>.from(row as Map),
      ];
    } catch (e) {
      SecureLogger.warning('LOCAL_CACHE', 'Bundle unusable', {
        'bundle': name,
        'error': e.toString(),
      });
      // Reading the rows would only fail too, hundreds of reads later.
      if (isConnectionFailure(e)) rethrow;
      return null;
    }
  }

  /// Callers asking for the same document at once share one read.
  Future<Map<String, dynamic>?> _readMetadata(
    DocumentReference<Map<String, dynamic>> ref,
  ) async {
    final key = '${identityHashCode(ref.firestore)}:${ref.path}';
    final running = _inflightMetadata[key];
    final read =
        running ??
        (_inflightMetadata[key] = ref.get().timeout(
          AppDurations.startupReadTimeout,
        ));
    try {
      final snap = await read;
      return snap.exists ? snap.data() : null;
    } finally {
      if (running == null && identical(_inflightMetadata[key], read)) {
        _inflightMetadata.remove(key);
      }
    }
  }

  /// [readAt] is when the network read of [data] began. Without it, or when the
  /// marker was only read later, the copy is saved with no stamp and
  /// [readIfFresh] fetches again: the data may be older than the marker.
  Future<void> write(
    String cacheKey,
    List<Map<String, dynamic>> data, {
    DateTime? readAt,
  }) async {
    // The connection dropped mid-load and Firestore answered from its own old
    // copy. Saving that would pass it off as current.
    if (readAt != null &&
        !(OfflineAnswers.last?.isBefore(readAt) ?? true)) {
      return;
    }
    final seen = _seen[cacheKey];
    final vouched =
        readAt != null && seen != null && !seen.at.isAfter(readAt);
    try {
      await _writeRaw(
        cacheKey,
        jsonEncode({
          'cachedAt': (readAt ?? DateTime.now()).toIso8601String(),
          if (vouched) 'stamp': seen.stamp,
          'data': sanitize(data),
        }),
      );
    } catch (e) {
      SecureLogger.warning('LOCAL_CACHE', 'Cache write failed', {'cacheKey': cacheKey, 'error': e.toString()});
    }
  }

  /// Drops the oldest copies whose key starts with [prefix] until what is left
  /// weighs at most [most]. Browsers give a site about 5 million characters in
  /// all, and the student's own weeks are kept there too.
  Future<void> trim(String prefix, {required int most}) async {
    if (!kIsWeb) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final drop = oldestOver(most, {
        for (final key in prefs.getKeys())
          if (key.startsWith('$_webKeyPrefix$prefix')) key: prefs.getString(key) ?? '',
      });
      for (final key in drop) {
        await prefs.remove(key);
      }
    } catch (e) {
      SecureLogger.warning('LOCAL_CACHE', 'Could not make room', {'error': e.toString()});
    }
  }

  @visibleForTesting
  static List<String> oldestOver(int most, Map<String, String> saved) {
    String savedAt(String content) => content.length < 32 ? '' : content.substring(13, 32);
    final oldestFirst = saved.keys.toList()
      ..sort((a, b) => savedAt(saved[a]!).compareTo(savedAt(saved[b]!)));
    var total = saved.values.fold(0, (n, content) => n + weight(content));
    return [
      for (final key in oldestFirst.takeWhile((_) => total > most))
        () {
          total -= weight(saved[key]!);
          return key;
        }(),
    ];
  }

  /// What [text] takes up in the browser. Safari counts text with one letter
  /// outside Latin-1 (a dash, a Hindi name) twice over.
  static int weight(String text) =>
      text.codeUnits.any((c) => c > 255) ? 2 * text.length : text.length;

  Future<void> invalidate(String cacheKey) async {
    try {
      await _deleteRaw(cacheKey);
    } catch (e) {
      SecureLogger.warning('LOCAL_CACHE', 'Cache invalidate failed', {'cacheKey': cacheKey, 'error': e.toString()});
    }
  }

  Future<void> invalidateAll() async {
    try {
      if (kIsWeb) {
        final prefs = await SharedPreferences.getInstance();
        for (final key in prefs.getKeys().toList()) {
          if (key.startsWith(_webKeyPrefix)) await prefs.remove(key);
        }
        return;
      }
      final dir = Directory(await _dir);
      if (dir.existsSync()) {
        await for (final entity in dir.list()) {
          if (entity is File) await entity.delete();
        }
      }
    } catch (e) {
      SecureLogger.warning('LOCAL_CACHE', 'Cache clear-all failed', {'error': e.toString()});
    }
  }
}

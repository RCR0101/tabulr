import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import '../ui/secure_logger.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';
import 'student_features.dart';

class ConfigService {
  static final ConfigService _instance = ConfigService._internal();
  factory ConfigService() => _instance;
  ConfigService._internal();

  final LocalCacheService _localCache = LocalCacheService();
  static const _cacheKey = 'app_config';

  // App Configuration
  String get appName => 'Tabulr';
  String get appVersion => AppMeta.version;

  // -- Semester dates -- Defaults until [loadSemesterDates] replaces them.

  static final Map<String, DateTime> _defaults = {
    'semesterStart': DateTime(2026, 1, 5),
    'semesterEnd': DateTime(2026, 5, 16),
    'midsemStart': DateTime(2026, 3, 9),
    'midsemEnd': DateTime(2026, 3, 14),
    'endsemStart': DateTime(2026, 5, 2),
    'endsemEnd': DateTime(2026, 5, 16),
  };

  /// Ordered keys, also the order shown in the admin editor.
  static const List<String> dateKeys = [
    'semesterStart',
    'semesterEnd',
    'midsemStart',
    'midsemEnd',
    'endsemStart',
    'endsemEnd',
  ];

  static const Map<String, String> dateLabels = {
    'semesterStart': 'Semester start',
    'semesterEnd': 'Semester end',
    'midsemStart': 'Mid-sem start',
    'midsemEnd': 'Mid-sem end',
    'endsemStart': 'End-sem start',
    'endsemEnd': 'End-sem end',
  };

  final Map<String, DateTime> _overrides = {};
  bool _loaded = false;

  // -- Kill switch -- Read from `reference/app_config`; firestore.rules
  // enforces it too (appAvailable()).
  bool _maintenance = false;
  String _maintenanceMessage = '';

  // -- Current term -- Set by the admin at rollover (archiveTimetables). While
  // empty, [isPastTerm] is always false.
  String _currentTerm = '';

  /// e.g. "2026-2027_sem1". Empty when never configured.
  String get currentTerm => _currentTerm;

  /// The semester before [currentTerm], which archiving closed.
  String? get lastArchivedTerm => termBefore(_currentTerm);

  /// "2026-2027_sem1" to "2025-2026_sem2". Null for anything else.
  static String? termBefore(String term) {
    final m = RegExp(r'^(\d{4})-(\d{4})_sem([12])$').firstMatch(term);
    if (m == null) return null;
    if (m[3] == '2') return '${m[1]}-${m[2]}_sem1';
    return '${int.parse(m[1]!) - 1}-${int.parse(m[2]!) - 1}_sem2';
  }

  /// Whether [term] is a past term. False for unstamped timetables and when no
  /// term is set.
  bool isPastTerm(String? term) =>
      isTermPast(currentTerm: _currentTerm, term: term);

  /// Pure form of [isPastTerm], for callers that already hold both values.
  static bool isTermPast({required String currentTerm, required String? term}) =>
      currentTerm.isNotEmpty &&
      term != null &&
      term.isNotEmpty &&
      term != currentTerm;

  // -- Live calendar links -- `calendar_feeds_off` empties every feed and hides
  // the menu.
  bool _calendarFeedsOff = false;
  bool get calendarFeedsOff => _calendarFeedsOff;

  Future<void> setCalendarFeedsOff(bool off) async {
    await _configRef.set({
      'calendar_feeds_off': off,
      'updated_at': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    _calendarFeedsOff = off;
    await _localCache.write(_cacheKey, [_serialize()]);
  }

  // -- AI assistants (MCP) -- `mcp_off` turns workers/tabulr-mcp off for
  // everyone but admins.
  bool _mcpOff = false;
  bool get mcpOff => _mcpOff;

  Future<void> setMcpOff(bool off) async {
    await _configRef.set({
      'mcp_off': off,
      'updated_at': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    _mcpOff = off;
    await _localCache.write(_cacheKey, [_serialize()]);
  }

  // Do not trust an uncommitted local write to enable either feature.
  Stream<DocumentSnapshot<Map<String, dynamic>>> get studentSettings =>
      _configRef.snapshots(includeMetadataChanges: true)
          .where((doc) => !doc.metadata.hasPendingWrites);

  Future<void> setRegistrationOff(bool off) =>
      _setFeature('registration_off', off);

  Future<void> setStudentFeatureOff(StudentFeature feature, bool off, {String? campus}) {
    if (!StudentFeatures.instance.confirmed) {
      throw StateError('Reconnect to check the current settings first.');
    }
    return _setFeature(feature.field(campus), off);
  }

  Future<void> _setFeature(String field, bool value) async {
    await _configRef.set({
      field: value,
      'updated_at': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
  }

  bool get isMaintenance => _maintenance;
  String get maintenanceMessage => _maintenanceMessage.isNotEmpty
      ? _maintenanceMessage
      : 'Tabulr is temporarily down for maintenance. Please check back soon.';

  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  DocumentReference<Map<String, dynamic>> get _configRef => (firestoreForTest ?? FirebaseFirestore.instance)
      .collection(FirestoreCollections.reference)
      .doc('app_config');

  DateTime _date(String key) => _overrides[key] ?? _defaults[key]!;

  DateTime get semesterStart => _date('semesterStart');
  DateTime get semesterEnd => _date('semesterEnd');
  DateTime get midsemStart => _date('midsemStart');
  DateTime get midsemEnd => _date('midsemEnd');
  DateTime get endsemStart => _date('endsemStart');
  DateTime get endsemEnd => _date('endsemEnd');

  /// Whether the dates are the admin's own, not the built-in stand-ins.
  bool get hasSavedDates => _overrides.isNotEmpty;

  /// Current effective dates (override or default) for all keys.
  Map<String, DateTime> get semesterDates =>
      {for (final k in dateKeys) k: _date(k)};

  /// Load admin-set semester dates from Firestore, falling back to the local
  /// cache when offline. Safe to call at startup; idempotent unless [force].
  Future<void> loadSemesterDates({bool force = false}) async {
    if (_loaded && !force) return;
    try {
      final snap = await _configRef.read();
      final doc = snap.data();
      if (doc != null) {
        _maintenance = doc['maintenance'] == true;
        final msg = doc['maintenance_message'];
        _maintenanceMessage = msg is String ? msg : '';
        final term = doc['current_term'];
        _currentTerm = term is String ? term : '';
        _calendarFeedsOff = doc['calendar_feeds_off'] == true;
        _mcpOff = doc['mcp_off'] == true;
        final dates = doc['semester_dates'] as Map<String, dynamic>?;
        if (dates != null) _applyMap(dates);
        await _localCache.write(_cacheKey, [_serialize()]);
        _loaded = true;
        return;
      }
    } catch (e) {
      SecureLogger.error('CONFIG', 'Failed to load app config', e);
    }
    // Offline / error fallback: use cached values (incl. last-known maintenance).
    final cached = await _localCache.read(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      final c = cached.first;
      _applyMap(c);
      _maintenance = c['_maintenance'] == true;
      final msg = c['_maintenance_message'];
      if (msg is String) _maintenanceMessage = msg;
      final term = c['_current_term'];
      if (term is String) _currentTerm = term;
      _calendarFeedsOff = c['_calendar_feeds_off'] == true;
      _mcpOff = c['_mcp_off'] == true;
    }
    _loaded = true;
  }

  /// Force a re-fetch of the app config (used by the maintenance "Retry"
  /// action). Cheap: a single read of `reference/app_config`.
  Future<void> reloadAppConfig() => loadSemesterDates(force: true);

  /// Only a server-confirmed configuration is editable. A missing dates
  /// map means first-time setup. A partial or unreadable map is unsafe.
  Future<Map<String, DateTime>?> datesForEditing() async {
    final snapshot = await _configRef.get(const GetOptions(source: Source.server))
        .timeout(AppDurations.startupReadTimeout);
    if (snapshot.metadata.isFromCache || snapshot.metadata.hasPendingWrites || !snapshot.exists) {
      throw const Unreachable();
    }
    final raw = snapshot.data()?['semester_dates'];
    if (raw == null || (raw is Map && raw.isEmpty)) return null;
    if (raw is! Map) throw const FormatException();
    final dates = <String, DateTime>{};
    for (final key in dateKeys) {
      final value = raw[key];
      dates[key] = value is Timestamp ? value.toDate() : DateTime.parse(value as String);
    }
    return dates;
  }

  /// Persist admin-set semester dates and apply them in-memory immediately.
  Future<void> saveSemesterDates(Map<String, DateTime> dates) async {
    await _configRef.set({
      'semester_dates': {
        for (final e in dates.entries) e.key: e.value.toIso8601String(),
      },
      'updated_at': DateTime.now().toIso8601String(),
    }, SetOptions(merge: true));
    _overrides.addAll(dates);
    await _localCache.write(_cacheKey, [_serialize()]);
  }

  void _applyMap(Map<String, dynamic> map) {
    for (final key in dateKeys) {
      final v = map[key];
      final dt = v is Timestamp
          ? v.toDate()
          : (v is String ? DateTime.tryParse(v) : null);
      if (dt != null) _overrides[key] = dt;
    }
  }

  Map<String, dynamic> _serialize() => {
        for (final k in dateKeys) k: _date(k).toIso8601String(),
        '_maintenance': _maintenance,
        '_maintenance_message': _maintenanceMessage,
        '_current_term': _currentTerm,
        '_calendar_feeds_off': _calendarFeedsOff,
        '_mcp_off': _mcpOff,
      };
}

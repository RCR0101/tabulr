import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/widgets.dart';
import '../../constants/app_constants.dart';
import 'campus_service.dart';
import 'registration_access.dart';
import 'student_batch.dart';

typedef AvailabilityCall =
    Future<Map<String, dynamic>> Function(Map<String, dynamic> request);

Future<Map<String, dynamic>> availabilityCall(
  Map<String, dynamic> request,
) async {
  final response = await FirebaseFunctions.instanceFor(
    region: FirebaseConfig.functionsRegion,
  ).httpsCallable('registrationAvailability').call(request);
  return Map<String, dynamic>.from(response.data as Map);
}

String? availabilityLabel(Map? row, int now) {
  final at = row?['at'];
  if (at is! int || at > now) return null;
  final age = (now - at) ~/ 60000;
  final checked = age == 0 ? 'just now' : '$age min ago';
  if (age >= 15 || row?['status'] == null) return 'Out of date · $checked';
  final seats = row?['seats'];
  final count = seats == null ? '' : ' · $seats/${row?["capacity"]} left';
  return '${row?["status"]}$count · $checked';
}

/// The server freezes one observation set per user across tabs. Only the
/// registration page polls. The floating window receives its display labels.
class SectionAvailability extends ChangeNotifier {
  SectionAvailability({
    required this.campus,
    required this.plan,
    required this.term,
    this.call = availabilityCall,
    this.clock = DateTime.now,
    RegistrationAccess? access,
    Stream<String?>? versions,
  }) : access = access ?? RegistrationAccess.instance,
       _versions = versions {
    this.access.addListener(_sync);
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) {
        _visible =
            state != AppLifecycleState.hidden &&
            state != AppLifecycleState.paused &&
            state != AppLifecycleState.detached;
        _tick();
      },
    );
  }
  final String campus, plan;
  final String? term;
  final AvailabilityCall call;
  final DateTime Function() clock;
  final RegistrationAccess access;
  final Stream<String?>? _versions;
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<String?>? _watch;
  Timer? _timer;
  String? _scope, _version;
  bool _visible = true;
  bool automatic = true;
  void setAutomatic(bool value) {
    automatic = value;
    _tick();
  }

  bool get canRefresh =>
      enabled &&
      _version != null &&
      !loading &&
      (minutes == 0 || error != null);

  bool loading = false;
  String? error;
  bool limited = false;
  bool _truncated = false;
  int _generation = 0, _until = 0, _offset = 0;
  Map _rows = const {};
  List<String> _codes = [];
  bool get enabled => _scope != null;
  int get now => clock().millisecondsSinceEpoch + _offset;
  int get minutes => ((_until - now) / 60000).ceil().clamp(0, 15);
  Map<String, String> get labels => {
    for (final key in _rows.keys)
      if (availabilityLabel(_rows[key] as Map?, now) case final label?)
        key as String: label,
  };

  void select(Iterable<String> values) {
    final pattern = RegExp(r'^[A-Z]{2,8} [A-Z]\d{3}(?:[A-Z]|-\d)?$');
    // Selected courses precede backups, including when only part of the
    // per-account budget is left.
    final valid = values.toSet().where(pattern.hasMatch).take(41).toList();
    final codes = valid.take(40).toList();
    if (_codes.join('|') == codes.join('|')) {
      if (_truncated != (valid.length > 40)) {
        _truncated = valid.length > 40;
        notifyListeners();
      }
      return;
    }
    _truncated = valid.length > 40;
    _codes = codes;
    _reset();
    _sync();
  }

  void _reset() {
    _generation++;
    _timer?.cancel();
    _rows = const {};
    _until = 0;
    loading = false;
    limited = false;
    error = null;
  }

  void _sync() {
    final scope = _codes.isEmpty ? null : access.scope(campus, term);
    if (scope != _scope) {
      _reset();
      _scope = scope;
      _watch?.cancel();
      _version = null;
      if (enabled) {
        final stream =
            _versions ??
            CampusService.metadataDocRef(
              FirebaseFirestore.instance,
              campus,
            ).snapshots(includeMetadataChanges: true).map((d) {
              final metadata = d.data();
              if (d.metadata.isFromCache ||
                  CampusService.curriculumStamp(
                        metadata,
                        clampedStudentBatch(),
                        access.term,
                      ) !=
                      null) {
                return null;
              }
              return metadata?['version']?.toString();
            });
        _watch = stream.listen(
          (version) {
            if (scope != _scope) return;
            if (version != _version) {
              _version = version;
              _reset();
            }
            _tick();
          },
          onError: (_) {
            if (scope == _scope) {
              _reset();
              _version = null;
              _tick();
            }
          },
        );
      }
    }
    _tick();
  }

  void _tick() {
    _timer?.cancel();
    if (enabled && !loading && _version != null) {
      if (_until <= now && _visible && (automatic || _until == 0)) {
        unawaited(refresh());
        return;
      }
      final time = now;
      var delay = _until > time ? (_until - time).clamp(1, 60000) : 60000;
      for (final row in _rows.values) {
        final age = time - (row['at'] as int);
        if (age >= 0 && age < 900000) {
          delay = delay.clamp(1, 60000 - age % 60000);
        }
      }
      _timer = Timer(Duration(milliseconds: delay), _tick);
    }
    notifyListeners();
  }

  Future<void> refresh() async {
    if (!enabled ||
        loading ||
        _version == null ||
        !_visible ||
        (_until > now && error == null)) {
      return;
    }
    final generation = ++_generation;
    loading = true;
    error = null;
    notifyListeners();
    final started = clock().millisecondsSinceEpoch;
    try {
      final data = await call({
        'action': 'read',
        'campus': campus,
        'term': access.term,
        'plan': plan,
        'batch': clampedStudentBatch(),
        'codes': _codes,
      });
      if (generation != _generation) return;
      if (data['version'].toString() != _version) {
        throw StateError('Timetable changed');
      }
      _offset = (data['now'] as int) - started;
      _until = data['until'] as int;
      _rows = data['rows'] as Map;
      limited = data['limited'] == true;
    } catch (_) {
      if (generation != _generation) return;
      error = 'Availability unavailable';
      _rows = const {};
      _until = now + 60000;
    }
    loading = false;
    _tick();
  }

  bool get needsAttention =>
      _version == null ||
      error != null ||
      limited ||
      _truncated ||
      (!loading && minutes == 0);

  String get message {
    if (_version == null) return 'Waiting for a current timetable';
    if (loading) return 'Checking availability…';
    if (error != null) return error!;
    if (minutes == 0) return 'Shared availability · Refresh now';
    if (limited) return 'Course limit reached · Retry in $minutes min';
    if (_truncated) return 'First 40 courses · Refresh in $minutes min';
    return 'Shared availability · Refresh in $minutes min';
  }

  @override
  void dispose() {
    _reset();
    _scope = null;
    access.removeListener(_sync);
    _watch?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }
}

String availabilityError(Object e) {
  if (e is FirebaseFunctionsException &&
      e.message != null &&
      e.code != 'internal') {
    return e.message!;
  }
  return 'Could not update availability. Check the timetable and connection, then reload.';
}

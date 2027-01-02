import 'dart:async';
import 'dart:convert';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import '../../constants/app_constants.dart';
import 'auth_service.dart';
import 'admin_audit_logger.dart';

/// What an upload would change, from a dry run that wrote nothing.
class TimetablePreview {
  const TimetablePreview({
    required this.parsed,
    required this.live,
    required this.added,
    required this.removed,
    required this.changed,
    required this.unchanged,
    required this.addedSample,
    required this.removedSample,
    required this.changedSample,
    required this.problems,
    this.unreadTimes = const [],
    required this.parserVersion,
    required this.term,
    this.storagePath,
  });

  final int parsed;
  final int live;
  final int added;
  final int removed;
  final int changed;
  final int unchanged;
  final List<String> addedSample;
  final List<String> removedSample;
  final List<String> changedSample;

  /// Signs that the columns were misread. When not empty, the upload is refused
  /// unless forced.
  final List<String> problems;

  /// Class times the booklet prints in a way that could not be read.
  final List<String> unreadTimes;

  /// Git sha of the deployed parser, so the diff can be attributed to code.
  final String parserVersion;

  /// The term this booklet will be filed under, e.g. `2026-27-1`. Shown for
  /// confirmation because it is derived, not read off the PDF.
  final String? term;

  /// Storage path of the previewed PDF, so committing the upload can reuse it
  /// instead of uploading the same multi-MB PDF a second time.
  final String? storagePath;

  static List<String> _strings(dynamic v) =>
      (v as List?)?.map((e) => e.toString()).toList() ?? const [];

  factory TimetablePreview.fromMap(Map<String, dynamic> m) => TimetablePreview(
        parsed: (m['parsed'] as num?)?.toInt() ?? 0,
        live: (m['live'] as num?)?.toInt() ?? 0,
        added: (m['added'] as num?)?.toInt() ?? 0,
        removed: (m['removed'] as num?)?.toInt() ?? 0,
        changed: (m['changed'] as num?)?.toInt() ?? 0,
        unchanged: (m['unchanged'] as num?)?.toInt() ?? 0,
        addedSample: _strings(m['addedSample']),
        removedSample: _strings(m['removedSample']),
        changedSample: _strings(m['changedSample']),
        problems: _strings(m['problems']),
        unreadTimes: _strings(m['unreadTimes']),
        parserVersion: (m['parserVersion'] ?? 'unknown').toString(),
        term: m['term'] as String?,
        storagePath: m['storagePath'] as String?,
      );

  /// A first upload has nothing to compare against, so a big diff is expected.
  bool get isFirstUpload => live == 0;

  /// Worth a second look even when nothing is structurally broken: replacing
  /// most of the collection is what a bad page range looks like.
  bool get isDisruptive =>
      !isFirstUpload && (removed + changed) > (live * 0.5);
}

class AdminService extends ChangeNotifier {
  static final AdminService _instance = AdminService._internal();
  factory AdminService() => _instance;
  AdminService._internal() {
    _authService.authStateChanges.listen((user) {
      // Revoke the old account's UI before checking the next one. A slow
      // response for the previous account cannot restore its privileges.
      _authGeneration++;
      if (_isAdmin || _updaterCampus != null) {
        _updaterCampus = null;
        _isAdmin = false;
        notifyListeners();
      }
      if (user != null) checkAdminStatus();
    });
  }

  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion);
  final FirebaseStorage _storage = FirebaseStorage.instance;
  final AuthService _authService = AuthService();
  final AdminAuditLogger _audit = AdminAuditLogger();

  static const List<int> _pdfMagic = [0x25, 0x50, 0x44, 0x46]; // %PDF

  /// Keeps only safe characters, so a file name can't escape the storage
  /// folder.
  static String _sanitizeFileName(String fileName) {
    final base = fileName.split(RegExp(r'[\\/]')).last;
    var cleaned = base
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')
        .replaceAll(RegExp(r'^\.+'), ''); // no leading dots (e.g. "..")
    if (cleaned.isEmpty) cleaned = 'upload';
    return cleaned.length > 128
        ? cleaned.substring(cleaned.length - 128)
        : cleaned;
  }

  /// Rejects anything that isn't plausibly a PDF. The server checks again.
  void _validatePdf(Uint8List bytes, String action) {
    if (bytes.length < 4 ||
        bytes[0] != _pdfMagic[0] ||
        bytes[1] != _pdfMagic[1] ||
        bytes[2] != _pdfMagic[2] ||
        bytes[3] != _pdfMagic[3]) {
      _audit.error(action, 'Rejected: file is not a valid PDF');
      throw ArgumentError('File is not a valid PDF');
    }
    if (bytes.length > AppLimits.maxPdfSize) {
      _audit.error(action, 'Rejected: file exceeds size limit',
          {'sizeBytes': bytes.length, 'maxBytes': AppLimits.maxPdfSize});
      throw ArgumentError('File is too large (max 10 MB)');
    }
  }

  String? _updaterCampus;
  String? get updaterCampus => _updaterCampus;
  bool _isAdmin = false;
  int _authGeneration = 0;

  bool get isAdmin => _isAdmin;

  Future<bool> checkAdminStatus() async {
    final generation = _authGeneration;
    final user = _authService.currentUser;
    if (user == null) {
      _isAdmin = false;
      notifyListeners();
      return false;
    }
    bool current() => generation == _authGeneration && user.uid == _authService.currentUser?.uid;
    String? updater;
    var allowed = false;
    try {
      final result =
          await _functions.httpsCallable('checkAdminStatus').call({});
      if (!current()) return false;
      // The function may have just (un)set the `admin` custom claim. Force a
      // token refresh so Storage rules (PDF uploads) see it this session.
      if (result.data['claimRefreshed'] == true) {
        await user.getIdToken(true);
      }
      allowed = result.data['isAdmin'] == true;
      updater = result.data['updaterCampus'] as String?;
    } catch (e) {
      allowed = false;
    }
    if (!current()) return false;
    _updaterCampus = updater;
    _isAdmin = allowed;
    notifyListeners();
    return _isAdmin;
  }

  Future<String> _uploadToStorage(
      Uint8List bytes, String folder, String fileName) async {
    final safeName = _sanitizeFileName(fileName);
    final path = 'admin_uploads/$folder/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ref = _storage.ref(path);
    await ref.putData(bytes);
    return path;
  }

  Future<void> deleteUploadedPdf(String? storagePath) async {
    if (storagePath == null || storagePath.isEmpty) return;
    _storage.ref(storagePath).delete().ignore();
  }

  /// Reads a booklet and suggests its page ranges and the headers to leave out.
  Future<TimetableSuggestions> suggestTimetableSettings({
    required String campusCode,
    required Uint8List fileBytes,
    required String fileName,
  }) async {
    _validatePdf(fileBytes, 'suggest_timetable_settings');
    final path =
        await _uploadToStorage(fileBytes, 'timetable/$campusCode', fileName);
    try {
      final result = await _functions
          .httpsCallable(
            'upload_timetable',
            options: HttpsCallableOptions(
              timeout: AppDurations.uploadTimetableTimeout,
            ),
          )
          .call({
            'campusCode': campusCode,
            'storagePath': path,
            'suggest': true,
            // An older server doesn't know `suggest` and would really upload.
            'dryRun': true,
          });
      return TimetableSuggestions.fromMap(
        (result.data as Map)['suggestions'] as Map?,
      );
    } finally {
      deleteUploadedPdf(path);
    }
  }

  /// Reports what an upload would change, writing nothing. [keepUploadedFile]
  /// leaves the PDF in Storage for [uploadTimetable] to reuse; call
  /// [deleteUploadedPdf] if the admin cancels.
  Future<TimetablePreview> previewTimetable({
    required String campusCode,
    required Uint8List fileBytes,
    required String fileName,
    List<String> excludeHeaders = const [],
    List<int>? pageRange,
    int examYear = 2026,
    required int semester,
    bool keepUploadedFile = false,
  }) async {
    const action = 'preview_timetable';
    _validatePdf(fileBytes, action);
    final storagePath =
        await _uploadToStorage(fileBytes, 'timetable/$campusCode', fileName);
    var deleteNow = !keepUploadedFile;
    try {
      final payload = <String, dynamic>{
        'campusCode': campusCode,
        'storagePath': storagePath,
        'excludeHeaders': excludeHeaders,
        'examYear': examYear,
        'semester': semester,
        'dryRun': true,
      };
      if (pageRange != null && pageRange.length == 2) {
        payload['pageRange'] = pageRange;
      }
      final result = await _functions
          .httpsCallable('upload_timetable',
              options: HttpsCallableOptions(
                  timeout: AppDurations.uploadTimetableTimeout))
          .call(payload);
      final map = Map<String, dynamic>.from(result.data as Map);
      map.putIfAbsent('storagePath', () => storagePath);
      return TimetablePreview.fromMap(map);
    } catch (e) {
      deleteNow = true;
      _audit.error(action, 'Preview failed for $campusCode', e,
          {'campusCode': campusCode});
      rethrow;
    } finally {
      if (deleteNow) _storage.ref(storagePath).delete().ignore();
    }
  }

  Future<int> uploadTimetable({
    required String campusCode,
    required Uint8List fileBytes,
    required String fileName,
    List<String> excludeHeaders = const [],
    List<int>? pageRange,
    List<int>? calendarPageRange,
    int examYear = 2026,
    required int semester,
    bool force = false,
    String? existingStoragePath,
  }) async {
    const action = 'upload_timetable';
    final reusing = existingStoragePath != null && existingStoragePath.isNotEmpty;
    if (!reusing) _validatePdf(fileBytes, action);
    final storagePath = reusing
        ? existingStoragePath
        : await _uploadToStorage(fileBytes, 'timetable/$campusCode', fileName);
    try {
      final payload = <String, dynamic>{
        'campusCode': campusCode,
        'storagePath': storagePath,
        'excludeHeaders': excludeHeaders,
        // Shown to students as where the courses came from.
        'fileName': fileName,
      };
      if (pageRange != null && pageRange.length == 2) {
        payload['pageRange'] = pageRange;
      }
      // Optional: parse the booklet's academic-calendar page(s) in the same
      // pass and refresh this campus's calendar. Omitted → calendar untouched.
      if (calendarPageRange != null && calendarPageRange.length == 2) {
        payload['calendarPageRange'] = calendarPageRange;
      }
      payload['examYear'] = examYear;
      // Names the term for the course history and the calendar parse.
      payload['semester'] = semester;
      payload['calendarSemester'] = semester;
      // The admin's override of the backend's large-drop refusal.
      if (force) payload['force'] = true;
      final result =
          await _functions.httpsCallable('upload_timetable', options: HttpsCallableOptions(timeout: AppDurations.uploadTimetableTimeout)).call(payload);
      final uploaded = result.data['coursesUploaded'] as int;
      final calendarUploaded = (result.data['calendarEventsUploaded'] as int?) ?? 0;
      _audit.success(action, 'Uploaded $uploaded courses for $campusCode', {
        'campusCode': campusCode,
        'examYear': examYear,
        'term': result.data['term'],
        'historyRecorded': result.data['historyRecorded'],
        'calendarEvents': calendarUploaded,
      });
      return uploaded;
    } catch (e) {
      _audit.error(action, 'Upload failed for $campusCode', e,
          {'campusCode': campusCode});
      rethrow;
    } finally {
      _storage.ref(storagePath).delete().ignore();
    }
  }

  Future<int> uploadExamSeating({
    required String campusCode,
    required Uint8List fileBytes,
    required String fileName,
    List<String> excludeHeaders = const [],
  }) async {
    const action = 'upload_exam_seating';
    _validatePdf(fileBytes, action);
    final storagePath =
        await _uploadToStorage(fileBytes, 'exam_seating/$campusCode', fileName);
    try {
      final result =
          await _functions.httpsCallable('upload_exam_seating', options: HttpsCallableOptions(timeout: AppDurations.uploadExamSeatingTimeout)).call({
        'campusCode': campusCode,
        'storagePath': storagePath,
        'excludeHeaders': excludeHeaders,
      });
      final uploaded = result.data['examsUploaded'] as int;
      _audit.success(action, 'Uploaded $uploaded exams for $campusCode',
          {'campusCode': campusCode});
      return uploaded;
    } catch (e) {
      _audit.error(action, 'Upload failed for $campusCode', e,
          {'campusCode': campusCode});
      rethrow;
    } finally {
      _storage.ref(storagePath).delete().ignore();
    }
  }

  static Future<Map> _call(
    String name, {
    Map<String, dynamic>? data,
    Duration timeout = const Duration(minutes: 1),
  }) async {
    final result = await FirebaseFunctions.instanceFor(
          region: FirebaseConfig.functionsRegion,
        )
        .httpsCallable(name, options: HttpsCallableOptions(timeout: timeout))
        .call(data);
    return result.data as Map;
  }

  /// Everyone's names on the Credits page. Static, because that page is open to
  /// students and guests, who have no use for the rest of this class.
  static Future<List<Map>> getAdmins() async =>
      ((await _call('getAdmins'))['admins'] as List? ?? []).cast<Map>();

  /// Runs the weekly LMS and Bulletin check now. Returns what is new.
  static Future<List> checkUpstreamNow() async =>
      (await _call('check_upstream_now', timeout: const Duration(minutes: 5)))['added']
          as List? ??
      const [];

  static Future<Map> previewChangesNotice(String noticeId) => _call(
    'preview_changes_notice',
    data: {'noticeId': noticeId},
    timeout: const Duration(minutes: 2),
  );

  static Future<Map> applyChangesNotice(String noticeId, List<String> keys) =>
      _call(
        'apply_changes_notice',
        data: {'noticeId': noticeId, 'keys': keys},
        timeout: const Duration(minutes: 2),
      );

  static Future<Map> applySeatingNotice(String noticeId) => _call(
    'apply_seating_notice',
    data: {'noticeId': noticeId},
    timeout: const Duration(minutes: 5),
  );

  /// What went wrong with a changes notice, in words. A bare "internal" usually
  /// means the callable isn't deployed.
  static String describeNoticeError(Object e) {
    if (e is! FirebaseFunctionsException) return '$e';
    final message = e.message ?? '';
    if (e.code == 'internal' && (message.isEmpty || message == 'internal')) {
      return 'The server failed without saying why. If the timetable-changes '
          'functions were never deployed, run '
          '`firebase deploy --only functions:preview_changes_notice,'
          'functions:apply_changes_notice`; otherwise check their logs.';
    }
    return message.isEmpty ? e.code : message;
  }

  Future<Map<String, dynamic>> rebuildProfessorSchedules({
    Uint8List? profsJsonBytes,
    String campusCode = 'hyderabad',
    bool usePending = false,
  }) async {
    const action = 'rebuild_professor_schedules';
    final data = <String, dynamic>{
      'campusCode': campusCode,
      if (usePending) 'usePending': true,
    };
    if (profsJsonBytes != null) {
      data['profsJsonBase64'] = base64Encode(profsJsonBytes);
    }
    try {
      final result = await _functions
          .httpsCallable(
            'rebuildProfessorSchedules',
            // Longer than the function's own limit.
            options: HttpsCallableOptions(timeout: const Duration(minutes: 9)),
          )
          .call(data);
      final map = Map<String, dynamic>.from(result.data as Map);
      _audit.success(action, 'Rebuilt professor schedules for $campusCode',
          {'campusCode': campusCode, ...map});
      return map;
    } catch (e) {
      _audit.error(action, 'Rebuild failed for $campusCode', e,
          {'campusCode': campusCode});
      rethrow;
    }
  }

  Future<Map<String, dynamic>> archiveTimetables({
    required String academicYear,
    required int semester,
  }) async {
    const action = 'archive_timetables';
    try {
      final result = await _functions
          .httpsCallable(
            'archiveTimetables',
            options: HttpsCallableOptions(
              timeout: const Duration(minutes: 9),
            ),
          )
          .call({'academicYear': academicYear, 'semester': semester});
      final map = Map<String, dynamic>.from(result.data as Map);
      _audit.success(action, 'Archived $academicYear semester $semester',
          {'academicYear': academicYear, 'semester': semester});
      return map;
    } catch (e) {
      _audit.error(action, 'Archive failed for $academicYear semester $semester',
          e, {'academicYear': academicYear, 'semester': semester});
      rethrow;
    }
  }
}

/// What a booklet says about itself, to prefill the upload form.
class TimetableSuggestions {
  const TimetableSuggestions({
    this.pages,
    this.calendarPages,
    this.headers = const [],
  });

  factory TimetableSuggestions.fromMap(Map? map) {
    List<int>? range(Object? raw) =>
        raw is List && raw.length == 2
            ? [for (final n in raw) (n as num).toInt()]
            : null;
    return TimetableSuggestions(
      pages: range(map?['pageRange']),
      calendarPages: range(map?['calendarPageRange']),
      headers: [for (final h in map?['headers'] as List? ?? const []) '$h'],
    );
  }

  final List<int>? pages;
  final List<int>? calendarPages;
  final List<String> headers;
}

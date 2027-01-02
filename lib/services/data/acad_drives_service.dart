import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import '../../constants/app_constants.dart';
import '../../models/acad_file.dart';
import 'admin_audit_logger.dart';
import 'auth_service.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';

class AcadDrivesService {
  static final AcadDrivesService _instance = AcadDrivesService._();
  factory AcadDrivesService() => _instance;
  AcadDrivesService._();

  FirebaseFirestore get _firestore => firestoreForTest ?? FirebaseFirestore.instance;

  /// Test seam: an in-memory Firestore.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;
  final LocalCacheService _localCache = LocalCacheService();

  static const _cacheKey = 'acad_drives_index';

  /// The worker's signed link token (X-File-Token), added to file URLs:
  /// files open in a new tab, which can't send the sign-in header.
  static String? get fileToken => _fileToken;
  static int _session = 0;
  static void _checkSession(int session) {
    if (session != _session) throw StateError('Session ended');
  }

  static String? _fileToken;
  static DateTime? _fileTokenAt;
  static set fileToken(String? token) {
    _fileToken = token;
    _fileTokenAt = token == null ? null : clock();
  }

  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  /// The worker accepts a token for 24 hours (FILE_TOKEN_HOURS).
  static bool get hasFreshToken =>
      _fileTokenAt != null &&
      clock().difference(_fileTokenAt!) < const Duration(hours: 20);

  /// [url] as it can be opened now. Added only here: a token stored with the
  /// file would be too old in a tab left open for a day.
  static String withToken(String url) =>
      fileToken == null || !url.startsWith('${AppUrls.acadDrivesBase}/')
          ? url
          : '$url?t=${Uri.encodeQueryComponent(fileToken!)}';

  Future<void> ensureFileToken() async {
    if (!hasFreshToken) await _refreshFileToken();
  }

  /// GET from the Acad Drives worker with the user's Firebase ID token.
  static Future<http.Response> authedGet(Uri uri, Duration timeout) async {
    final session = _session;
    String? idToken;
    try {
      idToken = await AuthService().currentUser?.getIdToken();
    } catch (_) {
      // Firebase not up (tests, early startup): the worker answers 401.
    }
    _checkSession(session);
    final response = await http.get(uri, headers: {
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    }).timeout(timeout);
    _checkSession(session);
    final token = response.headers['x-file-token'];
    if (token != null) fileToken = token;
    return response;
  }
  List<AcadCourse>? _allCoursesCache;
  final Map<String, AcadCourseFiles> _filesCache = {};

  CollectionReference<Map<String, dynamic>> get _filesRef =>
      _firestore.collection(FirestoreCollections.acadDrivesFiles);

  CollectionReference<Map<String, dynamic>> get _submissionsRef =>
      _firestore.collection(FirestoreCollections.acadDrivesSubmissions);

  /// Saved copies are only for when the Worker can't be reached.
  static const _offlineCopyHours = 24 * 60;

  /// When the crawler built the index in use. A course's saved files are good
  /// while it stays the same.
  String? _version;
  Future<List<AcadCourse>>? _indexLoad;

  /// Every course with files, from the crawler's `build-index`. Fetched on each
  /// visit, so a reload shows what the crawler last found.
  Future<List<AcadCourse>> fetchAllCoursesData({bool refresh = false}) {
    if (!refresh && _allCoursesCache != null) {
      return Future.value(_allCoursesCache!);
    }
    final session = _session;
    return _indexLoad ??= _fetchIndex(refresh, session).whenComplete(() {
      if (session == _session) _indexLoad = null;
    });
  }

  Future<List<AcadCourse>> _fetchIndex(bool refresh, int session) async {
    try {
      final response = await authedGet(
        // The Worker says no-store, so a fixed address is never answered from
        // the browser, and permission to ask is granted once a day.
        Uri.parse(AppUrls.acadDrivesIndexUrl),
        const Duration(seconds: 20),
      );
      _checkSession(session);
      if (response.statusCode != 200) {
        throw Exception('Course index unavailable (${response.statusCode})');
      }
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final courses = (body['courses'] as List).cast<Map<String, dynamic>>();
      final version = body['updatedAt'] as String?;
      if (version != _version) {
        // Courses opened earlier are from the old build.
        _version = version;
        _filesCache.clear();
        _wordsCache.clear();
      }
      await _localCache.write(_cacheKey, courses);
      _checkSession(session);
      return _allCoursesCache = courses.map(AcadCourse.fromJson).toList();
    } catch (_) {
      // Someone who pressed refresh is told it failed.
      if (refresh || session != _session) rethrow;
      final saved = await _localCache.read(
        _cacheKey,
        maxAgeHours: _offlineCopyHours,
      );
      if (saved == null || session != _session) rethrow;
      return _allCoursesCache = saved.map(AcadCourse.fromJson).toList();
    }
  }

  /// The biggest course is 1.3 million characters. Nothing ever removed these,
  /// so a few big courses filled the browser and nothing else could be saved.
  static const _savedFilesMost = 1500000;

  /// Makes room for [coming] characters more. Run at startup too, for browsers
  /// that filled up before there was a limit.
  Future<void> trimSavedFiles({int coming = 0}) =>
      _localCache.trim('acad_shard_', most: _savedFilesMost - coming);

  void forgetAccount() {
    _session++;
    fileToken = null;
    _indexLoad = null;
    _allCoursesCache = null;
    _version = null;
    _filesCache.clear();
    _wordsCache.clear();
  }

  /// Must match `shardKey` in scripts/acad-drives/acad-drive-master.js.
  static Uri shardUrl(String courseCode) {
    final id = courseCode.replaceAll(RegExp(r'\s+'), '_').replaceAll('/', '-');
    return Uri.parse(
      '${AppUrls.acadDrivesBase}/tabulr_meta/acad-drives/files/${Uri.encodeComponent(id)}.json',
    );
  }

  /// [url] with the index's version, so a rebuilt file is never answered from
  /// the browser's five-minute copy.
  Uri _versioned(Uri url) =>
      _version == null ? url : url.replace(queryParameters: {'v': _version!});

  /// All of a course's files in one read. The saved copy is used while the
  /// index hasn't been rebuilt since, which saves Worker requests.
  Future<AcadCourseFiles> fetchCourseFiles(
    String courseCode, {
    bool refresh = false,
  }) async {
    final session = _session;
    final cacheKey = 'acad_shard_${courseCode.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}';
    if (!refresh && _filesCache[courseCode] != null) {
      return _filesCache[courseCode]!;
    }
    try {
      await fetchAllCoursesData(refresh: refresh);
    } catch (_) {
      // Without the index the files may still load.
    }
    _checkSession(session);
    final version = _version;
    final saved =
        refresh
            ? null
            : (await _localCache.read(
              cacheKey,
              maxAgeHours: _offlineCopyHours,
            ))?.firstOrNull;
    _checkSession(session);
    // No version means the index couldn't be reached: the saved copy will do.
    if (saved != null && (version == null || saved['_version'] == version)) {
      await ensureFileToken();
      _checkSession(session);
      return _filesCache[courseCode] = _parseShardBody(saved);
    }
    final response = await authedGet(
      _versioned(shardUrl(courseCode)),
      const Duration(seconds: 30),
    );
    _checkSession(session);
    if (response.statusCode == 404) {
      return const AcadCourseFiles(files: [], driveLinks: {});
    }
    if (response.statusCode != 200) {
      throw Exception('Course files unavailable (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final size = LocalCacheService.weight(response.body);
    if (size <= _savedFilesMost) {
      await trimSavedFiles(coming: size);
      await _localCache.write(cacheKey, [
        {...body, '_version': version},
      ]);
      _checkSession(session);
    }
    final files = _parseShardBody(body);
    // The index may have been rebuilt while this was loading.
    if (version == _version) _filesCache[courseCode] = files;
    return files;
  }

  final Map<String, AcadCourseWords> _wordsCache = {};

  /// What a course's files say inside, fetched only when someone searches it.
  /// Courses without one, and failures, search names alone.
  Future<AcadCourseWords> fetchCourseWords(String courseCode) async {
    final session = _session;
    if (_wordsCache[courseCode] case final words?) return words;
    final uri = Uri.parse(
      shardUrl(courseCode).toString().replaceFirst('/files/', '/words/'),
    );
    final version = _version;
    final response = await authedGet(_versioned(uri), const Duration(seconds: 30));
    _checkSession(session);
    if (response.statusCode != 200 && response.statusCode != 404) {
      throw Exception('Course words unavailable (${response.statusCode})');
    }
    final words =
        response.statusCode == 404
            ? const AcadCourseWords([], {})
            : AcadCourseWords.fromJson(
              jsonDecode(response.body) as Map<String, dynamic>,
            );
    if (version == _version) _wordsCache[courseCode] = words;
    return words;
  }

  AcadCourseFiles _parseShardBody(Map<String, dynamic> body) {
    final drives = (body['drives'] as Map?)?.cast<String, dynamic>() ?? {};
    return AcadCourseFiles(
      files: [
        for (final f in (body['files'] as List? ?? const []))
          AcadFile.fromJson(
            normalizeFile(
              Map<String, dynamic>.from(f as Map),
              drives[f['driveName']] as Map?,
            ),
          ),
      ],
      driveLinks: {
        for (final e in drives.entries)
          if ((e.value as Map)['link'] is String)
            e.key: (e.value as Map)['link'] as String,
      },
    );
  }

  Future<void> _refreshFileToken() async {
    try {
      await authedGet(
        Uri.parse('${AppUrls.acadDrivesBase}/tabulr_meta/token'),
        const Duration(seconds: 10),
      );
    } catch (_) {
      // Fallback: keep whatever token there is; callers can still fetch metadata.
    }
  }

  /// Puts back what shards leave out, and rebuilds `url` from `storagePath`
  /// for Firestore docs too, so every file is served from [AppUrls.acadDrivesBase].
  static Map<String, dynamic> normalizeFile(
    Map<String, dynamic> file, [
    Map? drive,
  ]) {
    final storagePath = file['storagePath'];
    if (storagePath is String && storagePath.isNotEmpty) {
      file['url'] = '${AppUrls.acadDrivesBase}/$storagePath';
    }
    final driveFileId = file['driveFileId'];
    if (file['folderMetadata'] == null && driveFileId is String) {
      file['folderMetadata'] = {
        'drive_link': 'https://drive.google.com/file/d/$driveFileId/view',
      };
    }
    file['contributor'] ??= drive?['contributor'];
    return file;
  }

  Future<List<AcadFile>> fetchFilesByIds(Set<String> fileIds) async {
    if (fileIds.isEmpty) return [];
    // A session that only read the cached index has no link token yet.
    await ensureFileToken();
    if (fileToken == null) await fetchAllCoursesData(refresh: true);
    // One get per id: the rules refuse queries here, which would let anyone
    // page through every file.
    final docs = await Future.wait([
      for (final id in fileIds)
        _filesRef.doc(id).read().then<DocumentSnapshot<Map<String, dynamic>>?>(
          (doc) => doc,
          // A file taken down for holding students' marks: drop that bookmark,
          // keep the rest.
          onError: (Object e, StackTrace s) =>
              e is FirebaseException && e.code == 'permission-denied'
                  ? null
                  : Error.throwWithStackTrace(e, s),
        ),
    ]);
    return [
      for (final doc in docs.nonNulls)
        if (doc.data() case final data? when data['duplicateOf'] != 'private')
          AcadFile.fromJson(
            normalizeFile({
              'id': doc.id,
              ...data,
              if (data['uploadedAt'] case final Timestamp t)
                'uploadedAt': t.toDate().toIso8601String(),
            }),
          ),
    ];
  }

  /// A student's report that a file is misfiled or broken (see firestore.rules).
  Future<void> reportFile(Map<String, dynamic> data) => _send(
    _firestore.collection(FirestoreCollections.acadDrivesReports),
    {...data, 'reportedAt': FieldValue.serverTimestamp()},
  );

  Map<String, Map<String, dynamic>>? _fixes;

  /// Lays every admin correction over [files], for the admin who made them:
  /// students get them from the next index build. Admins only, by the rules.
  Future<void> applyTagFixes(List<AcadFile> files) async {
    final fixes = _fixes ??= {
      for (final d in (await _firestore
              .collection(FirestoreCollections.acadDrivesOverrides)
              .read())
          .docs)
        d.id: d.data(),
    };
    for (final f in files) {
      if (fixes[f.id] case final fix?) f.applyTags(fix);
    }
  }

  /// Saves an admin's tags for one file. They outlive every later crawl.
  Future<void> saveFileTags(String fileId, Map<String, dynamic> tags) async {
    await _firestore
        .collection(FirestoreCollections.acadDrivesOverrides)
        .doc(fileId)
        .set({
      ...tags,
      'updatedBy': AuthService().userEmail,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    _fixes?[fileId] = tags;
    AdminAuditLogger().success('acad_drive_retag', fileId, tags);
  }

  /// A transaction because a plain write waits for the connection instead of
  /// failing, and would then arrive as well as the student's second try.
  Future<void> _send(
    CollectionReference<Map<String, dynamic>> to,
    Map<String, dynamic> data,
  ) {
    // Named once, so sending it again does not make a second one.
    final ref = to.doc();
    return _firestore
        .runTransaction((tx) async => tx.set(ref, data))
        .timeout(AppDurations.saveTimeout);
  }

  Future<void> submitDriveLink(Map<String, dynamic> data) => _send(
    _submissionsRef,
    {...data, 'submittedAt': FieldValue.serverTimestamp()},
  );

  /// Unreviewed submissions, oldest first so the queue drains in order.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> pendingSubmissions() {
    return _submissionsRef.where('status', isEqualTo: 'pending').snapshots().map((s) {
      final docs = s.docs.toList();
      int at(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
          (d.data()['submittedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      docs.sort((a, b) => at(a).compareTo(at(b)));
      return docs;
    });
  }

  /// Adds the drive to the crawler's registry and closes the submission. [name]
  /// is its R2 folder, so returns false and writes nothing if it is taken.
  Future<bool> approveSubmission(
    QueryDocumentSnapshot<Map<String, dynamic>> submission, {
    required String name,
  }) async {
    final sourceRef = _firestore
        .collection(FirestoreCollections.acadDrivesSources)
        .doc(name.replaceAll('/', '-').trim());
    if ((await sourceRef.read()).exists) return false;

    final data = submission.data();
    final reviewer = AuthService().userEmail;
    final batch = _firestore.batch()
      ..set(sourceRef, {
        'name': name.trim(),
        'driveLink': data['driveLink'],
        'contributor': data['contributorName'],
        if (data['courseCode'] != null) 'courseCode': data['courseCode'],
        'submissionId': submission.id,
        'addedBy': reviewer,
        'addedAt': FieldValue.serverTimestamp(),
      })
      ..update(submission.reference, {
        'status': 'approved',
        'reviewedBy': reviewer,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
    await batch.commit();
    AdminAuditLogger().success('acad_drive_approve', name, {'link': data['driveLink']});
    return true;
  }

  Future<void> rejectSubmission(DocumentReference<Map<String, dynamic>> ref) async {
    await ref.update({
      'status': 'rejected',
      'reviewedBy': AuthService().userEmail,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    AdminAuditLogger().success('acad_drive_reject', ref.id);
  }

  /// Open student reports of broken or misfiled Acad Drives files, oldest first.
  Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>> openReports() {
    return _firestore
        .collection(FirestoreCollections.acadDrivesReports)
        .where('status', isEqualTo: 'open')
        .snapshots()
        .map((s) {
      final docs = s.docs.toList();
      int at(QueryDocumentSnapshot<Map<String, dynamic>> d) =>
          (d.data()['reportedAt'] as Timestamp?)?.millisecondsSinceEpoch ?? 0;
      docs.sort((a, b) => at(a).compareTo(at(b)));
      return docs;
    });
  }

  Future<void> resolveReport(
    DocumentReference<Map<String, dynamic>> ref, {
    required String status, // 'fixed' or 'dismissed'
  }) async {
    await ref.update({
      'status': status,
      'reviewedBy': AuthService().userEmail,
      'reviewedAt': FieldValue.serverTimestamp(),
    });
    AdminAuditLogger().success('acad_drive_report_$status', ref.id);
  }
}

/// One course's files and the Drive folder link of each source drive.
class AcadCourseFiles {
  final List<AcadFile> files;
  final Map<String, String> driveLinks;
  const AcadCourseFiles({required this.files, required this.driveLinks});
}

/// Which of a course's files hold a word. Built by scripts/acad-drives/library.js.
class AcadCourseWords {
  const AcadCourseWords(this._files, this._words);

  factory AcadCourseWords.fromJson(Map<String, dynamic> json) =>
      AcadCourseWords(
        (json['files'] as List).cast<String>(),
        json['words'] as Map<String, dynamic>,
      );

  final List<String> _files;

  /// Word to the gaps between the numbers of the files that hold it.
  final Map<String, dynamic> _words;

  /// Ids of the files that hold every word of [query], each matched from its
  /// start, so "integra" finds "integration".
  Set<String> search(String query) {
    final wanted =
        query
            .toLowerCase()
            .split(RegExp(r'[^a-z0-9+#]+'))
            .where((w) => w.length >= 3)
            .toSet();
    if (wanted.isEmpty) return const {};
    Set<int>? found;
    for (final want in wanted) {
      final files = <int>{};
      for (final MapEntry(:key, :value) in _words.entries) {
        if (!key.startsWith(want)) continue;
        var at = 0;
        for (final gap in value as List) {
          files.add(at += gap as int);
        }
      }
      found = found == null ? files : found.intersection(files);
      if (found.isEmpty) return const {};
    }
    return {for (final i in found!) _files[i]};
  }
}

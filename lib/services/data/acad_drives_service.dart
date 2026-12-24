import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import '../../constants/app_constants.dart';
import 'admin_audit_logger.dart';
import 'auth_service.dart';
import 'local_cache_service.dart';
import 'server_reads.dart';

class AcadDrivesService {
  static final AcadDrivesService _instance = AcadDrivesService._();
  factory AcadDrivesService() => _instance;
  AcadDrivesService._();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;
  final LocalCacheService _localCache = LocalCacheService();

  static const _cacheKey = 'acad_drives_index';

  /// The worker's signed link token (X-File-Token), added to file URLs:
  /// files open in a new tab, which can't send the sign-in header.
  static String? fileToken;

  /// GET from the Acad Drives worker with the user's Firebase ID token.
  static Future<http.Response> authedGet(Uri uri, Duration timeout) async {
    String? idToken;
    try {
      idToken = await AuthService().currentUser?.getIdToken();
    } catch (_) {
      // Firebase not up (tests, early startup): the worker answers 401.
    }
    final response = await http.get(uri, headers: {
      if (idToken != null) 'Authorization': 'Bearer $idToken',
    }).timeout(timeout);
    final token = response.headers['x-file-token'];
    if (token != null) fileToken = token;
    return response;
  }
  List<Map<String, dynamic>>? _allCoursesCache;
  final Map<String, AcadCourseFiles> _filesCache = {};

  CollectionReference<Map<String, dynamic>> get _filesRef =>
      _firestore.collection(FirestoreCollections.acadDrivesFiles);

  CollectionReference<Map<String, dynamic>> get _submissionsRef =>
      _firestore.collection(FirestoreCollections.acadDrivesSubmissions);

  /// How long the cached course index is served without refetching.
  static const _indexCacheHours = 6;

  /// Every course with files: `{code, fileCount, driveCount, pyq?}`, where
  /// `pyq` is `[count, firstYear?, lastYear?]`. Built by the crawler's
  /// `build-index`.
  Future<List<Map<String, dynamic>>> fetchAllCoursesData({bool refresh = false}) async {
    if (!refresh) {
      if (_allCoursesCache != null) return _allCoursesCache!;
      final cached =
          await _localCache.read(_cacheKey, maxAgeHours: _indexCacheHours);
      if (cached != null) return _allCoursesCache = cached;
    }
    final response = await authedGet(
      Uri.parse(AppUrls.acadDrivesIndexUrl),
      const Duration(seconds: 20),
    );
    if (response.statusCode != 200) {
      throw Exception('Course index unavailable (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    final courses = [
      for (final e in body['courses'] as List)
        {
          'code': e['code'],
          'fileCount': e['fileCount'] ?? 0,
          'driveCount': e['driveCount'] ?? 0,
          if (e['pyq'] is List) 'pyq': e['pyq'],
          // Other codes with exactly the same files (cross-listings, old codes).
          if (e['aliases'] is List) 'aliases': e['aliases'],
        },
    ];
    await _localCache.write(_cacheKey, courses);
    return _allCoursesCache = courses;
  }

  /// Must match `shardKey` in scripts/acad-drives/acad-drive-master.js.
  static Uri shardUrl(String courseCode) {
    final id = courseCode.replaceAll(RegExp(r'\s+'), '_').replaceAll('/', '-');
    return Uri.parse(
      '${AppUrls.acadDrivesBase}/tabulr_meta/acad-drives/files/${Uri.encodeComponent(id)}.json',
    );
  }

  /// All of a course's files in one CDN read, cached on disk for 6 hours so
  /// reopening a course across reloads avoids spending Worker daily requests.
  Future<AcadCourseFiles> fetchCourseFiles(
    String courseCode, {
    bool refresh = false,
  }) async {
    final cacheKey = 'acad_shard_${courseCode.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}';
    if (!refresh) {
      if (_filesCache[courseCode] != null) return _filesCache[courseCode]!;
      final cached = await _localCache.read(cacheKey, maxAgeHours: _indexCacheHours);
      if (cached != null && cached.isNotEmpty) {
        final body = cached.first;
        if (fileToken == null) {
          await _refreshFileToken();
        }
        return _filesCache[courseCode] = _parseShardBody(body);
      }
    }
    final response =
        await authedGet(shardUrl(courseCode), const Duration(seconds: 30));
    if (response.statusCode == 404) {
      return const AcadCourseFiles(files: [], driveLinks: {});
    }
    if (response.statusCode != 200) {
      throw Exception('Course files unavailable (${response.statusCode})');
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    await _localCache.write(cacheKey, [body]);
    return _filesCache[courseCode] = _parseShardBody(body);
  }

  final Map<String, AcadCourseWords> _wordsCache = {};

  /// What a course's files say inside, fetched only when someone searches it.
  /// Courses without one, and failures, search names alone.
  Future<AcadCourseWords> fetchCourseWords(String courseCode) async {
    if (_wordsCache[courseCode] case final words?) return words;
    final uri = Uri.parse(
      shardUrl(courseCode).toString().replaceFirst('/files/', '/words/'),
    );
    final response = await authedGet(uri, const Duration(seconds: 30));
    if (response.statusCode != 200 && response.statusCode != 404) {
      throw Exception('Course words unavailable (${response.statusCode})');
    }
    return _wordsCache[courseCode] =
        response.statusCode == 404
            ? const AcadCourseWords([], {})
            : AcadCourseWords.fromJson(
              jsonDecode(response.body) as Map<String, dynamic>,
            );
  }

  AcadCourseFiles _parseShardBody(Map<String, dynamic> body) {
    final drives = (body['drives'] as Map?)?.cast<String, dynamic>() ?? {};
    return AcadCourseFiles(
      files: [
        for (final f in (body['files'] as List? ?? const []))
          normalizeFile(
            Map<String, dynamic>.from(f as Map),
            drives[f['driveName']] as Map?,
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
      // Fallback: leave fileToken null; callers can still fetch metadata.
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
      file['url'] = '${AppUrls.acadDrivesBase}/$storagePath'
          '${fileToken == null ? '' : '?t=${Uri.encodeQueryComponent(fileToken!)}'}';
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

  Future<List<Map<String, dynamic>>> fetchFilesByIds(Set<String> fileIds) async {
    if (fileIds.isEmpty) return [];
    // A session that only read the cached index has no link token yet.
    if (fileToken == null) await _refreshFileToken();
    if (fileToken == null) await fetchAllCoursesData(refresh: true);
    // One get per id: the rules refuse queries here, which would let anyone
    // page through every file.
    final docs = await Future.wait([for (final id in fileIds) _filesRef.doc(id).read()]);
    return [
      for (final doc in docs)
        // Marks lists taken out of Acad Drives stay out of bookmarks too.
        if (doc.data() case final data? when data['duplicateOf'] != 'private')
          normalizeFile({'id': doc.id, ...data}),
    ];
  }

  /// A student's report that a file is misfiled or broken (see firestore.rules).
  Future<void> reportFile(Map<String, dynamic> data) =>
      _firestore.collection(FirestoreCollections.acadDrivesReports).add(data);

  Map<String, Map<String, dynamic>>? _fixes;

  /// Lays every admin correction over [files], for the admin who made them:
  /// students get them from the next index build. Admins only, by the rules.
  Future<void> applyTagFixes(List<Map<String, dynamic>> files) async {
    final fixes = _fixes ??= {
      for (final d in (await _firestore
              .collection(FirestoreCollections.acadDrivesOverrides)
              .read())
          .docs)
        d.id: d.data(),
    };
    for (final f in files) {
      if (fixes[f['id']] case final fix?) applyTags(f, fix);
    }
  }

  /// Mirrors applyOverride in scripts/acad-drives/acad-drive-master.js.
  static void applyTags(Map<String, dynamic> file, Map<String, dynamic> tags) {
    for (final k in const [
      'resource_type', 'exam', 'acad_year', 'semester', 'course_codes', 'tags',
    ]) {
      if (tags.containsKey(k)) file[k] = tags[k];
    }
    // `year` is only a fallback for when the term isn't known.
    if (tags.containsKey('acad_year')) file['year'] = null;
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

  Future<void> submitDriveLink(Map<String, dynamic> data) {
    return _submissionsRef.add(data);
  }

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
  final List<Map<String, dynamic>> files;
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

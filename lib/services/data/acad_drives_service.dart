import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import '../../constants/app_constants.dart';
import 'admin_audit_logger.dart';
import 'auth_service.dart';
import 'local_cache_service.dart';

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

  /// How long the on-disk course index may be served without refetching.
  ///
  /// The index is a CDN file, so judging staleness by a Firestore marker would
  /// add back the reads it exists to avoid. A short TTL is the cheap
  /// equivalent: newly synced drives show up within hours, not days.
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

  /// All of a course's files in one CDN read, so opening a course costs no
  /// Firestore reads however many files it has.
  Future<AcadCourseFiles> fetchCourseFiles(
    String courseCode, {
    bool refresh = false,
  }) async {
    if (!refresh && _filesCache[courseCode] != null) {
      return _filesCache[courseCode]!;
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
    final drives = (body['drives'] as Map?)?.cast<String, dynamic>() ?? {};
    final result = AcadCourseFiles(
      files: [
        for (final f in body['files'] as List)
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
    return _filesCache[courseCode] = result;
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
    // These come from Firestore, not a shard, so a session that only read
    // the cached index has no link token yet.
    if (fileToken == null) await fetchAllCoursesData(refresh: true);
    final idList = fileIds.toList();
    final snapshots = await Future.wait([
      for (var i = 0; i < idList.length; i += 30)
        _filesRef
            .where(
              FieldPath.documentId,
              whereIn: idList.sublist(i, (i + 30).clamp(0, idList.length)),
            )
            .get(),
    ]);
    return [
      for (final snapshot in snapshots)
        for (final doc in snapshot.docs)
          normalizeFile({'id': doc.id, ...doc.data()}),
    ];
  }

  /// A student's report that a file is misfiled or broken (see firestore.rules).
  Future<void> reportFile(Map<String, dynamic> data) =>
      _firestore.collection(FirestoreCollections.acadDrivesReports).add(data);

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

  /// Adds the drive to the crawler's registry (`acad_drives_sources`) and
  /// closes the submission in one batch. [name] becomes the drive's folder in
  /// R2 and its identity in every file doc, so it must not collide.
  /// Returns false, writing nothing, if a drive with that name already exists.
  Future<bool> approveSubmission(
    QueryDocumentSnapshot<Map<String, dynamic>> submission, {
    required String name,
  }) async {
    final sourceRef = _firestore
        .collection(FirestoreCollections.acadDrivesSources)
        .doc(name.replaceAll('/', '-').trim());
    if ((await sourceRef.get()).exists) return false;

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
}

/// One course's files and the Drive folder link of each source drive.
class AcadCourseFiles {
  final List<Map<String, dynamic>> files;
  final Map<String, String> driveLinks;
  const AcadCourseFiles({required this.files, required this.driveLinks});
}

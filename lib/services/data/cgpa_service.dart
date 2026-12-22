import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:http/http.dart' as http;
import '../../models/cgpa_data.dart';
import '../core/account_scoped_cache.dart';
import 'auth_service.dart';
import 'courses_master_service.dart';
import '../ui/secure_logger.dart';
import '../../constants/app_constants.dart';

class CGPAService {
  static final CGPAService _instance = CGPAService._internal();
  factory CGPAService() => _instance;
  CGPAService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();

  static const List<String> defaultSemesters = SemesterConstants.all;
  static final List<String> normalGrades = GradeConstants.normalWithReports;
  static const List<String> atcGrades = GradeConstants.atc;

  Future<String> _getIdToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('Not authenticated');
    final token = await user.getIdToken();
    if (token == null) throw Exception('Failed to get ID token');
    return token;
  }

  /// One round trip to the encryption worker, retried once on a transport
  /// failure. Encrypt/decrypt have no side effects, so a retry is safe; an
  /// HTTP error from the worker is not retried (it would just fail again).
  ///
  /// Why: the first save after a while spent editing could fail with no request
  /// ever reaching the worker (2026-11-30: worker logged only 200s, Firestore no
  /// denies, yet "Failed to save semester" on the first click and the re-click
  /// worked). An idle connection can go stale, and a browser does not resend a
  /// POST that dies on one.
  Future<Map<String, dynamic>> _callWorker(Map<String, dynamic> body) async {
    final response = await sendWithOneRetry(
      () async {
        final token = await _getIdToken();
        return http.post(
          Uri.parse(AppUrls.cgpaEncryptionWorker),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        );
      },
      onRetry: (e) => SecureLogger.warning(
        'CGPA',
        'Encryption worker unreachable, retrying',
        {'action': body['action'], 'error': e.toString()},
      ),
    );
    if (response.statusCode != 200) {
      throw Exception(
        '${body['action']} failed: ${response.statusCode} ${response.body}',
      );
    }
    return jsonDecode(response.body) as Map<String, dynamic>;
  }

  Future<String> _encryptData(String data) async =>
      (await _callWorker({'action': 'encrypt', 'data': data}))['result']
          as String;

  Future<String> _decryptData(String encryptedData) async =>
      (await _callWorker({'action': 'decrypt', 'data': encryptedData}))['result']
          as String;

  /// Encrypts several payloads in one request. Unlike [_decryptBatch] a partial
  /// failure throws — writing a semester with no ciphertext would drop grades.
  Future<List<String>> _encryptBatch(List<String> payloads) async {
    if (payloads.isEmpty) return const [];
    final results =
        (await _callWorker({'action': 'encryptBatch', 'items': payloads}))['results']
            as List;
    return results.map<String>((r) {
      final entry = r as Map<String, dynamic>;
      if (entry['ok'] != true) throw Exception('Encryption failed for one item');
      return entry['result'] as String;
    }).toList();
  }

  /// Decrypts several blobs in one request, rather than one round trip per
  /// semester before the CGPA screen can render. The worker keys on the
  /// caller's own id, so a batch can only hold the caller's own data.
  ///
  /// Aligned positionally with [blobs]; null where that blob failed, so one
  /// unreadable semester doesn't lose the rest.
  Future<List<String?>> _decryptBatch(List<String> blobs) async {
    if (blobs.isEmpty) return const [];
    final results =
        (await _callWorker({'action': 'decryptBatch', 'items': blobs}))['results']
            as List;
    return results.map<String?>((r) {
      final entry = r as Map<String, dynamic>;
      return entry['ok'] == true ? entry['result'] as String : null;
    }).toList();
  }

  /// Where a record's semesters live: the main record keeps its original
  /// path, so data saved before profiles existed needs no migration.
  CollectionReference<Map<String, dynamic>> _semestersOf(
    String uid,
    String? profileId,
  ) {
    final user = _firestore.collection(FirestoreCollections.users).doc(uid);
    return profileId == null
        ? user.collection(FirestoreCollections.cgpaSemesters)
        : user
            .collection(FirestoreCollections.cgpaProfiles)
            .doc(profileId)
            .collection(FirestoreCollections.cgpaSemesters);
  }

  CollectionReference<Map<String, dynamic>> _profilesOf(String uid) => _firestore
      .collection(FirestoreCollections.users)
      .doc(uid)
      .collection(FirestoreCollections.cgpaProfiles);

  /// The account's extra records, oldest first. The main record is not listed.
  Future<List<CgpaProfile>> listProfiles() async {
    final uid = _authService.userDocId;
    if (uid == null) return const [];
    try {
      final snap = await _profilesOf(uid).orderBy('createdAt').get();
      return [
        for (final d in snap.docs)
          (id: d.id, name: d.data()['name'] as String? ?? 'Untitled'),
      ];
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to list CGPA profiles', e);
      return const [];
    }
  }

  Future<String?> createProfile(String name) async {
    final uid = _authService.userDocId;
    if (uid == null) return null;
    try {
      final ref = await _profilesOf(uid).add({
        'name': name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to create CGPA profile', e);
      return null;
    }
  }

  Future<bool> renameProfile(String profileId, String name) async {
    final uid = _authService.userDocId;
    if (uid == null) return false;
    try {
      await _profilesOf(uid).doc(profileId).update({'name': name});
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to rename CGPA profile', e);
      return false;
    }
  }

  /// Deletes the profile and every semester in it. Firestore does not cascade
  /// to subcollections, so the semesters go first, in the same batch.
  Future<bool> deleteProfile(String profileId) async {
    final uid = _authService.userDocId;
    if (uid == null) return false;
    try {
      final semesters = await _semestersOf(uid, profileId).get();
      final batch = _firestore.batch();
      for (final d in semesters.docs) {
        batch.delete(d.reference);
      }
      batch.delete(_profilesOf(uid).doc(profileId));
      await batch.commit();
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to delete CGPA profile', e);
      return false;
    }
  }

  // Save semester data to Firestore (encrypted)
  Future<bool> saveSemesterData(
    String semesterName,
    SemesterData semesterData, {
    String? profileId,
  }) async {
    invalidateCache();
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        SecureLogger.warning('CGPA', 'Save semester data operation attempted without authentication');
        return false;
      }

      // Convert semester data to JSON
      final jsonData = jsonEncode(semesterData.toJson());

      // Encrypt the data
      final encryptedData = await _encryptData(jsonData);

      final docRef =
          _semestersOf(_authService.userDocId!, profileId).doc(semesterName);

      await docRef.set({
        'encryptedData': encryptedData,
        'encryptionVersion': 2,
        'lastUpdated': FieldValue.serverTimestamp(),
      });

      SecureLogger.dataOperation('save', 'semester_data', true, {'semesterName': semesterName});
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to save semester data', e);
      return false;
    }
  }

  Future<bool> saveAllSemesters(
    Map<String, SemesterData> semesters, {
    String? profileId,
  }) async {
    invalidateCache();
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) return false;

      final batch = _firestore.batch();
      final colRef = _semestersOf(_authService.userDocId!, profileId);

      // One request for every semester. This was already parallel, so latency
      // was fine, but it spent one worker invocation per semester.
      final entries = semesters.entries.toList();
      final ciphertexts = await _encryptBatch(
        entries.map((e) => jsonEncode(e.value.toJson())).toList(),
      );

      for (var i = 0; i < entries.length; i++) {
        batch.set(colRef.doc(entries[i].key), {
          'encryptedData': ciphertexts[i],
          'encryptionVersion': 2,
          'lastUpdated': FieldValue.serverTimestamp(),
        });
      }

      await batch.commit();
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to batch save semesters', e);
      return false;
    }
  }

  // Load semester data from Firestore (decrypted)
  Future<SemesterData?> loadSemesterData(String semesterName) async {
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        SecureLogger.warning('CGPA', 'Load semester data operation attempted without authentication');
        return null;
      }

      final docRef = _firestore
          .collection(FirestoreCollections.users)
          .doc(_authService.userDocId!)
          .collection(FirestoreCollections.cgpaSemesters)
          .doc(semesterName);

      final doc = await docRef.get();

      if (!doc.exists) {
        SecureLogger.info('CGPA', 'No saved data found for semester', {'semesterName': semesterName});
        return null;
      }

      final data = doc.data();
      if (data == null || !data.containsKey('encryptedData')) {
        SecureLogger.warning('CGPA', 'No encrypted data found in document');
        return null;
      }

      // Decrypt the data
      final decryptedData = await _decryptData(
        data['encryptedData'] as String,
      );

      // Parse JSON
      final jsonData = jsonDecode(decryptedData) as Map<String, dynamic>;

      return SemesterData.fromJson(jsonData);
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to load semester data', e);
      return null;
    }
  }

  final AccountScopedCache<CGPAData> _cachedData =
      AccountScopedCache<CGPAData>();

  void invalidateCache() => _cachedData.clear();

  Future<void> prefetch() async {
    try {
      await loadAllCGPAData();
    } catch (_) {
      // Logged there; the screen that needs the record loads it again.
    }
  }

  /// [data] with a 2026-batch record's units turned into credit hours. Done on
  /// every load rather than saved back, so it can't half-apply to a record.
  Future<CGPAData> _inCreditHours(CGPAData data) async {
    if (!data.needsCreditHours) return data;
    try {
      final master = CoursesMasterService();
      await master.loadForCampus();
      return data.restatedInHours((code) => master.get(code)?.creditHours ?? 0);
    } catch (e) {
      SecureLogger.warning('CGPA', 'Could not restate record in credit hours', {
        'error': e.toString(),
      });
      return data;
    }
  }

  /// Loads the main record, or [profileId]'s. Only the main record is cached:
  /// it is what AcademicRecordService reads on every screen.
  ///
  /// Throws when the record can't be read, so a failure is never mistaken for
  /// an empty record and saved over. Semesters that fail on their own are
  /// listed in [CGPAData.unreadable].
  Future<CGPAData> loadAllCGPAData({String? profileId}) async {
    final uid = _authService.userDocId;
    if (uid == null) {
      SecureLogger.warning(
          'CGPA', 'Load all CGPA data operation attempted without authentication');
      return CGPAData();
    }
    final useCache = profileId == null;
    final cached = useCache ? _cachedData.read(uid) : null;
    if (cached != null) return cached;
    try {
      final user = _authService.currentUser;
      if (user == null) {
        SecureLogger.warning('CGPA', 'Load all CGPA data operation attempted without authentication');
        return CGPAData();
      }

      final snapshot = await _semestersOf(uid, profileId).get();
      // Offline, a query answers from an empty cache instead of failing.
      if (snapshot.docs.isEmpty && snapshot.metadata.isFromCache) {
        throw Exception('Could not reach the server');
      }

      if (snapshot.docs.isEmpty) {
        SecureLogger.info('CGPA', 'No semester data found for user');
        final empty = CGPAData();
        if (useCache) _cachedData.write(uid, empty);
        return empty;
      }

      final semesters = <String, SemesterData>{};
      final failedSemesters = <String>[];

      // Docs with no `encryptedData` are dropped first so the batch stays
      // positionally aligned with `encrypted`.
      final encrypted = snapshot.docs
          .where((doc) => doc.data().containsKey('encryptedData'))
          .toList();
      final plaintexts = await _decryptBatch(
        encrypted.map((doc) => doc.data()['encryptedData'] as String).toList(),
      );

      for (var i = 0; i < encrypted.length; i++) {
        final docId = encrypted[i].id;
        final plaintext = plaintexts[i];
        if (plaintext == null) {
          SecureLogger.error('CGPA', 'Failed to decrypt semester data', null,
              null, {'semesterId': docId});
          failedSemesters.add(docId);
          continue;
        }
        try {
          semesters[docId] = SemesterData.fromJson(
              jsonDecode(plaintext) as Map<String, dynamic>);
        } catch (e) {
          // Decrypted but didn't parse — still per-semester, not fatal.
          SecureLogger.error('CGPA', 'Failed to parse semester data', e, null,
              {'semesterId': docId});
          failedSemesters.add(docId);
        }
      }

      if (failedSemesters.isNotEmpty) {
        SecureLogger.warning('CGPA', 'Some semester data failed to load', {
          'failedSemesters': failedSemesters,
          'totalAttempted': snapshot.docs.length,
          'successful': semesters.length,
        });
      }

      SecureLogger.dataOperation('load', 'all_semester_data', true, {
        'semesterCount': semesters.length,
        'failedCount': failedSemesters.length,
        'totalDocuments': snapshot.docs.length,
      });
      
      final data = await _inCreditHours(CGPAData(
        semesters: semesters,
        unreadable: failedSemesters.toSet(),
      ));
      if (useCache && failedSemesters.isEmpty) _cachedData.write(uid, data);
      return data;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to load all CGPA data', e);
      rethrow;
    }
  }

  // Delete semester data
  Future<bool> deleteSemesterData(
    String semesterName, {
    String? profileId,
  }) async {
    invalidateCache();
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        SecureLogger.warning('CGPA', 'Delete semester data operation attempted without authentication');
        return false;
      }

      await _semestersOf(_authService.userDocId!, profileId)
          .doc(semesterName)
          .delete();

      SecureLogger.dataOperation('delete', 'semester_data', true, {'semesterName': semesterName});
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to delete semester data', e);
      return false;
    }
  }

  // Delete all CGPA data for the user
  Future<bool> deleteAllCGPAData() async {
    try {
      final user = _authService.currentUser;
      if (user == null || _authService.userDocId == null) {
        SecureLogger.warning('CGPA', 'Delete all CGPA data operation attempted without authentication');
        return false;
      }

      final snapshot =
          await _firestore
              .collection(FirestoreCollections.users)
              .doc(_authService.userDocId!)
              .collection(FirestoreCollections.cgpaSemesters)
              .get();

      final batch = _firestore.batch();
      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }

      await batch.commit();
      SecureLogger.dataOperation('delete', 'all_cgpa_data', true);
      return true;
    } catch (e) {
      SecureLogger.error('CGPA', 'Failed to delete all CGPA data', e);
      return false;
    }
  }
}

/// Runs [send] and, if it throws (the request never got a response), runs it
/// once more. A response of any status is returned as is: only transport
/// failures are retried. Only for requests that are safe to repeat.
@visibleForTesting
Future<http.Response> sendWithOneRetry(
  Future<http.Response> Function() send, {
  void Function(Object error)? onRetry,
}) async {
  try {
    return await send();
  } catch (e) {
    onRetry?.call(e);
    return send();
  }
}

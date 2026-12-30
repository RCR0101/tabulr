import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/timetable.dart';
import 'auth_service.dart';
import 'local_cache_service.dart';
import '../ui/secure_logger.dart';
import '../../constants/app_constants.dart';
import 'server_reads.dart';

class TimetableConflict implements Exception {
  const TimetableConflict();
  @override
  String toString() => 'This timetable changed on another device. Open version history to save your edits as a separate copy.';
}

class TimetableStorageService {
  static final TimetableStorageService _instance = TimetableStorageService._internal();
  factory TimetableStorageService() => _instance;
  TimetableStorageService._internal();

  // Resolved per use: a field would need Firebase up just to construct this.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;
  FirebaseFirestore get _firestore => firestoreForTest ?? FirebaseFirestore.instance;
  final AuthService _authService = AuthService();

  String? get _userDocId => _authService.userDocId;

  /// The weeks as this device last saw them, for a visit while the server can't
  /// answer: on the web Firestore keeps nothing between visits. Signing out
  /// clears them with the rest of [LocalCacheService].
  Future<List<Timetable>> _lastSeen(String owner) async {
    final rows = await LocalCacheService().read(
      'timetables_$owner',
      maxAgeHours: LocalCacheService.lastResortHours,
    );
    try {
      return [...?rows?.map(Timetable.fromJson)];
    } catch (_) {
      return [];
    }
  }

  Future<void> _remember(String owner, List<Timetable> weeks) async {
    if (owner != _userDocId) return;
    await LocalCacheService().write(
      'timetables_$owner',
      [for (final week in weeks) week.toJson()],
    );
  }

  static bool _refused(Object e) =>
      e is FirebaseException && e.code == 'permission-denied';

  /// Saves sent but never confirmed: each one's revision, and the one it was
  /// made from. The server may hold one of these although its reply was lost,
  /// and that is this device's own work, not another's.
  final Map<String, String?> _unconfirmed = {};

  Future<bool> saveTimetable(Timetable timetable) async {
    final perfSw = Stopwatch()..start();
    try {
      final user = _authService.currentUser;
      if (user == null || _userDocId == null) {
        SecureLogger.warning('FIRESTORE', 'Save operation attempted without authentication');
        return false;
      }

      final docRef = _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.timetables)
          .doc(timetable.id);
      
      final Map<String, dynamic> timetableData = {
        'userId': _userDocId,
        'userEmail': user.email,
        'timetableData': timetable.toFirestoreJson(),
        'lastUpdated': FieldValue.serverTimestamp(),
      };

      final base = timetable.cloudRevision;
      final next = timetable.updatedAt.toIso8601String();
      final sent = '${docRef.path} ';
      _unconfirmed['$sent$next'] = base;
      Future<bool> send() => _firestore.runTransaction<bool>((tx) async {
        final doc = await tx.get(docRef);
        final revision = doc.data()?['timetableData']?['updatedAt'];
        // The browser or Firestore sent this same save twice.
        if (doc.exists && revision == next) return true;
        final mine = _unconfirmed.containsKey('$sent$revision') &&
            _unconfirmed['$sent$revision'] == base;
        if (doc.exists ? revision != base && !mine : base != null) {
          return false;
        }
        tx.set(docRef, timetableData);
        return true;
      }, timeout: AppDurations.saveTimeout);
      bool saved;
      try {
        saved = await send();
      } catch (e) {
        // A lost connection also comes back as errors with no code.
        if (e is TimeoutException || (e is FirebaseException && e.code != 'unavailable')) rethrow;
        // One dropped request must not leave the save on this device only.
        await Future<void>.delayed(const Duration(milliseconds: 700));
        saved = await send();
      }
      if (!saved) throw const TimetableConflict();
      _unconfirmed.removeWhere((key, _) => key.startsWith(sent));
      timetable.cloudRevision = next;
      final owner = _userDocId;
      if (owner != null) {
        await _remember(owner, [
          for (final week in await _lastSeen(owner))
            if (week.id != timetable.id) week,
          timetable,
        ]);
      }

      SecureLogger.dataOperation('save', 'timetable', true, {'timetableId': timetable.id});
      return true;
    } on TimetableConflict {
      rethrow;
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to save timetable', e);
      return false;
    } finally {
      perfSw.stop();
      SecureLogger.performance('firestore_save_timetable', perfSw.elapsed);
    }
  }

  Future<Timetable?> loadTimetable() async {
    try {
      final user = _authService.currentUser;
      if (user == null || _userDocId == null) {
        SecureLogger.warning('FIRESTORE', 'Load operation attempted without authentication');
        return null;
      }

      final doc = await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .read();

      if (!doc.exists) {
        SecureLogger.info('FIRESTORE', 'No saved timetable found for user');
        return null;
      }

      final data = doc.data();
      if (data == null) {
        SecureLogger.warning('FIRESTORE', 'Document exists but contains no data');
        return null;
      }

      final timetableData = data['timetableData'];
      if (timetableData == null) {
        SecureLogger.warning('FIRESTORE', 'No timetable data found in document');
        return null;
      }

      SecureLogger.dataOperation('load', 'timetable', true);
      return Timetable.fromJson(timetableData as Map<String, dynamic>)
              ..cloudRevision = timetableData['updatedAt'] as String?;
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to load timetable', e);
      return null;
    }
  }

  // Multiple timetables support
  /// With [onCache], a failed read answers with the copy this device kept, if
  /// it has one, and says so.
  Future<List<Timetable>> getAllTimetables({void Function()? onCache}) async {
    final perfSw = Stopwatch()..start();
    final owner = _userDocId;
    try {
      final user = _authService.currentUser;
      if (user == null || _userDocId == null) {
        SecureLogger.warning('FIRESTORE', 'Load timetables operation attempted without authentication');
        return [];
      }

      SecureLogger.debug('FIRESTORE', 'Loading timetables for user');

      final querySnapshot = await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.timetables)
          .read();
      // Offline, a query answers from an empty cache instead of failing.
      if (querySnapshot.docs.isEmpty && querySnapshot.metadata.isFromCache) {
        throw Exception('Could not reach the server');
      }

      final cached = querySnapshot.metadata.isFromCache;
      if (cached) onCache?.call();
      final timetables = <Timetable>[];
      for (final doc in querySnapshot.docs) {
        try {
          final data = doc.data();
          final timetableData = data['timetableData'];
          if (timetableData != null) {
            final timetable = Timetable.fromJson(timetableData as Map<String, dynamic>)
              ..cloudRevision = timetableData['updatedAt'] as String?;
            timetables.add(timetable);
          }
        } catch (e) {
          SecureLogger.error('FIRESTORE', 'Failed to parse timetable document', e, null, {'documentId': doc.id});
        }
      }

      timetables.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      if (!cached && owner != null) await _remember(owner, timetables);
      SecureLogger.dataOperation('load', 'timetables', true, {'count': timetables.length});
      return timetables;
    } catch (e) {
      // Not an empty list: the caller creates a first timetable for an account
      // that has none, so a failed read must not look like one.
      SecureLogger.error('FIRESTORE', 'Failed to load timetables', e);
      if (onCache != null && owner != null && !_refused(e)) {
        final kept = await _lastSeen(owner);
        if (kept.isNotEmpty) {
          onCache();
          kept.sort((a, b) => a.createdAt.compareTo(b.createdAt));
          return kept;
        }
      }
      rethrow;
    } finally {
      perfSw.stop();
      SecureLogger.performance('firestore_get_all_timetables', perfSw.elapsed);
    }
  }

  Future<Timetable?> getTimetableById(String timetableId, {void Function()? onCache}) async {
    final owner = _userDocId;
    try {
      final user = _authService.currentUser;
      if (user == null || _userDocId == null) {
        SecureLogger.warning('FIRESTORE', 'Get timetable by ID operation attempted without authentication');
        return null;
      }

      final doc = await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.timetables)
          .doc(timetableId)
          .read();

      if (doc.metadata.isFromCache) onCache?.call();
      if (!doc.exists) {
        SecureLogger.info('FIRESTORE', 'Timetable not found', {'timetableId': timetableId});
        return null;
      }

      final data = doc.data();
      if (data == null) {
        SecureLogger.warning('FIRESTORE', 'Document exists but has no data', {'timetableId': timetableId});
        return null;
      }

      final timetableData = data['timetableData'];
      if (timetableData == null) {
        SecureLogger.warning('FIRESTORE', 'No timetable data found in document', {'timetableId': timetableId});
        return null;
      }

      SecureLogger.dataOperation('load', 'timetable', true, {'timetableId': timetableId});
      return Timetable.fromJson(timetableData as Map<String, dynamic>)
              ..cloudRevision = timetableData['updatedAt'] as String?;
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to load timetable by ID', e, null, {'timetableId': timetableId});
      if (onCache != null && owner != null && !_refused(e)) {
        for (final week in await _lastSeen(owner)) {
          if (week.id != timetableId) continue;
          onCache();
          return week;
        }
      }
      return null;
    }
  }

  Future<bool> deleteTimetableById(String timetableId) async {
    try {
      final user = _authService.currentUser;
      if (user == null || _userDocId == null) {
        SecureLogger.warning('FIRESTORE', 'Delete timetable operation attempted without authentication');
        return false;
      }

      await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.timetables)
          .doc(timetableId)
          .delete()
          .timeout(AppDurations.saveTimeout);

      final owner = _userDocId;
      if (owner != null) {
        await _remember(owner, [
          for (final week in await _lastSeen(owner))
            if (week.id != timetableId) week,
        ]);
      }
      SecureLogger.dataOperation('delete', 'timetable', true, {'timetableId': timetableId});
      return true;
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to delete timetable by ID', e, null, {'timetableId': timetableId});
      return false;
    }
  }

  // Generic document operations for user settings
  Future<DocumentSnapshot<Map<String, dynamic>>?> getDocument(String collection, String documentId) async {
    try {
      final doc = await _firestore.collection(collection).doc(documentId).read();
      return doc;
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to get document', e, null, {'collection': collection, 'documentId': documentId});
      return null;
    }
  }

  Future<List<ArchivedSemester>> getArchivedSemesters() async {
    try {
      if (_userDocId == null) return [];

      final snapshot = await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.archivedTimetables)
          .orderBy('academicYear', descending: true)
          .read();

      return snapshot.docs.map((doc) {
        final data = doc.data();
        final timetables = data['timetables'] as List<dynamic>?;
        return ArchivedSemester(
          id: doc.id,
          academicYear: data['academicYear'] as String? ?? '',
          semester: data['semester'] as int? ?? 1,
          archivedAt: (data['archivedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          timetableCount: timetables?.length ?? 0,
        );
      }).toList();
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to load archived semesters', e);
      rethrow;
    }
  }

  Future<List<Timetable>> getArchivedTimetables(String archiveId) async {
    try {
      if (_userDocId == null) return [];

      final doc = await _firestore
          .collection(FirestoreCollections.users)
          .doc(_userDocId!)
          .collection(FirestoreCollections.archivedTimetables)
          .doc(archiveId)
          .read();

      if (!doc.exists) return [];

      final timetables = doc.data()?['timetables'] as List<dynamic>?;
      if (timetables == null) return [];

      return timetables
          .map((tt) => Timetable.fromJson(Map<String, dynamic>.from(tt as Map)))
          .toList();
    } catch (e) {
      SecureLogger.error('FIRESTORE', 'Failed to load archived timetables', e);
      rethrow;
    }
  }
}
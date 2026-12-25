import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../../constants/app_constants.dart';
import '../../models/user_profile.dart';
import '../core/account_scoped_cache.dart';
import '../ui/secure_logger.dart';
import 'auth_service.dart';
import 'server_reads.dart';

/// A user's defaults (ID, branches, semester) at `users/{uid}/profile/data`.
/// Loaded at startup; read them through [cached].
class ProfileService extends ChangeNotifier {
  static final ProfileService _instance = ProfileService._internal();
  factory ProfileService() => _instance;
  ProfileService._internal();

  FirebaseFirestore get _firestore => firestoreForTest ?? FirebaseFirestore.instance;

  @visibleForTesting
  FirebaseFirestore? firestoreForTest;
  final AuthService _auth = AuthService();

  final AccountScopedCache<UserProfile> _cache =
      AccountScopedCache<UserProfile>();

  /// Last-known profile. Empty until [load] completes or for guests.
  UserProfile get cached => _cache.read(_auth.userDocId) ?? UserProfile.empty;
  bool get isLoaded => _cache.contains(_auth.userDocId);

  DocumentReference<Map<String, dynamic>> _docRef(String uid) {
    return _firestore
        .collection(FirestoreCollections.users)
        .doc(uid)
        .collection(FirestoreCollections.profile)
        .doc(FirestoreCollections.data);
  }

  /// Loads the profile from Firestore into [cached]. Safe to call at startup;
  /// idempotent unless [force]. Empty when it can't be read.
  Future<UserProfile> load({bool force = false}) async {
    try {
      return await loadOrThrow(force: force);
    } catch (e) {
      SecureLogger.error('PROFILE', 'Failed to load profile', e);
      return UserProfile.empty;
    }
  }

  /// [load] for anything that lets the student save over the profile, where a
  /// failed read must not look like an empty one.
  Future<UserProfile> loadOrThrow({bool force = false}) async {
    final uid = _auth.userDocId;
    if (uid == null) return UserProfile.empty;
    final cached = _cache.read(uid);
    if (cached != null && !force) return cached;

    // A failure is not cached: the next caller tries again.
    final snap = await _docRef(uid).read();
    final profile = snap.exists && snap.data() != null
        ? UserProfile.fromMap(snap.data()!)
        : UserProfile.empty;
    _cache.write(uid, profile);
    notifyListeners();
    return profile;
  }

  void invalidateCache() {
    _cache.clear();
    notifyListeners();
  }

  /// Persists [profile] and updates the cache. Returns false when signed out
  /// or the write fails.
  Future<bool> save(UserProfile profile) async {
    final uid = _auth.userDocId;
    if (uid == null) return false;
    final ref = _docRef(uid);
    try {
      await ref.set({
        ...profile.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(AppDurations.saveTimeout);
      // The form doesn't carry aiAccess, and the merge above left it alone.
      _cache.write(uid, profile.copyWith(aiAccess: _cache.read(uid)?.aiAccess));
      notifyListeners();
      return true;
    } catch (e) {
      SecureLogger.error('PROFILE', 'Failed to save profile', e);
      return false;
    }
  }

  /// Lets connected AI assistants read the saved timetables, or stops them.
  /// Returns false when signed out or the write fails.
  Future<bool> setAiAccess(bool on) async {
    final uid = _auth.userDocId;
    if (uid == null) return false;
    try {
      await _docRef(uid).set({
        'aiAccess': on,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true)).timeout(AppDurations.saveTimeout);
      _cache.write(uid, (_cache.read(uid) ?? UserProfile.empty).copyWith(aiAccess: on));
      notifyListeners();
      return true;
    } catch (e) {
      SecureLogger.error('PROFILE', 'Failed to save AI access', e);
      return false;
    }
  }
}

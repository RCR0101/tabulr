import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../constants/app_constants.dart';
import '../../models/bug_report.dart';
import '../ui/secure_logger.dart';
import 'server_reads.dart';
import 'auth_service.dart';

/// Reads and writes `bug_reports`. firestore.rules limits users to their own
/// reports.
class BugReportService {
  static final BugReportService _instance = BugReportService._internal();
  factory BugReportService() => _instance;
  BugReportService._internal();

  // Resolved on use: an eager field made constructing the service throw
  // before Firebase init, which took the sidebar down with it in tests.
  FirebaseFirestore get _firestore => firestoreForTest ?? FirebaseFirestore.instance;

  /// Test seam: an in-memory Firestore.
  @visibleForTesting
  FirebaseFirestore? firestoreForTest;
  final AuthService _auth = AuthService();

  /// Upper bound on how many reports a stream fetches.
  static const int maxFetch = 300;

  CollectionReference<Map<String, dynamic>> get _col =>
      _firestore.collection(FirestoreCollections.bugReports);

  /// Files a new report authored by the current user. Returns false if the
  /// user isn't signed in or the write fails.
  Future<bool> submitReport({
    required String category,
    required String subCategory,
    required String description,
  }) async {
    final uid = _auth.userDocId;
    final email = _auth.userEmail;
    if (uid == null || email == null) return false;

    try {
      final report = BugReport(
        id: '',
        authorUid: uid,
        authorEmail: email,
        category: category,
        subCategory: subCategory,
        description: description.trim(),
        status: BugStatus.pending,
        createdAt: DateTime.now(),
      );
      await _col.add(report.toCreateMap());
      return true;
    } catch (e) {
      SecureLogger.error('BUG_REPORT', 'Failed to submit report', e);
      return false;
    }
  }

  /// Live stream of the signed-in user's own reports, newest first. Emits an
  /// empty list when signed out.
  Stream<List<BugReport>> myReports() {
    final uid = _auth.userDocId;
    if (uid == null) return Stream.value(const []);
    return _col
        .where('authorUid', isEqualTo: uid)
        .orderBy('createdAt', descending: true)
        .limit(maxFetch)
        .live()
        .map((snap) => readEach('BUG_REPORT', snap.docs, BugReport.fromFirestore));
  }

  /// Live stream of every report (admin only), newest first.
  Stream<List<BugReport>> allReports() {
    return _col
        .orderBy('createdAt', descending: true)
        .limit(maxFetch)
        .snapshots()
        .map((snap) => readEach('BUG_REPORT', snap.docs, BugReport.fromFirestore));
  }

  /// Live stream of a report's conversation, oldest first.
  Stream<List<BugMessage>> messages(String reportId) {
    return _col
        .doc(reportId)
        .collection(FirestoreCollections.bugReportMessages)
        .orderBy('createdAt')
        .limit(maxFetch)
        .snapshots()
        .map((snap) => readEach('BUG_REPORT', snap.docs, BugMessage.fromFirestore));
  }

  /// Posts a reply to a report's thread. [asAdmin] must match the sender's real
  /// role or the rules reject it.
  Future<bool> sendMessage({
    required String reportId,
    required String body,
    required bool asAdmin,
  }) async {
    final uid = _auth.userDocId;
    final trimmed = body.trim();
    if (uid == null || trimmed.isEmpty) return false;

    try {
      await _col
          .doc(reportId)
          .collection(FirestoreCollections.bugReportMessages)
          .add({
        'authorUid': uid,
        'body': trimmed,
        'isAdmin': asAdmin,
        'createdAt': FieldValue.serverTimestamp(),
      });

      // Best-effort: the reply itself is already saved, so a failure here costs
      // an unread badge, not the message.
      try {
        await _col.doc(reportId).update({
          if (asAdmin)
            'lastAdminReplyAt': FieldValue.serverTimestamp()
          else
            'lastUserReplyAt': FieldValue.serverTimestamp(),
        });
      } catch (e) {
        SecureLogger.warning(
            'BUG_REPORT', 'Failed to stamp reply time', {'error': e.toString()});
      }
      return true;
    } catch (e) {
      SecureLogger.error('BUG_REPORT', 'Failed to send message', e);
      return false;
    }
  }

  /// Reports waiting on an admin, for the badges.
  Stream<int> attentionCount() => allReports()
      .map((all) => all.where((r) => r.needsAdminAttention).length)
      .handleError((_) {}); // non-admins get a permission error: show nothing

  /// Moves a report to or from the Hidden tab (admin only).
  Future<bool> setHidden(String reportId, bool hidden) async {
    try {
      await _col.doc(reportId).update({'hidden': hidden});
      return true;
    } catch (e) {
      SecureLogger.error('BUG_REPORT', 'Failed to change visibility', e);
      return false;
    }
  }

  /// Advances a report's status (admin only). Returns false on failure.
  Future<bool> updateStatus(String reportId, BugStatus status) async {
    try {
      await _col.doc(reportId).update({
        'status': status.id,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      SecureLogger.error('BUG_REPORT', 'Failed to update status', e);
      return false;
    }
  }
}

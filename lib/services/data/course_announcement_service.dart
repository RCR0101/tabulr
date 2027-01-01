import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/material.dart' show DateUtils, TimeOfDay;
import '../../models/announcement_flag.dart';
import '../../models/announcement_source.dart';
import '../../models/announcement_user_state.dart';
import '../../models/announcement_verification.dart';
import '../../models/course_announcement.dart';
import 'auth_service.dart';
import 'reputation_service.dart';
import '../ui/secure_logger.dart';
import 'server_reads.dart';
import '../../constants/app_constants.dart';

class CourseAnnouncementService {
  static final CourseAnnouncementService _instance =
      CourseAnnouncementService._internal();
  factory CourseAnnouncementService() => _instance;
  CourseAnnouncementService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final AuthService _authService = AuthService();
  final ReputationService _reputationService = ReputationService();
  final FirebaseFunctions _functions =
      FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion);

  static const _testUsers = String.fromEnvironment('TEST_USERS');

  /// The BITS campus code for the signed-in student ('hyderabad', 'pilani',
  /// or 'goa'), or null if their account cannot use campus announcements.
  String? userCampus() {
    final email = _authService.userEmail?.toLowerCase();
    if (email == null) return null;
    if (email.endsWith('@hyderabad.bits-pilani.ac.in')) return 'hyderabad';
    if (email.endsWith('@pilani.bits-pilani.ac.in')) return 'pilani';
    if (email.endsWith('@goa.bits-pilani.ac.in')) return 'goa';
    if (_testUsers.isNotEmpty && _testUsers.split(',').contains(email)) {
      return 'hyderabad';
    }
    return null;
  }

  bool canUseAnnouncements() => userCampus() != null;

  // --- Announcements CRUD ---

  /// How far back the feed looks.
  static const Duration announcementRetention = Duration(days: 120);

  /// Safety cap so one very busy course can't produce an unbounded snapshot.
  /// Combined with the descending sort this keeps the newest entries.
  static const int announcementFetchLimit = 200;

  Stream<List<CourseAnnouncement>> watchAnnouncements(
      List<String> courseCodes, String campus) {
    if (courseCodes.isEmpty) return Stream.value([]);

    // Always scope strictly to the caller's own BITS campus so rules match.
    final scopedCampus = userCampus() ?? campus;
    // Firestore caps `whereIn` at 30 values. Dedupe and cap so a large course
    // list never throws a runtime query error.
    final queryCodes = courseCodes.toSet().take(30).toList();
    // From midnight, so that two pages ask the same and share the answer.
    final cutoff = DateUtils.dateOnly(DateTime.now().subtract(announcementRetention));

    // The range filter is on the same field as the orderBy, so this is served
    // by the (campus ASC, courseCode ASC, eventDate DESC) composite index.
    return _firestore
        .collection(FirestoreCollections.announcements)
        .where('campus', isEqualTo: scopedCampus)
        .where('courseCode', whereIn: queryCodes)
        .where('eventDate', isGreaterThanOrEqualTo: Timestamp.fromDate(cutoff))
        .orderBy('eventDate', descending: true)
        .limit(announcementFetchLimit)
        .live()
        .map((snapshot) => readEach('ANNOUNCEMENTS', snapshot.docs, CourseAnnouncement.fromFirestore));
  }

  Future<void> postAnnouncement({
    required String title,
    String description = '',
    required String courseCode,
    String sectionId = '',
    required String campus,
    required DateTime eventDate,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    AnnouncementSource source = const AnnouncementSource(),
    String confidence = 'fairly_sure',
  }) async {
    final user = _authService.currentUser;
    if (user == null) throw Exception('Not authenticated');

    final docRef = _firestore.collection(FirestoreCollections.announcements).doc();
    final announcement = CourseAnnouncement(
      id: docRef.id,
      title: title,
      description: description,
      courseCode: courseCode,
      sectionId: sectionId,
      campus: campus,
      eventDate: eventDate,
      startTime: startTime,
      endTime: endTime,
      authorUid: _authService.bitsDocId!,
      authorName: user.displayName ?? 'Anonymous',
      createdAt: DateTime.now(),
      source: source,
      confidence: confidence,
    );

    // A transaction because a plain write waits for the connection instead of
    // failing, and would then arrive as well as the student's second try.
    await _firestore
        .runTransaction((tx) async => tx.set(docRef, announcement.toFirestore()))
        .timeout(AppDurations.saveTimeout);

    if (source.isHighOrMedium) {
      try {
        await _reputationService.addEvent(
          uid: _authService.bitsDocId!,
          type: 'source_attached',
          points: 2,
          description: 'Attached ${source.label} to announcement',
          announcementId: docRef.id,
        );
      } catch (e) {
        // The announcement is already durable; a reputation-side failure
        // must not make the UI offer a duplicate retry.
        SecureLogger.error(
          'ANNOUNCEMENTS',
          'Failed to award source reputation',
          e,
        );
      }
    }

    try {
      await _reputationService.touchActivity(_authService.bitsDocId!);
    } catch (e) {
      SecureLogger.error(
        'ANNOUNCEMENTS',
        'Failed to update reputation activity',
        e,
      );
    }
    SecureLogger.info('ANNOUNCEMENTS', 'Posted announcement: $title');
  }

  Future<void> deleteAnnouncement(String id) async {
    await _functions.httpsCallable('deleteAnnouncement').call({
      'announcementId': id,
    });
    SecureLogger.info('ANNOUNCEMENTS', 'Deleted announcement: $id');
  }

  // --- Voting (via Cloud Function) ---

  Future<void> toggleVote(String announcementId, int voteValue) async {
    assert(voteValue == 1 || voteValue == -1);
    await _functions.httpsCallable('toggleVote').call({
      'announcementId': announcementId,
      'voteValue': voteValue,
    });
  }

  /// The announcement a vote, flag or verification is on. Null when it is
  /// stored anywhere else: the searches below look in every collection of that
  /// name, and only the server writes the ones under announcements.
  @visibleForTesting
  static String? announcementIdOf(DocumentReference<Object?> ref) =>
      ref.path.startsWith('${FirestoreCollections.announcements}/')
          ? ref.parent.parent?.id
          : null;

  /// The caller's own votes, flags and verifications for [announcementIds].
  /// Queries by user, so reads don't grow with the feed.
  Future<Map<String, AnnouncementUserState>> fetchUserStates(
      List<String> announcementIds) async {
    final uid = _authService.bitsDocId;
    if (uid == null || announcementIds.isEmpty) return {};

    final wanted = announcementIds.toSet();

    Future<QuerySnapshot<Map<String, dynamic>>> mine(String group) =>
        _firestore.collectionGroup(group).where('uid', isEqualTo: uid).get();

    final snaps = await Future.wait([
      mine(FirestoreCollections.votes),
      mine(FirestoreCollections.flags),
      mine(FirestoreCollections.verifications),
    ]);

    final votes = <String, int?>{};
    for (final doc in snaps[0].docs) {
      final id = announcementIdOf(doc.reference);
      if (id != null && wanted.contains(id)) votes[id] = doc.data()['vote'] as int?;
    }

    final flags = <String, AnnouncementFlag>{};
    for (final doc in snaps[1].docs) {
      final id = announcementIdOf(doc.reference);
      if (id != null && wanted.contains(id)) {
        flags[id] = AnnouncementFlag.fromFirestore(doc);
      }
    }

    final verifications = <String, AnnouncementVerification>{};
    for (final doc in snaps[2].docs) {
      final id = announcementIdOf(doc.reference);
      if (id != null && wanted.contains(id)) {
        verifications[id] = AnnouncementVerification.fromFirestore(doc);
      }
    }

    // Every requested id gets an entry so callers can cache "no state" and
    // avoid re-querying (the screen keys its cache on presence).
    return {
      for (final id in wanted)
        id: AnnouncementUserState(
          vote: votes[id],
          flag: flags[id],
          verification: verifications[id],
        ),
    };
  }

  // --- Flagging (via Cloud Function) ---

  Future<void> submitFlag({
    required String announcementId,
    required String reason,
    String? counterSourceUrl,
    required String confidence,
  }) async {
    await _functions.httpsCallable('submitFlag').call({
      'announcementId': announcementId,
      'reason': reason,
      'counterSourceUrl': counterSourceUrl,
      'confidence': confidence,
    });
  }

  // --- Accept Correction (via Cloud Function) ---

  Future<void> acceptCorrection({
    required String announcementId,
    required String correctionText,
    String? correctionSource,
  }) async {
    await _functions.httpsCallable('acceptCorrection').call({
      'announcementId': announcementId,
      'correctionText': correctionText,
      'correctionSource': correctionSource,
    });
  }

  // --- Verification (via Cloud Function) ---

  Future<void> submitVerification({
    required String announcementId,
    required VerificationType type,
    String? note,
  }) async {
    await _functions.httpsCallable('submitVerification').call({
      'announcementId': announcementId,
      'type': type == VerificationType.confirm ? 'confirm' : 'deny',
      'note': note,
    });
  }
}

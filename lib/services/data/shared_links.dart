import 'package:cloud_firestore/cloud_firestore.dart';
import '../../constants/app_constants.dart';
import '../../utils/app_routes.dart';
import 'auth_service.dart';
import 'calendar_feed_service.dart';
import 'timetable_sharing_service.dart';
import 'availability.dart';

enum LinkKind { timetable, availability, calendar }

class SharedLink {
  const SharedLink(this.kind, this.id, this.title, {this.expires});
  final LinkKind kind;
  final String id, title;
  final DateTime? expires;

  String get url => switch (kind) {
    LinkKind.timetable => AppRoutes.shareUrl(id),
    LinkKind.calendar => CalendarFeedService.httpsUrl(id),
    LinkKind.availability => Availability.url(id),
  };
  Future<void> revoke() => switch (kind) {
    LinkKind.timetable => TimetableSharingService().revoke(id),
    LinkKind.availability => Availability.revoke(id),
    LinkKind.calendar => CalendarFeedService().revoke(id),
  };

  static Future<List<SharedLink>> load(
    Map<String, String> plans, {
    FirebaseFirestore? database,
  }) async {
    final auth = AuthService();
    final uid = auth.currentUser?.uid;
    if (uid == null) return [];
    final owner = auth.userDocId!;
    final db = database ?? FirebaseFirestore.instance;
    Future<QuerySnapshot<Map<String, dynamic>>> mine(
      String path,
      String field,
      String id,
    ) => db
        .collection(path)
        .where(field, isEqualTo: id)
        .get(const GetOptions(source: Source.server));

    final results = await Future.wait([
      mine(FirestoreCollections.sharedTimetables, 'ownerId', uid),
      mine(FirestoreCollections.sharedTimetables, 'ownerId', owner),
      mine('availability', 'ownerId', uid),
      mine(FirestoreCollections.calendarFeeds, 'owner', owner),
    ]).timeout(AppDurations.saveTimeout);
    if (uid != auth.currentUser?.uid) return [];
    final links = <SharedLink>[];
    for (final doc in [...results[0].docs, ...results[1].docs]) {
      final data = doc.data();
      final title = [
        data['name'],
        data['campus'],
        data['term'],
      ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
      links.add(
        SharedLink(
          LinkKind.timetable,
          doc.id,
          title.isEmpty ? 'Timetable' : title,
        ),
      );
    }
    for (final doc in results[2].docs) {
      final until = (doc.data()['expiresAt'] as Timestamp).toDate();
      if (until.isAfter(DateTime.now())) {
        links.add(
          SharedLink(
            LinkKind.availability,
            doc.id,
            'Availability only',
            expires: until,
          ),
        );
      }
    }
    for (final doc in results[3].docs) {
      links.add(
        SharedLink(
          LinkKind.calendar,
          doc.id,
          plans[doc.data()['timetableId']] ?? 'Calendar subscription',
        ),
      );
    }
    return links;
  }
}

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../constants/app_constants.dart';
import 'server_reads.dart';

/// A timetable's live calendar link, `webcal://tabulr.net/cal/<token>.ics`. The
/// token is the `calendar_feeds` doc id; deleting the doc turns the link off.
class CalendarFeedService {
  static const _host = 'tabulr.net/cal';

  CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection(FirestoreCollections.calendarFeeds);

  static String webcalUrl(String token) => 'webcal://$_host/$token.ics';
  static String httpsUrl(String token) => 'https://$_host/$token.ics';

  /// Google Calendar's "add by URL" screen, prefilled.
  static String googleCalendarUrl(String token) =>
      'https://calendar.google.com/calendar/render?cid=${Uri.encodeComponent(webcalUrl(token))}';

  /// The existing link for this timetable, or a new one.
  Future<String> tokenFor({required String owner, required String timetableId}) async {
    final existing = await _col
        .where('owner', isEqualTo: owner)
        .where('timetableId', isEqualTo: timetableId)
        .limit(1)
        .read();
    if (existing.docs.isNotEmpty) return existing.docs.first.id;
    final ref = _col.doc();
    await ref.set({
      'owner': owner,
      'timetableId': timetableId,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> revoke(String token) => _col.doc(token).delete();

  /// Deletes every link for this timetable, since two quick taps can create
  /// two.
  Future<void> turnOff({required String owner, required String timetableId}) async {
    final links = await _col
        .where('owner', isEqualTo: owner)
        .where('timetableId', isEqualTo: timetableId)
        .read();
    await Future.wait(links.docs.map((d) => d.reference.delete()));
  }
}

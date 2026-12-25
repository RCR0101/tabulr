import 'package:cloud_firestore/cloud_firestore.dart';
import '../../constants/app_constants.dart';
import '../../models/calendar_event.dart';

class CalendarPrefsService {
  CalendarPrefsService([FirebaseFirestore? firestore])
    : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;

  /// Counts events added outside the Calendar, which stays alive behind other
  /// tabs and compares this to know it has to read them.
  static int addedElsewhere = 0;

  DocumentReference<Map<String, dynamic>> _prefsRef(String uid) =>
      _firestore.collection(FirestoreCollections.users).doc(uid).collection(FirestoreCollections.calendarPrefs).doc(FirestoreCollections.data);

  Future<DocumentSnapshot<Map<String, dynamic>>> getPrefs(String uid) {
    return _prefsRef(uid).get();
  }

  /// Merged, so a screen that knows only some of the fields keeps the rest.
  Future<void> savePrefs(String uid, Map<String, dynamic> data) {
    return _prefsRef(uid).set(data, SetOptions(merge: true));
  }

  /// Adds [event] and leaves the others as they are.
  Future<void> addEvent(String uid, CalendarEvent event) {
    addedElsewhere++;
    return savePrefs(uid, {
      'customEvents': FieldValue.arrayUnion([event.toJson()]),
    });
  }
}

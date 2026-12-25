import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/course_announcement_service.dart';

void main() {
  test('a vote counts only where the server writes them', () {
    final db = FakeFirebaseFirestore();
    String? on(String path) => CourseAnnouncementService.announcementIdOf(db.doc(path));
    expect(on('announcements/a1/votes/f20220123H'), 'a1');
    // Planted by another account, in the part of the database it may write.
    expect(on('users/ext_x/announcements/a1/votes/v'), isNull);
    expect(on('users/ext_x/any/a1/flags/v'), isNull);
  });
}

import 'student_features.dart';
import '../../utils/app_routes.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import 'auth_service.dart';
import 'timetable_sharing_service.dart';

abstract final class Availability {
  static List<int> masks(Timetable tt, Set<DayOfWeek> included) {
    final mask = [for (final day in DayOfWeek.values) included.contains(day) ? 0 : 4095];
    for (final pick in tt.selectedSections) {
      for (final entry in pick.section.schedule) {
        for (final d in entry.days) {
          for (final h in entry.hours) {
            if (h > 0 && h <= 12) mask[d.index] |= 1 << (h-1);
          }
        }
      }
    }
    return mask;
  }

  static Set<String> slots(List<int> masks) {
    if (masks.length != 6 || masks.any((m) => m < 0 || m > 4095)) {
      throw const FormatException('Unreadable week');
    }
    return {
      for (final (day, mask) in masks.indexed)
        for (var h = 1; h <= 12; h++)
          if (mask & (1 << (h-1)) != 0) '$day-$h',
    };
  }

  static String url(String code) => '${AppRoutes.origin}/free-slots?availability=$code';

  static String? parse(String value) {
    final raw = value.trim();
    final code = Uri.tryParse(raw)?.queryParameters['availability'] ?? raw;
    return RegExp(r'^a-[a-f0-9-]{36}$').hasMatch(code) ? code : null;
  }

  static DocumentReference<Map<String,dynamic>> _doc(String code) {
    if (parse(code) != code) throw const FormatException('Unknown link');
    return FirebaseFirestore.instance.collection('availability').doc(code);
  }

  static Future<String> publish(Timetable tt, Set<DayOfWeek> days, DateTime until) async {
    if (!StudentFeature.sharing.enabled) throw StateError('Sharing is paused');
    final code = 'a-${TimetableSharingService().generateShareId()}';
    await _doc(code).set({
      'ownerId': AuthService().currentUser!.uid,
      'days': masks(tt,days),
      'expiresAt': Timestamp.fromDate(until),
    });
    return code;
  }

  static Future<void> revoke(String code) => _doc(code).delete();

  static Future<Set<String>> read(String code) async {
    if (!StudentFeature.links.enabled) throw const FormatException('Shared links are paused.');
    final data = (await _doc(code).get(const GetOptions(source: Source.server))).data();
    if (!StudentFeature.links.enabled) throw const FormatException('Shared links are paused.');
    if (data == null || !(data['expiresAt'] as Timestamp).toDate().isAfter(DateTime.now())) {
      throw const FormatException('Link expired');
    }
    return slots((data['days'] as List).cast<int>());
  }
}

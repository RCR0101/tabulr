import '../constants/course_nicknames.dart';
import 'name_utils.dart';

/// Whether [query] is part of a course's code or title, or what students call
/// it: "cs f211", "data struct" and "dsa" all find the same one.
bool courseMatches(String code, String title, String query) {
  final q = query.trim().toLowerCase();
  return code.toLowerCase().contains(q) ||
      titleMatches(title, q) ||
      (courseNicknames[q]?.containsKey(code) ?? false);
}

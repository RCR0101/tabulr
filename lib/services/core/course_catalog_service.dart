import '../../models/all_course.dart';
import '../data/campus_service.dart';
import '../data/courses_master_service.dart';
import '../../utils/course_search.dart';

class CourseCatalogService {
  static final CourseCatalogService _instance = CourseCatalogService._internal();
  factory CourseCatalogService() => _instance;
  CourseCatalogService._internal();

  Future<List<AllCourse>> fetchAllCourses({bool forceRefresh = false, Campus? campus}) async {
    final master = CoursesMasterService();
    if (!master.isLoaded || forceRefresh) {
      await master.loadForCampus();
    }

    final courses = master.allCourses.map((e) => AllCourse(
      courseCode: e.courseCode,
      courseTitle: e.title,
      creditValue: e.credits,
      creditHours: e.creditHours,
      type: e.type,
    )).toList();

    courses.sort((a, b) => a.courseCode.compareTo(b.courseCode));
    return courses;
  }

  List<AllCourse> searchCourses(List<AllCourse> courses, String query) {
    if (query.isEmpty) return courses;

    final lowerQuery = query.toLowerCase();
    return courses.where((course) {
      return courseMatches(course.courseCode, course.courseTitle, lowerQuery);
    }).toList();
  }

  String? getCachedCourseTitle(String courseCode, {Campus? campus}) {
    final master = CoursesMasterService();
    if (!master.isLoaded) return null;
    final entry = master.get(courseCode);
    return entry?.title;
  }

  void clearCache() {
    // No-op: cache lives in CoursesMasterService
  }
}

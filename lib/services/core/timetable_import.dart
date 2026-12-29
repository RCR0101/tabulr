import '../../models/timetable.dart';
import '../data/campus_service.dart';
import '../data/course_data_service.dart';
import 'clash_detector.dart';

const notABackup = 'That is not a Tabulr backup. Choose a file ending in .tt.';

/// A timetable read from a `.tt` file, ready to save: on its own campus, with
/// today's course list. It must not control another timetable's share link.
Future<Timetable> readyImport(Timetable imported, {String? name}) async {
  if (CampusService.currentCampus != imported.campus) {
    await CampusService.setCampus(imported.campus);
  }
  final courses = await CourseDataService().fetchCourses();
  return imported.copyWith(
    name: name,
    availableCourses: courses,
    clashWarnings: ClashDetector.detectClashes(
      imported.selectedSections,
      courses,
    ),
    shareId: () => null,
  );
}

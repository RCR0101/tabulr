import 'acad_file.dart';
import 'acad_resource_type.dart';

/// The index uses this code for resources without a matching course.
const unsortedCourseCode = 'unclassified';

enum CourseSortOption {
  nameAsc,
  nameDesc,
  fileCountAsc,
  fileCountDesc,
  pyqDesc,
}

/// Newest first goes by the term a paper was set in (undated files last); the
/// crawl date on a file means nothing to a student, so it is not offered.
enum FileSortOption { yearDesc, nameAsc, nameDesc, sizeDesc, sizeAsc }

List<AcadCourse> sortAcadCourses(
  List<AcadCourse> courses,
  CourseSortOption order,
  Set<String> enrolled,
) {
  bool isEnrolled(AcadCourse course) =>
      course.code != unsortedCourseCode && course.codes.any(enrolled.contains);
  final sorted = List.of(courses);
  int byCode(AcadCourse a, AcadCourse b) =>
      a.code.toLowerCase().compareTo(b.code.toLowerCase());
  int byCount(AcadCourse a, AcadCourse b) => a.fileCount.compareTo(b.fileCount);
  sorted.sort(switch (order) {
    CourseSortOption.nameAsc => byCode,
    CourseSortOption.nameDesc => (a, b) => byCode(b, a),
    CourseSortOption.fileCountAsc => byCount,
    CourseSortOption.fileCountDesc => (a, b) => byCount(b, a),
    CourseSortOption.pyqDesc =>
      (a, b) => b.pastPaperCount.compareTo(a.pastPaperCount),
  });
  bool unsorted(AcadCourse c) => c.code == unsortedCourseCode;
  final result = [
    ...sorted.where(isEnrolled),
    ...sorted.where((c) => !isEnrolled(c) && !unsorted(c)),
    ...sorted.where(unsorted),
  ];
  return result;
}

List<AcadCourse> filterAcadCourses(List<AcadCourse> courses, String search) {
  if (search.isEmpty) return courses;
  final query = search.toLowerCase();
  return courses.where((course) {
    return course.codes.any((c) => c.toLowerCase().contains(query)) ||
        course.name.toLowerCase().contains(query);
  }).toList();
}

bool acadNameMatches(AcadFile file, String query) =>
    file.name.toLowerCase().contains(query) ||
    file.path.toLowerCase().contains(query) ||
    file.tags.join(' ').toLowerCase().contains(query);

List<AcadFile> filterAcadFiles(
  List<AcadFile> files, {
  required String search,
  required FileSortOption order,
  AcadResourceType? type,
  Set<String>? instructorTokens,
  Set<String> inside = const {},
}) {
  final query = search.toLowerCase();
  final filtered =
      files.where((file) {
        if (type != null && file.type != type) {
          return false;
        }
        if (instructorTokens != null && !acadMentions(file, instructorTokens)) {
          return false;
        }
        if (query.isEmpty) return true;
        return acadNameMatches(file, query) || inside.contains(file.id);
      }).toList();

  // Keys computed once per file, not once per comparison. Name breaks ties.
  final names = {for (final f in filtered) f: f.name.toLowerCase()};
  final keys = {
    for (final f in filtered)
      f: switch (order) {
        FileSortOption.yearDesc => -acadTermKey(f),
        FileSortOption.nameAsc || FileSortOption.nameDesc => 0,
        FileSortOption.sizeAsc => f.size,
        FileSortOption.sizeDesc => -(f.size),
      },
  };
  final byNameDesc = order == FileSortOption.nameDesc;
  filtered.sort((a, b) {
    final c = keys[a]!.compareTo(keys[b]!);
    if (c != 0) return c;
    final n = names[a]!.compareTo(names[b]!);
    return byNameDesc ? -n : n;
  });
  return filtered;
}

import 'acad_file.dart';
import 'acad_resource_type.dart';

/// Papers split by exam; everything else by the drive it came from, since
/// one senior's drive is one consistent set (one instructor, one year).
bool groupByExam(AcadResourceType t) =>
    t == AcadResourceType.pyq || t == AcadResourceType.solutions;

/// Groups in display order; files keep the sort order chosen above.
List<(String, List<AcadFile>)> acadFileGroups(
  AcadResourceType type,
  List<AcadFile> files,
) {
  final groups = <String, List<AcadFile>>{};
  for (final f in files) {
    final key =
        groupByExam(type)
            ? acadExamLabel(f.exam) ?? 'Exam not marked'
            : f.driveName ?? 'Drive';
    groups.putIfAbsent(key, () => []).add(f);
  }
  const examOrder = ['Mid-sem', 'Compre', 'Quiz', 'Test', 'Exam not marked'];
  final keys =
      groups.keys.toList()..sort(
        groupByExam(type)
            ? (a, b) => examOrder.indexOf(a).compareTo(examOrder.indexOf(b))
            : (a, b) => groups[b]!.length.compareTo(groups[a]!.length),
      );
  return [for (final k in keys) (k, groups[k]!)];
}

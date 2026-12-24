import 'cdc_slot.dart';
import 'course.dart';
import 'data_freshness.dart';

/// Something an admin should deal with, and where.
class AdminTodo {
  const AdminTodo({
    required this.title,
    required this.detail,
    this.page,
    this.campus,
    this.codes = const [],
    this.urgent = false,
  });

  final String title;
  final String detail;

  /// Null when there is nowhere in the app to fix it.
  final AdminPage? page;
  final String? campus;

  /// The courses it is about, listed when tapped.
  final List<String> codes;

  /// Students are seeing something wrong because of it.
  final bool urgent;
}

String countOf(int n, String one, [String? many]) => '$n ${n == 1 ? one : many ?? '${one}s'}';

/// The term [now] falls in: "2026-2027_sem2" from December, sem1 from July.
String expectedTerm(DateTime now) {
  final start = currentTermStart(now);
  return '${start.year}-${start.year + 1}_sem${start.month == 7 ? 1 : 2}';
}

/// What is out of date, from the upload markers and the semester settings.
List<AdminTodo> datasetTodos(
  List<FreshnessRow> rows,
  DateTime now, {
  required Map<String, String> campusLabels,
  required String currentTerm,
  required DateTime semesterEnd,
  required DateTime endsemStart,
}) {
  final datesOver = now.isAfter(semesterEnd.add(const Duration(days: 1)));
  final out = <AdminTodo>[
    if (datesOver)
      const AdminTodo(
        title: 'Semester dates are over',
        detail: 'Set the new start, end and exam dates. The calendar uses them.',
        page: AdminPage.semesterDates,
        urgent: true,
      ),
    if (datesOver && currentTerm.isNotEmpty && currentTerm.compareTo(expectedTerm(now)) < 0)
      const AdminTodo(
        title: 'Archive last semester',
        detail: "Moves students' saved timetables to their archive and opens the new term.",
        page: AdminPage.archive,
      ),
  ];
  // Seating comes out shortly before the compre exams; before that it isn't late.
  final seatingDue = !datesOver && now.isAfter(endsemStart.subtract(const Duration(days: 14)));
  for (final row in rows) {
    final old = [
      for (final e in row.stamps.entries)
        if (freshnessOf(e.value, now) != Freshness.current) e.key,
    ];
    if (old.isEmpty) continue;
    final where = old.map((c) => campusLabels[c] ?? '').where((l) => l.isNotEmpty).join(', ');
    final campus = old.first;
    switch (row.page) {
      case AdminPage.timetable:
        out.add(AdminTodo(
          title: 'Timetable is from last term',
          detail: '$where. Upload the new booklet.',
          page: row.page,
          campus: campus,
          urgent: true,
        ));
      case AdminPage.calendar:
        out.add(AdminTodo(
          title: 'Academic calendar is from last term',
          detail: '$where. Upload it with the booklet, or add the dates by hand.',
          page: row.page,
          campus: campus,
        ));
      case AdminPage.seating when seatingDue:
        out.add(AdminTodo(
          title: "Exam seating isn't up yet",
          detail: '$where. Compre exams are close.',
          page: row.page,
          campus: campus,
          urgent: true,
        ));
      default: // the rest refresh by themselves or rarely change
    }
  }
  return out;
}

/// Core courses in none of [offered], with the branches that need them. A
/// branch is left out when most of the courses few others take are missing:
/// this campus doesn't teach it.
Map<String, Set<String>> missingCore(
  Map<String, List<CdcSlot>> coreByBranch,
  Set<String> offered,
) {
  final takenBy = <String, int>{};
  for (final slots in coreByBranch.values) {
    for (final key in {for (final s in slots) s.encode()}) {
      takenBy[key] = (takenBy[key] ?? 0) + 1;
    }
  }
  bool missing(CdcSlot s) => !s.options.any(offered.contains);
  final out = <String, Set<String>>{};
  for (final MapEntry(key: branch, value: slots) in coreByBranch.entries) {
    final own = slots.where((s) => takenBy[s.encode()]! <= 2).toList();
    if (own.where(missing).length * 2 > own.length) continue;
    for (final s in slots.where(missing)) {
      (out[s.options.join(' or ')] ??= {}).add(branch);
    }
  }
  return out;
}

/// Problems in one campus's timetable that students would notice.
List<AdminTodo> timetableTodos({
  required String campus,
  required String campusLabel,
  required List<Course> courses,
  required Map<String, List<CdcSlot>> coreByBranch,
  required DateTime semesterStart,
  required DateTime semesterEnd,
}) {
  final timed = courses.where((c) => c.sections.isNotEmpty);
  final noTimes = [
    for (final c in timed)
      if (c.isUnscheduled && !c.isProject) c.courseCode,
  ];
  final noExam = [
    for (final c in timed)
      if (c.endSemExam == null &&
          !c.isProject &&
          c.sections.any((s) => s.type == SectionType.L && !s.isUnscheduled))
        c.courseCode,
  ];
  bool outside(ExamSchedule? e) =>
      e != null &&
      (e.date.isBefore(semesterStart) || e.date.isAfter(semesterEnd.add(const Duration(days: 1))));
  final offTerm = [
    for (final c in courses)
      if (outside(c.midSemExam) || outside(c.endSemExam)) c.courseCode,
  ];
  final core = missingCore(coreByBranch, {for (final c in courses) c.courseCode});
  AdminTodo todo(String title, String detail, List<String> codes, AdminPage page, {bool urgent = false}) =>
      AdminTodo(
        title: title,
        detail: '$campusLabel. $detail',
        codes: codes,
        page: page,
        campus: campus,
        urgent: urgent,
      );
  return [
    if (offTerm.isNotEmpty)
      todo('${countOf(offTerm.length, 'course has an exam', 'courses have exams')} outside the semester dates',
          'Either the booklet or the semester dates are wrong.', offTerm, AdminPage.courses,
          urgent: true),
    if (core.isNotEmpty)
      todo("${countOf(core.length, "core course isn't", "core courses aren't")} in the timetable",
          'Check the booklet and the Curriculum page.',
          [for (final e in core.entries) '${e.key} (${(e.value.toList()..sort()).join(', ')})'],
          AdminPage.curriculum),
    if (noTimes.isNotEmpty)
      todo('${countOf(noTimes.length, 'course has', 'courses have')} no class times',
          'Students can add them, but nothing shows on the grid.', noTimes, AdminPage.courses),
    if (noExam.isNotEmpty)
      todo('${countOf(noExam.length, 'lecture course has', 'lecture courses have')} no compre date',
          'Clash checks skip them.', noExam, AdminPage.courses),
  ];
}

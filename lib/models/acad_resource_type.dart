/// What a shared drive file is, as sorted by the crawler
/// (`scripts/acad-drives/classify.js` writes `resource_type`). Keep the keys
/// in sync with it.
enum AcadResourceType {
  pyq('pyq', 'Past papers'),
  solutions('solutions', 'Solutions'),
  lectures('lectures', 'Slides & lectures'),
  notes('notes', 'Notes'),
  assignments('assignments', 'Labs & tutorials'),
  books('books', 'Books'),
  handout('handout', 'Handouts'),
  other('other', 'Other');

  const AcadResourceType(this.key, this.label);

  final String key;
  final String label;

  static AcadResourceType fromKey(String? key) => values.firstWhere(
        (t) => t.key == key,
        orElse: () => AcadResourceType.other,
      );
}

/// Exam a past paper or solution belongs to (`exam` on a file doc).
String? acadExamLabel(String? exam) => switch (exam) {
      'midsem' => 'Mid-sem',
      'compre' => 'Compre',
      'quiz' => 'Quiz',
      'test' => 'Test',
      _ => null,
    };

int? _asInt(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

/// When a paper was set, as printed on it: "2022-23 · Sem 2", "2022-23", or
/// a bare year when the term isn't known.
String? acadTermLabel(Map<String, dynamic> file) {
  final start = _asInt(file['acad_year']);
  if (start == null) return _asInt(file['year'])?.toString();
  final term = '$start-${((start + 1) % 100).toString().padLeft(2, '0')}';
  final sem = file['semester'];
  final s = sem == 'summer' ? 'Summer term' : sem is num ? 'Sem ${sem.toInt()}' : null;
  return s == null ? term : '$term · $s';
}

/// Orders files by when they were set (higher is newer; 0 when undated). A
/// bare year sits between Sem 2 of the year before and Sem 1 of that year,
/// since either could be meant.
int acadTermKey(Map<String, dynamic> file) {
  final start = _asInt(file['acad_year']);
  if (start != null) {
    return start * 4 + switch (file['semester']) { 2 => 2, 'summer' => 3, _ => 0 };
  }
  final year = _asInt(file['year']);
  return year == null ? 0 : (year - 1) * 4 + 3;
}

/// Your next exam in a course within [days] of [today], or null when none is
/// that close. Exams earlier than today are over.
({String exam, DateTime date})? acadNextExam({
  DateTime? midsem,
  DateTime? compre,
  required DateTime today,
  int days = 21,
}) {
  final start = DateTime(today.year, today.month, today.day);
  final end = start.add(Duration(days: days));
  final soon = [
    if (midsem != null) (exam: 'midsem', date: midsem),
    if (compre != null) (exam: 'compre', date: compre),
  ].where((e) => !e.date.isBefore(start) && !e.date.isAfter(end)).toList()
    ..sort((a, b) => a.date.compareTo(b.date));
  return soon.isEmpty ? null : soon.first;
}

/// Each past paper's solution, keyed by the paper's id: a solutions file
/// from the same exam, academic year and semester. Papers whose term isn't
/// fully known get none, since Sem 1 and Sem 2 papers of a year differ.
Map<String, Map<String, dynamic>> acadSolutionsFor(List<Map<String, dynamic>> files) {
  String? key(Map<String, dynamic> f) =>
      f['exam'] == null || f['acad_year'] == null || f['semester'] == null
          ? null
          : '${f['exam']}|${f['acad_year']}|${f['semester']}';
  final solutions = <String, Map<String, dynamic>>{};
  for (final f in files) {
    if (f['resource_type'] != 'solutions') continue;
    final k = key(f);
    if (k != null) solutions.putIfAbsent(k, () => f);
  }
  return {
    for (final f in files)
      if (f['resource_type'] == 'pyq' && solutions[key(f)] != null)
        (f['id'] ?? '').toString(): solutions[key(f)]!,
  };
}

/// Words from instructor names that would mark a file as theirs: four letters
/// or more, without titles or surnames so common they'd match strangers.
Set<String> acadNameTokens(Iterable<String> instructors) {
  const skip = {'PROF', 'DR', 'MR', 'MRS', 'MS', 'SIR', 'MAAM', 'KUMAR', 'SINGH', 'SHARMA', 'PRASAD', 'REDDY', 'DEVI', 'BABU'};
  return {
    for (final name in instructors)
      for (final w in name.toUpperCase().split(RegExp(r'[^A-Z]+')))
        if (w.length >= 4 && !skip.contains(w)) w,
  };
}

/// Whether a file's folders, drive or name mention one of [tokens] as a word
/// ("Hota Lecture Slides", "DSA by Bhanu"). Matching is on whole words, so a
/// token inside a longer word doesn't count.
bool acadMentions(Map<String, dynamic> file, Set<String> tokens) {
  if (tokens.isEmpty) return false;
  final words = '${file['driveName'] ?? ''} ${file['path'] ?? ''}'
      .toUpperCase()
      .split(RegExp(r'[^A-Z]+'));
  return words.any(tokens.contains);
}

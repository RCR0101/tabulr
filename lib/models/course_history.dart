import '../utils/course_code.dart';
import '../utils/instructor_names.dart';
import '../utils/name_utils.dart';

/// Helpers for `2026-27-1` term ids (session, then semester), which sort
/// chronologically as strings.
abstract final class Terms {
  /// `Sem 1 · 2026-27` — a chip, a column header, a filter label.
  static String label(String term) {
    final parts = term.split('-');
    if (parts.length != 3) return term;
    return 'Sem ${parts[2]} · ${parts[0]}-${parts[1]}';
  }

  /// `Sem 1 '26` — for the term strip, where the full session won't fit.
  static String tickLabel(String term) {
    final parts = term.split('-');
    if (parts.length != 3) return term;
    return "S${parts[2]} '${parts[0].substring(2)}";
  }

  /// How long ago a term was, in words.
  static String relative(int termsAgo) => switch (termsAgo) {
        <= 0 => 'This semester',
        1 => 'Last semester',
        _ => '$termsAgo semesters ago',
      };

  /// An absolute semester count, or null when [term] isn't a term id.
  static int? ordinal(String term) {
    final parts = term.split('-');
    if (parts.length != 3) return null;
    final start = int.tryParse(parts[0]);
    final semester = int.tryParse(parts[2]);
    if (start == null || semester == null) return null;
    return start * 2 + (semester - 1);
  }

  /// Real semesters from [from] to [to], or null if either is unparseable. The
  /// record has gaps, so list positions can't be used.
  static int? distance(String from, String to) {
    final a = ordinal(from);
    final b = ordinal(to);
    if (a == null || b == null) return null;
    return b - a;
  }

  /// Whether [later] is the semester straight after [earlier] — i.e. nothing is
  /// missing from the record between them.
  static bool areConsecutive(String earlier, String later) =>
      distance(earlier, later) == 1;
}

/// One term's record for one course: that it ran, and who taught it.
class CourseOffering {
  const CourseOffering({
    required this.term,
    required this.instructors,
    required this.inCharge,
    required this.sections,
  });

  final String term;

  /// Distinct instructors, upper-cased: the app's canonical professor key.
  /// Includes [inCharge].
  final List<String> instructors;

  /// Whoever ran the course this term. Usually one name, sometimes two or none.
  final List<String> inCharge;

  final int sections;

  /// Instructors who were not in charge, in recorded order.
  List<String> get supporting =>
      [for (final name in instructors) if (!inCharge.contains(name)) name];

  static List<String> _names(dynamic raw) =>
      [
        for (final name in (raw as List?) ?? const [])
          if (!isPlaceholderName('$name')) '$name',
      ];

  factory CourseOffering.fromMap(String term, Map<String, dynamic> map) {
    return CourseOffering(
      term: term,
      instructors: _names(map['instructors']),
      inCharge: _names(map['ic']),
      sections: (map['sections'] as num?)?.toInt() ?? 0,
    );
  }
}

/// One person's history with one course. [terms] runs oldest to newest.
typedef CourseTeacher = ({String name, List<String> terms, int timesInCharge});

/// Everyone who taught in [offerings], most recent first, whoever ran it ahead of others.
List<CourseTeacher> teachersOf(Iterable<CourseOffering> offerings) {
  final terms = <String, List<String>>{};
  final inCharge = <String, int>{};
  for (final o in [...offerings]..sort((a, b) => a.term.compareTo(b.term))) {
    for (final name in {...o.inCharge, ...o.instructors}) {
      (terms[name] ??= []).add(o.term);
      if (o.inCharge.contains(name)) {
        inCharge[name] = (inCharge[name] ?? 0) + 1;
      }
    }
  }
  return [
    for (final e in terms.entries)
      (name: e.key, terms: e.value, timesInCharge: inCharge[e.key] ?? 0),
  ]..sort((a, b) {
    final recent = b.terms.last.compareTo(a.terms.last);
    if (recent != 0) return recent;
    final charge = b.timesInCharge.compareTo(a.timesInCharge);
    return charge != 0 ? charge : b.terms.length.compareTo(a.terms.length);
  });
}

/// One class can be listed under several departments' codes, as Digital Design
/// is under CS, ECE, EEE and INSTR F215. These find which codes are the same
/// course, going by title because the numbers alone can't say.
abstract final class CrossListing {
  static const _filler = {'and', 'for', 'of', 'the', 'in', 'to', 'its'};

  static List<String> _words(String title) => [
    for (final w in title.toLowerCase().split(RegExp('[^a-z0-9]+')))
      if (w.isNotEmpty && !_filler.contains(w)) w,
  ];

  // The booklet shortens freely: "Microproc", "Theo", "Prog".
  static bool _sameWord(String a, String b) =>
      a == b ||
      (a.length > 2 && b.length > 2 && (a.startsWith(b) || b.startsWith(a)));

  static bool same(String a, String b, String? Function(String code) titleOf) {
    final number = a.split(' ').last == b.split(' ').last;
    final x = _words(titleOf(a) ?? '');
    final y = _words(titleOf(b) ?? '');
    if (x.isEmpty || y.isEmpty) return number;
    // With the number agreeing too, the start of the title is enough:
    // "Study Project EEE" and "Study Project INSTR".
    if (!number && x.length != y.length) return false;
    final shorter = x.length < y.length ? x.length : y.length;
    final compare = number && shorter > 2 ? 2 : shorter;
    for (var i = 0; i < compare; i++) {
      if (!_sameWord(x[i], y[i])) return false;
    }
    return true;
  }

  /// [codes] gathered into courses, in the order they first appear.
  static List<List<String>> group(
    Iterable<String> codes,
    String? Function(String code) titleOf,
  ) {
    final groups = <List<String>>[];
    for (final code in codes) {
      final group =
          groups
              .where((g) => g.any((other) => same(code, other, titleOf)))
              .firstOrNull;
      group == null ? groups.add([code]) : group.add(code);
    }
    return groups;
  }

  /// `CS, ECE, EEE F215`, or the codes in full when the numbers differ.
  static String label(List<String> codes) {
    final numbers = {for (final c in codes) c.split(' ').last};
    if (codes.length < 2 || numbers.length > 1) return codes.join(', ');
    final departments = [
      for (final c in codes) c.substring(0, c.lastIndexOf(' ')),
    ];
    return '${departments.join(', ')} ${numbers.first}';
  }
}

/// Every term one course ran in, oldest first.
class CourseTimeline {
  CourseTimeline({required this.courseCode, required this.offerings});

  final String courseCode;

  /// The terms this course ran in, chronological and never empty. Titles and
  /// credits come from `CoursesMasterService`.
  final List<CourseOffering> offerings;

  String get lastOfferedTerm => offerings.last.term;
  String get firstOfferedTerm => offerings.first.term;
  int get timesOffered => offerings.length;

  /// Distinct instructors across every term, most recent first — which is the
  /// order that answers "who teaches this" rather than "who ever did".
  List<String> get instructors {
    final seen = <String>{};
    final names = <String>[];
    for (final offering in offerings.reversed) {
      for (final name in offering.instructors) {
        if (seen.add(name)) names.add(name);
      }
    }
    return names;
  }

  CourseOffering? offeringIn(String term) {
    for (final offering in offerings) {
      if (offering.term == term) return offering;
    }
    return null;
  }

  /// Real semesters since this course last ran; 0 means it is running now.
  int termsSinceOffered(List<String> terms) {
    if (terms.isEmpty) return 0;
    return Terms.distance(lastOfferedTerm, terms.last) ??
        terms.length - 1 - terms.indexOf(lastOfferedTerm);
  }

  /// True when the history has never seen this course before the newest term —
  /// as far as the record goes, it is new.
  bool isNewIn(List<String> terms) =>
      terms.isNotEmpty && firstOfferedTerm == terms.last;
}

/// Every course one instructor taught, and when.
class InstructorTimeline {
  InstructorTimeline({
    required this.name,
    required this.coursesByTerm,
    required this.inChargeByTerm,
  });

  /// Canonical, upper-cased — matched to Faculty by personKey.
  final String name;

  /// Term id to the course codes taught in it. Only terms they taught in.
  final Map<String, List<String>> coursesByTerm;

  /// The subset of [coursesByTerm] they were instructor-in-charge of — the
  /// difference between running a course and teaching a section of it.
  final Map<String, List<String>> inChargeByTerm;

  bool wasInChargeOf(String term, String courseCode) =>
      inChargeByTerm[term]?.contains(courseCode) ?? false;

  /// Distinct courses they have ever run, however many terms ago.
  late final Set<String> everInCharge = {
    for (final codes in inChargeByTerm.values) ...codes
  };

  late final String displayName = titleCaseName(name);

  /// Chronological.
  late final List<String> terms = coursesByTerm.keys.toList()..sort();

  String get lastActiveTerm => terms.last;

  late final List<String> courses = () {
    final seen = <String>{};
    // Reversed so the courses they teach now lead the list.
    for (final term in terms.reversed) {
      seen.addAll(coursesByTerm[term]!);
    }
    return seen.toList();
  }();

  int termsSinceActive(List<String> allTerms) {
    if (allTerms.isEmpty) return 0;
    return Terms.distance(lastActiveTerm, allTerms.last) ??
        allTerms.length - 1 - allTerms.indexOf(lastActiveTerm);
  }

  String get searchText => displayName.toLowerCase();
}

/// A campus's whole offering record, assembled from the history bundle.
class CourseHistory {
  const CourseHistory({
    required this.terms,
    required this.courses,
    required this.instructors,
    this.spellings = const {},
  });

  static const empty =
      CourseHistory(terms: [], courses: [], instructors: []);

  /// Chronological. The last entry is the term the app currently holds a
  /// timetable for, which every "is it offered now" answer is relative to.
  final List<String> terms;

  /// Sorted by course code.
  final List<CourseTimeline> courses;

  /// Sorted by name.
  final List<InstructorTimeline> instructors;

  /// [personKey] of each way a name is written, to the [InstructorTimeline]
  /// it belongs to.
  final Map<String, String> spellings;

  /// The same for every spelling of one person.
  String keyOf(String name) {
    final key = personKey(name);
    return spellings[key] ?? key;
  }

  bool get isEmpty => terms.isEmpty;
  String? get currentTerm => terms.isEmpty ? null : terms.last;

  /// Builds the course and instructor views from the bundle's `{term, courses}`
  /// entries, written by `record_term_offerings` in functions-python/main.py.
  factory CourseHistory.fromBundle(List<Map<String, dynamic>> entries) {
    final terms = <String>[];
    final offeringsByCourse = <String, List<CourseOffering>>{};
    final coursesByInstructor = <String, Map<String, List<String>>>{};
    final inChargeByInstructor = <String, Map<String, List<String>>>{};

    // Chronological regardless of how the bundle was ordered, because
    // "last offered" is read straight off the end of each course's list.
    final sorted = [...entries]..sort(
        (a, b) => (a['term'] as String).compareTo(b['term'] as String));

    final people = resolveNames([
      for (final entry in sorted)
        for (final course in ((entry['courses'] as Map?) ?? const {}).values)
          for (final name in [
            ...CourseOffering._names(course['instructors']),
            ...CourseOffering._names(course['ic']),
          ])
            name,
    ]);
    List<String> named(List<String> names) =>
        {for (final name in names) ...?people[name]}.toList();

    for (final entry in sorted) {
      final term = entry['term'] as String;
      final courses = (entry['courses'] as Map?) ?? const {};
      if (courses.isEmpty) continue;
      terms.add(term);

      for (final course in courses.entries) {
        final code = docIdToCourseCode(course.key.toString());
        final raw = CourseOffering.fromMap(
            term, Map<String, dynamic>.from(course.value as Map));
        final offering = CourseOffering(
          term: term,
          instructors: named(raw.instructors),
          inCharge: named(raw.inCharge),
          sections: raw.sections,
        );
        offeringsByCourse.putIfAbsent(code, () => []).add(offering);

        for (final name in offering.instructors) {
          coursesByInstructor
              .putIfAbsent(name, () => {})
              .putIfAbsent(term, () => [])
              .add(code);
        }
        for (final name in offering.inCharge) {
          inChargeByInstructor
              .putIfAbsent(name, () => {})
              .putIfAbsent(term, () => [])
              .add(code);
        }
      }
    }

    final courses = [
      for (final entry in offeringsByCourse.entries)
        CourseTimeline(courseCode: entry.key, offerings: entry.value)
    ]..sort((a, b) => a.courseCode.compareTo(b.courseCode));

    final instructors = [
      for (final entry in coursesByInstructor.entries)
        InstructorTimeline(
          name: entry.key,
          coursesByTerm: entry.value,
          inChargeByTerm: inChargeByInstructor[entry.key] ?? const {},
        )
    ]..sort((a, b) => a.name.compareTo(b.name));

    return CourseHistory(
        terms: terms,
        courses: courses,
        instructors: instructors,
        spellings: {
          for (final MapEntry(key: name, value: who) in people.entries)
            if (who.length == 1) personKey(name): personKey(who.single),
        });
  }
}

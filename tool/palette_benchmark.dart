import 'dart:convert';
import 'dart:io';
import 'package:fuzzy/fuzzy.dart';
import 'package:timetable_maker/services/core/course_search_index.dart';

void main() {
  final rows =
      jsonDecode(
            File('scripts/acad-drives/bulletin-titles.json').readAsStringSync(),
          )
          as List;
  final courses = [
    for (final row in rows) (row[1] as String, row[0] as String),
  ];
  final index = CourseSearchIndex(courses);
  final full = Fuzzy<(String, String)>(
    courses,
    options: FuzzyOptions(
      threshold: .29,
      distance: 200,
      keys: [WeightedKey(name: 'title', getter: (c) => c.$2, weight: 1)],
    ),
  );
  const groups = {
    'Course codes': {'csf212': 'CS F212', 'cs-f372': 'CS F372', 'cs f303': 'CS F303'},
    'Nicknames': {'dbms': 'CS F212', 'oop': 'CS F213', 'disco': 'CS F222'},
    'Department qualifiers': {'me fluid mechanics': 'ME F212',
      'ce fluid mecanics': 'CE F231', 'che fluid mechanics': 'CHE F212'},
  };
  const typos = {
    'databse systems': 'CS F212',
    'opreating systems': 'CS F372',
    'computer netwroks': 'CS F303',
    'compruter programming': 'CS F111',
    'thermodynamcs': 'BITS F111',
    'aircarft design': 'AN F321',
    'machne learning': 'BITS F464',
    'artifical inteligence': 'CS F407',
    'digitial design': 'CS F215',
    'fluid mecanics and machines': 'AN F211',
  };
  stdout.writeln('${courses.length} bulletin entries');
  for (final group in groups.entries) {
    var wrong = 0;
    for (final expected in group.value.entries) {
      final first = index.search(expected.key).firstOrNull?.code;
      if (first != expected.value) {
        wrong++;
        stdout.writeln('Unexpected first result for ${expected.key} → $first');
      }
    }
    stdout.writeln('${group.key} · $wrong wrong first results / ${group.value.length}');
  }
  final shared = index.search('fluid mecanics');
  stdout.writeln('Ambiguous title · ${shared.map((hit) => hit.code).join(", ")}');
  for (final (name, queries, lookup)
      in <(String, Iterable<String>, List<String> Function(String))>[
        (
          'Exact',
          ['dbms', 'csf212', 'database', 'engineering', 'cs', 'computer'],
          (q) => index.search(q).map((m) => m.code).toList(),
        ),
        (
          'All titles, fuzzy',
          typos.keys,
          (q) => full.search(q, 3).map((m) => m.item.$1).toList(),
        ),
        (
          'Shortlist, fuzzy',
          typos.keys,
          (q) => index.search(q).map((m) => m.code).toList(),
        ),
      ]) {
    var first = 0, topThree = 0;
    final times = <int>[];
    for (final q in queries) {
      final results = lookup(q);
      if (results.firstOrNull == typos[q]) first++;
      if (results.take(3).contains(typos[q])) topThree++;
      if (typos.containsKey(q) && !results.contains(typos[q])) {
        stdout.writeln('Missed $q → $results');
      }
    }
    for (var round = 0; round < 13; round++) {
      for (final q in queries) {
        final sw = Stopwatch()..start();
        lookup(q);
        if (round >= 3) times.add(sw.elapsedMicroseconds);
      }
    }
    times.sort();
    stdout.writeln(
      '$name  median ${times[times.length ~/ 2]} µs  p95 ${times[(times.length * .95).ceil() - 1]} µs'
      '${name == "Exact" ? "" : "  top 1 $first  top 3 $topThree / ${queries.length}"}',
    );
  }
}

import '../constants/course_nicknames.dart';
import '../constants/title_words.dart';
import 'name_utils.dart';

/// Whether [query] is part of a course's code or title, or what students call
/// it: "cs f211", "data struct" and "dsa" all find the same one. Words can come
/// in any order. [also] is searched too, for the instructors.
bool courseMatches(String code, String title, String query, {String Function()? also}) {
  final asked = _asked?.query == query ? _asked! : _asked = (
    query: query,
    terms: [
      for (final t in searchTerms(query)) (t, readableTitle(t.toUpperCase()).toLowerCase()),
    ],
    nicknamed: courseNicknames[query.trim().toLowerCase()],
  );
  final terms = asked.terms;
  if (terms.isEmpty) return true;
  if (asked.nicknamed?.containsKey(code) ?? false) return true;
  final text = _searchable[(code, title)] ??= _spellOut(code, title);
  bool has(String text, (String, String) term) =>
      text.contains(term.$1) || text.contains(term.$2);
  if (terms.every((t) => has(text, t))) return true;
  if (also == null) return false;
  final full = '$text ${_plain(also())}';
  return terms.every((t) => has(full, t));
}

/// The last query taken apart: a list asks about the same one for every course.
({String query, List<(String, String)> terms, Map<String, List<String>>? nicknamed})? _asked;

final _searchable = <(String, String), String>{};
final _apostrophes = RegExp(r"[’']");
final _punctuation = RegExp(r'[^\p{L}\p{N}]+', unicode: true);

/// "MATH-F113" and "Probability & Statistics" as plain words with spaces.
String _plain(String text) =>
    text.toLowerCase().replaceAll(_apostrophes, '').replaceAll(_punctuation, ' ').trim();

/// The words of [query] that must all be found. "And" and its like only count
/// when nothing else was typed, as titles have "&".
List<String> searchTerms(String query) {
  final all = _plain(query).split(' ').where((t) => t.isNotEmpty).toList();
  final telling = [for (final t in all) if (!_fillers.contains(t)) t];
  return telling.isEmpty ? all : telling;
}

const _fillers = {'and', 'of', 'the', 'for', 'in', 'to'};

String _spellOut(String code, String title) {
  final plainCode = _plain(code);
  final words = _plain(title).split(' ');
  return [
    plainCode,
    plainCode.replaceAll(' ', ''),
    words.join(' '),
    for (final w in words)
      if (titleWords[w] case final full?) full,
  ].join(' ');
}

/// Whether every word of [query] is a slip away from one in the title: for when
/// nothing matched as typed. Short words are left alone, being near too many.
bool courseNearlyMatches(String code, String title, String query) {
  final terms = searchTerms(query);
  final words = (_searchable[(code, title)] ??= _spellOut(code, title)).split(' ');
  return terms.isNotEmpty &&
      terms.any((t) => t.length > 4) &&
      terms.every((t) => words.any((w) =>
          w.startsWith(t) || t.length > 4 && _slips(t, w) <= (t.length > 7 ? 2 : 1)));
}

/// Letters to add, drop, change or swap with the next to turn [a] into [b].
int _slips(String a, String b) {
  if ((a.length - b.length).abs() > 2) return 9;
  var before = <int>[], last = [for (var j = 0; j <= b.length; j++) j];
  for (var i = 1; i <= a.length; i++) {
    final row = [i];
    for (var j = 1; j <= b.length; j++) {
      var best = [
        last[j] + 1,
        row[j - 1] + 1,
        last[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
      ].reduce((x, y) => x < y ? x : y);
      if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] && before[j - 2] + 1 < best) {
        best = before[j - 2] + 1;
      }
      row.add(best);
    }
    before = last;
    last = row;
  }
  return last.last;
}

import 'package:fuzzy/fuzzy.dart';
import '../../constants/course_nicknames.dart';

typedef CourseMatch = ({String code, double score, bool approximate});

class _Key {
  _Key(this.id, String name)
    : code = id.toLowerCase(),
      compactCode = id.toLowerCase().replaceAll(' ', ''),
      title = name.toLowerCase(),
      text = '$id $name'.toLowerCase();
  final String id, code, compactCode, title, text;
}

/// Built lazily for one snapshot of the campus catalogue.
class CourseSearchIndex {
  CourseSearchIndex(Iterable<(String, String)> courses)
    : _keys = [for (final (id, title) in courses) _Key(id, title)];
  final List<_Key> _keys;

  static int _compare(CourseMatch a, CourseMatch b) {
    final rank = b.score.compareTo(a.score);
    return rank != 0 ? rank : a.code.compareTo(b.code);
  }

  late final _departments = {for (final k in _keys) k.code.split(' ').first};
  List<CourseMatch> search(String query, {Set<String> departments = const {},
      Set<String> offered = const {}}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return [
        for (final c in _keys.take(8))
          (code: c.id, score: 10.0, approximate: false),
      ];
    }
    const aliases = <String, String>{
      'dsa': 'data structures',
      'oop': 'object oriented',
      'oops': 'object oriented',
      'dbms': 'database systems',
      'os': 'operating systems',
      'cn': 'computer networks',
      'toc': 'theory of computation',
      'disco': 'discrete structures',
      'm3': 'mathematics iii',
      'prob': 'probability and statistics',
      'laca': 'linear algebra',
      'thermo': 'thermodynamics',
      'trw': 'technical report writing',
      'evs': 'environmental studies',
      'poe': 'principles of economics',
      'pom': 'principles of management',
      'es': 'electrical sciences',
      'cp': 'computer programming',
      'dd': 'digital design',
      'mpi': 'microprocessors',
      'arch': 'computer architecture',
      'ppl': 'principles of programming languages',
      'ml': 'machine learning',
      'ai': 'artificial intelligence',
      'nlp': 'natural language',
      'cv': 'computer vision',
    };
    final words = q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final contextual = words.isNotEmpty ? courseNicknames[words.first] : null;
    final nick =
        courseNicknames[q] ??
        (contextual != null && contextual.length > 1 ? contextual : null);
    final expandedQ = aliases[q];
    final compactQ = q.replaceAll(RegExp(r'[ -]'), '');
    if (compactQ.isEmpty) return const [];

    // Prefer an explicit department qualifier to profile defaults.
    final qualifier = words.length > 1 && _departments.contains(words.first) &&
        RegExp(r'^[a-z]{2,}$').hasMatch(words[1]) ? words.first : null;
    final titleQuery = qualifier == null ? q : words.skip(1).join(' ');
    double contextScore(_Key c) =>
        (offered.contains(c.id) ? .4 : 0) +
        (departments.contains(c.id.split(' ').first) ? .2 : 0);
    final matches = <CourseMatch>[];
    for (final c in _keys) {
      final code = c.code;
      final compactCode = c.compactCode;
      final title = c.title;
      double score = 0;
      if (compactCode == compactQ) {
        score = 96;
      } else if (qualifier != null && code.startsWith('$qualifier ') &&
          (title.contains(titleQuery) || courseNicknames[titleQuery]?.containsKey(c.id) == true)) {
        score = 94;
      } else if (nick != null && nick.containsKey(c.id)) {
        score = nick[c.id]!.any(words.contains) ? 95 : 91;
      } else if (compactCode.startsWith(compactQ)) {
        score = 86;
      } else if (expandedQ != null && title.contains(expandedQ)) {
        score = 82;
      } else if (title == q) {
        score = 81;
      } else if (title.startsWith(q)) {
        score = 78;
      } else if (code.contains(q) || compactCode.contains(compactQ)) {
        score = 70;
      } else if (title.contains(q)) {
        score = 58;
      } else if (qualifier == null && words.length >= 2 && words.every((w) => c.text.contains(w))) {
        score = 55;
      }
      if (score <= 0) continue;
      if (score < 96) score += contextScore(c);
      final hit = (code: c.id, score: score, approximate: false);
      if (matches.length == 8 && _compare(hit, matches.last) >= 0) continue;
      final i = matches.indexWhere((other) => _compare(hit, other) < 0);
      matches.insert(i < 0 ? matches.length : i, hit);
      if (matches.length > 8) matches.removeLast();
    }
    if (matches.isNotEmpty ||
        q.length < 5 ||
        q.length > 30 ||
        !RegExp(r'^[a-z]+(?: [a-z]+)*$').hasMatch(q) ||
        nick != null ||
        expandedQ != null) {
      return matches;
    }
    if (titleQuery.length < 5) return [];
    return _similarTitles(titleQuery, qualifier, contextScore);
  }

  // Only plain title misses reach this path. Bound the cost of Bitap even for
  // broad queries by shortlisting titles with shared three-letter fragments.
  List<CourseMatch> _similarTitles(String q, String? department, double Function(_Key) contextScore) {
    final fragments = {
      for (var i = 0; i < q.length - 3; i += 3) q.substring(i, i + 3),
      q.substring(q.length - 3),
    };
    final buckets = List.generate(fragments.length + 1, (_) => <_Key>[]);
    for (final key in _keys) {
      if (department != null && !key.code.startsWith('$department ')) continue;
      var overlap = 0;
      for (final fragment in fragments) {
        if (key.title.contains(fragment)) overlap++;
      }
      if (overlap > 0) buckets[overlap].add(key);
    }
    final candidates =
        buckets.reversed.expand((items) => items).take(40).toList();
    final fuzzy = Fuzzy<_Key>(
      candidates,
      options: FuzzyOptions(
        threshold: .29,
        distance: 200,
        isCaseSensitive: true,
        keys: [WeightedKey(name: 'title', getter: (c) => c.title, weight: 1)],
      ),
    );
    final hits = [
      for (final result in fuzzy.search(q))
        (
          code: result.item.id,
          score:
              39.0 + contextScore(result.item) -
              result.score * 30 -
              (result.item.title.length - q.length).abs() * .05,
          approximate: true,
        ),
    ]..sort(_compare);
    return hits.take(3).toList();
  }
}

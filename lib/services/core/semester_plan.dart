import '../../utils/course_code.dart';
import 'plan_journal.dart';

/// A fixed starting half-year prevents saved plans shifting at rollover.
class SemesterPlan {
  const SemesterPlan(this.key, this.name, this.start);
  final String key, name;
  final int start;
  static const index = 'semesterIndex';
  static const main = 'semesters';

  static int firstTerm(String term, int? batch, DateTime now) {
    final match = RegExp(
      r'^(\d{4})-(?:\d{2}|\d{4})(?:_sem|-)([12])$',
    ).firstMatch(term);
    final current =
        match == null
            ? now.year * 2 - (now.month < 7 ? 1 : 0)
            : int.parse(match[1]!) * 2 + int.parse(match[2]!) - 1;
    return batch != null && batch * 2 > current ? batch * 2 : current;
  }

  int number(int i, int? batch) =>
      batch == null || batch * 2 > start ? i + 1 : start - batch * 2 + i + 1;
  String label(int i, int? batch) {
    final year = (start + i) ~/ 2;
    final half = (start + i) % 2 + 1;
    final prefix =
        batch == null || batch * 2 > start
            ? ''
            : 'Y${(number(i, batch) + 1) ~/ 2} · ';
    return '${prefix}Sem $half · $year–${(year + 1).toString().substring(2)}';
  }

  String get encoded => '$key|$start|$name';
  static List<SemesterPlan> decode(List<String> rows, int fallback) {
    final plans = {main: SemesterPlan(main, 'Main plan', fallback)};
    for (final row in rows) {
      final parts = row.split('|');
      if (parts.length < 3 ||
          !RegExp(r'^semesters(?:\.\d+)?$').hasMatch(parts.first)) {
        continue;
      }
      final start = int.tryParse(parts[1]);
      final name = parts.skip(2).join('|').trim();
      if (start != null && start >= 4000 && start < 4400 && name.isNotEmpty) {
        plans[parts.first] = SemesterPlan(parts.first, name, start);
      }
    }
    return plans.values.toList();
  }

  static List<List<String>> unpack(List<String> rows) =>
      rows.isEmpty
          ? List.generate(4, (_) => <String>[])
          : rows
              .map((row) => row.split('|').where((s) => s.isNotEmpty).toList())
              .toList();
  static List<String> pack(List<List<String>> terms) =>
      terms.map((t) => t.join('|')).toList();

  static int? position(List<List<String>> terms, Iterable<String> codes) {
    final keys = codes.map(normalizeCourseCode).toSet();
    final i = terms.indexWhere(
      (term) => term.any((code) => keys.contains(normalizeCourseCode(code))),
    );
    return i < 0 ? null : i;
  }

  Future<bool> register(StudentStore store) async {
    final before = await store.list(index);
    if (before.any((row) => row.startsWith('$key|'))) return true;
    return store.patch(index, before, [...before, encoded]);
  }
}

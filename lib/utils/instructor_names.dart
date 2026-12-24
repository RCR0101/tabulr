import 'dart:math';

/// Spellings the rules below can't be sure of, checked by hand: wrong to right.
const _checked = {
  'BANDHAN BANDHU MAJU': 'BANDHAN BANDHU MAJUMDAR',
  'RAMAKRISHNAN G': 'RAMAKRISHNAN GANESAN',
  'CHANCHAL CHAKRAVART': 'CHANCHAL CHAKRAVARTHY',
  'CHETAN KUMAR V': 'CHETAN KUMAR VUDADHA',
  'ARANYA BHUTI BHATTACH': 'ARANYA BHUTI BHATTACHARJEE',
  'ARANYA BHUTI BHATTACHERJEE': 'ARANYA BHUTI BHATTACHARJEE',
  'BALASUBRAMANIAN M': 'BALASUBRAMANIAN MALAYAPPAN',
  'PRASANT KUMAR P': 'PRASANT KUMAR PATTNAIK',
  'VENKATESWARAN R': 'VENKATESWARAN RAJAGOPALAN',
  'KARUMBAIAH CHAPPANDA': 'KARUMBAIAH CHAPPANDA NANA',
  'PRATYUSHA CHATTOPADH': 'PRATYUSHA CHATTOPADHYAY',
  'PRATYUSHA CHATTOPADHY': 'PRATYUSHA CHATTOPADHYAY',
  'PRATYUSHA CHATTOPADHYAA': 'PRATYUSHA CHATTOPADHYAY',
  'PARDHA SARADHI': 'PARDHA SARADHI GURUGUBELLI VENKATA',
  'PARDHA SARADHI GURUGUBELLI': 'PARDHA SARADHI GURUGUBELLI VENKATA',
  'ANNE LOHITHA ALIAS': 'ANNE LOHITHA ALIAS ANUHYA',
  'RAMASWAMY VENKATAKR': 'RAMASWAMY VENKATAKRISHNAN',
  'PRATYUSH CHAKRABORT': 'PRATYUSH CHAKRABORTY',
  'PRABAKARAN SARAVANA': 'PRABAKARAN SARAVANAN',
  'RAGHUNATH REDDY M': 'RAGHUNATH REDDY MADIREDDY',
  'G PRASHANTH KUMAR': 'G PRASHANTH KUMAR REDDY',
  'SHREYA SHASHANK': 'SHREYA SHASHANK CHAUHAN',
  'BOLLAREDDY SRIVARSHA': 'BOLLAREDDY SRIVARSHA REDDY',
  'AMMAVAJJULA SESHA SAI': 'SESHA SAI RAGHURAM AMMAVAJJALA',
  'AMMAVAJJULA SESHA SAI RAGHURAM': 'SESHA SAI RAGHURAM AMMAVAJJALA',
  'PRASHANT WALI': 'PRASHANT K WALI',
  'ONKAR KULKARNI': 'ONKAR P KULKARNI',
  'OMKAR KULKARNI': 'ONKAR P KULKARNI',
  'MINI THOMAS': 'MINI THOMAS P',
  'GOPAL KRISHNA KAMATH': 'GOPAL KRISHNA KAMATH M',
  'SWATI PATRO': 'P SWATI PATRO',
  'TATHAGAT RAY': 'TATHAGATA RAY',
  'SUBHASH N. KARBELKAR': 'SUBASH N. KARBELKAR',
  'MAYA VINAY': 'MAYA VINAI',
  'AMRITHA PRIYADARSHINI': 'AMRITA PRIYADARSHINI',
  'BALRAM GHOSH': 'BALARAM GHOSH',
  'NIKUMANI CHOUDHARY': 'NIKUMANI CHOUDHURY',
  'DEBOPAM CHAKRABORTH': 'DEBOPAM CHAKRABORTY',
  'DEBOPAM CHAKRABORTHY': 'DEBOPAM CHAKRABORTY',
  'SRINIVAS PRASAD K': 'K SRINIVASA PRASAD',
  'SHREYA SARKER': 'SHREYA SARKAR',
  'SURYODAY PRADHAN': 'SURYODAY PRODHAN',
  'KHETMALIS YOGESH': 'KHETMALIS YOGESH MAHADU',
  'CHALUVADI V NAGA': 'CHALUVADI V NAGA BHASKAR',
  'SUBRAHMANYA BHIMA SANKAR': 'SUBRAHMANYA BHIMA SANKAR DAVULURI',
  'MANISH LAXMINARAYAN': 'MANISH LAXMINARAYAN BHAIY',
  'SAI SESHA CHALAPATHI ..': 'SAI SESHA CHALAPATHI GA..',
  'SUDDATTA BANERJEE': 'SUDATTA BANERJEE',
  'PUROHIT NISARG BHARATBHI': 'PUROHIT NISARG BHARATBHAI',
  'SUSHIL BUNIA': 'SUSHIL BHUNIA',
  'SUHAIB IMTIAZ': 'SUHAIB IMTIYAZ',
  'YUVARAJ SINGH': 'YUVRAJ SINGH',
};

/// The booklet's spellings of its instructors, gathered into people. Maps every
/// name to who it means: one person, or several when a comma was missed out.
///
/// Only sure or [_checked] matches are joined. "Anil Kumar B M" and "P Anil Kumar" stay apart.
Map<String, List<String>> resolveNames(Iterable<String> names) {
  final all = names.toSet().toList();
  final parent = {for (final n in all) n: n};
  String root(String n) {
    while (parent[n] != n) {
      n = parent[n]!;
    }
    return n;
  }

  // The fuller name speaks for both; for equal ones, the later spelling.
  void join(String a, String b) {
    a = root(a);
    b = root(b);
    if (a == b) return;
    final keepA = _bare(a).length > _bare(b).length;
    parent[keepA ? b : a] = keepA ? a : b;
  }

  // "TRINATH JAMMA" and "JAMMA TRINATH"; "ABHIJITH VJ" and "ABHIJITH V J".
  final seen = <String, String>{};
  for (final name in all) {
    final words = _words(name);
    final letters = [
      for (final w in words)
        if (w.length < 4 && !w.contains(RegExp('[AEIOU]'))) ...w.split('') else w,
    ]..sort();
    final joined = words.join();
    for (final key in [
      letters.join(' '),
      if (joined.length > 7) joined,
    ]) {
      join(name, seen['$key${_tag(name)}'] ??= name);
    }
  }

  // "BANDHAN BANDHU MAJUM" is "BANDHAN BANDHU MAJUMDAR" cut short.
  for (final MapEntry(key: name, value: longer) in cutShort(all).entries) {
    if (_bare(name).length < 20) continue;
    final people = {for (final n in longer) root(n)};
    if (people.length == 1) join(name, people.single);
  }

  for (final MapEntry(key: wrong, value: right) in _checked.entries) {
    if (!parent.containsKey(wrong) || !parent.containsKey(right)) continue;
    // The checked spelling leads, whichever one the rules had picked.
    final a = root(wrong);
    final b = root(right);
    parent[a] = parent[b] = parent[right] = right;
  }

  final byWords = {
    for (final n in all)
      if (_words(n).length > 1) _words(n).join(' '): n,
  };
  return {
    for (final name in all)
      name: [
        ...{
          for (final part in _split(name, byWords) ?? [name]) _tidy(root(part)),
        },
      ],
  };
}

/// Names that stop in the middle of a word some longer name finishes, each with
/// the fullest names it could be.
Map<String, List<String>> cutShort(Iterable<String> names) {
  final bare = {for (final n in names) n: _bare(n)};
  final sorted = [...bare.keys]..sort((a, b) => bare[a]!.compareTo(bare[b]!));
  final out = <String, List<String>>{};
  for (var i = 0; i < sorted.length; i++) {
    final short = bare[sorted[i]]!;
    final longer = <String>[];
    for (var j = i + 1; j < sorted.length; j++) {
      final full = bare[sorted[j]]!;
      if (!full.startsWith(short)) break;
      if (full.length > short.length && _tag(sorted[i]) == _tag(sorted[j])) {
        longer.add(sorted[j]);
      }
    }
    if (longer.any((n) => bare[n]![short.length] != ' ')) {
      out[sorted[i]] = [
        for (final n in longer)
          if (!longer.any(
            (o) =>
                bare[o]!.length > bare[n]!.length &&
                bare[o]!.startsWith(bare[n]!),
          ))
            n,
      ];
    }
  }
  return out;
}

/// [name] as two or more people who are each listed elsewhere, when there is
/// exactly one way to read it so.
List<String>? _split(String name, Map<String, String> known) {
  final words = _words(name);
  if (words.length < 5) return null;
  final ways = <List<String>>[];
  void read(int from, List<String> found) {
    if (from == words.length) {
      if (found.length > 1) ways.add(found);
      return;
    }
    for (var to = from + 2; to <= min(words.length, from + 6); to++) {
      final hit = known[words.sublist(from, to).join(' ')];
      if (hit != null && hit != name) read(to, [...found, hit]);
    }
  }

  read(0, const []);
  return ways.length == 1 ? ways.single : null;
}

/// Without an email address, or the whole name given twice.
String _tidy(String name) {
  final clean = name.replaceFirst(RegExp(r'\s*<.*$'), '').trim();
  final half = clean.length ~/ 2;
  return clean.length.isOdd &&
          clean[half] == ' ' &&
          clean.substring(0, half) == clean.substring(half + 1)
      ? clean.substring(0, half)
      : clean;
}

String _tag(String name) => name.contains('(RS)') ? '(RS)' : '';

String _bare(String name) => _words(name).join(' ');

List<String> _words(String name) => name
    .toUpperCase()
    .replaceFirst(RegExp(r'\s*<.*$'), '')
    .replaceFirst(RegExp(r'\s*\([^)]*\)?\s*$'), '')
    .split(RegExp('[^A-Z]+'))
    .where((w) => w.isNotEmpty)
    .toList();

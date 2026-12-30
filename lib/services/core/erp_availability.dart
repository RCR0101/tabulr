import 'dart:convert';

/// A snapshot is advisory only. It must never enter the saved plan or its marks.
class ErpAvailability {
  final String state;
  final Map<String, String> sections;
  final List<String> skipped;
  final String? current;
  final DateTime? checked;
  final DateTime? next;
  final int total;
  final int processed;
  const ErpAvailability(
    this.state, {
    this.sections = const {},
    this.skipped = const [],
    this.current,
    this.checked,
    this.next,
    this.total = 0,
    this.processed = 0,
  });

  bool get active =>
      const {'waiting', 'wrongTab', 'checking', 'connected'}.contains(state);

  static String? plan(String campus, String term, Iterable<String> courses) {
    final match = RegExp(r'^(20\d\d)-(20\d\d)_sem([12])$').firstMatch(term);
    if (match == null || int.parse(match[2]!) != int.parse(match[1]!) + 1) {
      return null;
    }
    final codes = courses.toSet().toList()..sort();
    if (codes.isEmpty ||
        codes.length > 40 ||
        codes.any(
          (c) => !RegExp(r'^[A-Z]{2,8} [A-Z]\d{3}(?:[A-Z]|-\d)?$').hasMatch(c),
        )) {
      return null;
    }
    return jsonEncode({
      'campus': campus,
      'term':
          '${match[3] == '1' ? 'FIRST' : 'SECOND'} SEMESTER ${match[1]}-${match[2]}',
      'codes': codes,
    });
  }

  static ErpAvailability parse(String raw, Set<String> codes, DateTime now) {
    final data = jsonDecode(raw) as Map;
    final state = data['state'] as String;
    if (state != 'connected' && state != 'checking') {
      return ErpAvailability(state);
    }
    final sections = <String, String>{};
    DateTime? checked;
    final received = <String>{};
    final skipped = <String>{
      for (final code in data['skipped'] as List)
        if (codes.contains(code)) code as String,
    };
    for (final result in data['snapshots'] as List) {
      final code = result['code'] as String;
      if (!codes.contains(code)) continue;
      received.add(code);
      final stamp = DateTime.fromMillisecondsSinceEpoch(result['at'] as int);
      if (stamp.isAfter(now) ||
          now.difference(stamp) >= const Duration(minutes: 15)) {
        skipped.add(code);
        continue;
      }
      if (checked == null || stamp.isBefore(checked)) checked = stamp;
      for (final row in result['sections'] as List) {
        final id = row['id'] as String;
        final status = row['status'] as String;
        if (!id.startsWith('$code ') ||
            !RegExp(
              r'^[A-Z]+\d+[A-Z]?$',
            ).hasMatch(id.substring(code.length + 1)) ||
            !const {'Open', 'Closed', 'Wait List'}.contains(status)) {
          continue;
        }
        final seats = row['seats'], capacity = row['capacity'];
        sections[id] =
            seats is int && capacity is int && seats >= 0 && seats <= capacity
                ? '$status · $seats of $capacity seats left'
                : status;
      }
    }
    final next = data['next'];
    return ErpAvailability(
      state,
      total: codes.length,
      processed: received.union(skipped).length,
      next:
          state == 'connected' &&
                  next is int &&
                  next > now.millisecondsSinceEpoch
              ? DateTime.fromMillisecondsSinceEpoch(next)
              : null,
      sections: sections,
      skipped: skipped.toList(),
      checked: checked,
      current:
          codes.contains(data['current']) ? data['current'] as String : null,
    );
  }
}

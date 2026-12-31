/// One acceptable course for a requirement. `type` is `pre` (must precede),
/// `co/pre` (may be taken alongside) or `nan` (unclear).
class Prerequisite {
  final String courseCode;
  final String type;

  Prerequisite({
    required this.courseCode,
    required this.type,
  });

  factory Prerequisite.fromMap(Map<String, dynamic> map) {
    return Prerequisite(
      courseCode: map['course_code'] ?? '',
      type: canonicalType(map['type']),
    );
  }

  /// Folds the source's other spellings ("co", "co-req", "pre/co") onto `pre`,
  /// `co/pre` and `nan`.
  static String canonicalType(dynamic raw) {
    switch (raw?.toString().trim().toLowerCase()) {
      case 'pre':
        return 'pre';
      case 'co/pre':
      case 'co':
      case 'co-req':
      case 'coreq':
      case 'pre/co':
        return 'co/pre';
      case 'nan':
        return 'nan';
      default:
        return 'nan'; // unrecognised → explicitly unclear, never a wrong guess
    }
  }

  Map<String, dynamic> toMap() {
    return {
      'course_code': courseCode,
      'type': type,
    };
  }
}

/// One requirement, satisfied by any one of its [options]. A course needs all
/// of its groups.
class PrerequisiteGroup {
  final List<Prerequisite> options;

  const PrerequisiteGroup(this.options);

  bool get isEmpty => options.isEmpty;
  bool get isNotEmpty => options.isNotEmpty;

  /// The relationship this requirement bears to the target course. Any one
  /// option is enough, so if they differ a `co/pre` option wins: the student can
  /// still meet the requirement by taking that one alongside.
  String get type {
    if (options.any((o) => o.type.toLowerCase() == 'co/pre')) return 'co/pre';
    if (options.any((o) => o.type.toLowerCase() == 'pre')) return 'pre';
    return options.isEmpty ? 'pre' : options.first.type;
  }

  /// Human-readable list of the acceptable codes, e.g. "ECE F211 / EEE F211".
  String get label => options.map((o) => o.courseCode).join(' / ');

  factory PrerequisiteGroup.fromMap(Map<String, dynamic> map) {
    final opts = (map['options'] as List?)
            ?.map((e) => Prerequisite.fromMap(e as Map<String, dynamic>))
            .toList() ??
        const [];
    return PrerequisiteGroup(opts);
  }

  Map<String, dynamic> toMap() => {
        'options': options.map((o) => o.toMap()).toList(),
      };
}

class CoursePrerequisites {
  final String courseCode;

  /// Requirement groups. Every group must be satisfied (AND); within a group,
  /// any one option suffices (OR).
  final List<PrerequisiteGroup> groups;
  final bool hasPrerequisites;

  /// What the ERP lists, recorded only for courses where it contradicts the
  /// published list in [groups]. Read it through [erpVariant].
  final List<PrerequisiteGroup> erpGroups;

  const CoursePrerequisites({
    required this.courseCode,
    required this.groups,
    required this.hasPrerequisites,
    this.erpGroups = const [],
  });

  /// The requirements in a sentence: "CHE F214 and CHE F243", "CE F311
  /// (alongside) or CE F320". "Nothing" when there are none.
  String get inWords {
    String option(Prerequisite p) =>
        p.type == 'co/pre' ? '${p.courseCode} (alongside)' : p.courseCode;
    final parts = [
      for (final g in groups)
        if (g.isNotEmpty)
          switch (g.options.map(option).toList()) {
            [final one] => one,
            [...final most, final last] =>
              groups.length > 1
                  ? 'one of ${most.join(', ')} or $last'
                  : '${most.join(', ')} or $last',
            _ => '',
          },
    ];
    return switch (parts) {
      [] => 'Nothing',
      [final one] => one,
      [...final most, final last] => '${most.join(', ')} and $last',
    };
  }

  /// The ERP's version of this course, or null when the two sources agree.
  CoursePrerequisites? get erpVariant {
    if (erpGroups.isEmpty || _signature(erpGroups) == _signature(groups)) {
      return null;
    }
    return CoursePrerequisites(
      courseCode: courseCode,
      groups: erpGroups,
      hasPrerequisites: true,
    );
  }

  static String _signature(List<PrerequisiteGroup> groups) =>
      (groups.map(_groupSignature).toList()..sort()).join('&');

  static String _groupSignature(PrerequisiteGroup g) =>
      ({for (final o in g.options) '${o.courseCode}:${o.type}'}.toList()
            ..sort())
          .join('|');

  /// Without exact repeats, which ask for nothing more.
  static List<PrerequisiteGroup> _distinct(Iterable<PrerequisiteGroup> groups) {
    final seen = <String>{};
    return [
      for (final g in groups)
        if (seen.add(_groupSignature(g))) g,
    ];
  }

  static List<PrerequisiteGroup> _groupsFrom(dynamic raw) => _distinct([
        for (final g in (raw as List?) ?? const [])
          PrerequisiteGroup.fromMap(g as Map<String, dynamic>),
      ].where((g) => g.isNotEmpty));

  /// Reads both the new grouped shape (`groups`) and the legacy flat shape
  /// (`prereqs` + `all_one`), converting the latter on the fly so the app keeps
  /// working before the data migration runs.
  factory CoursePrerequisites.fromMap(Map<String, dynamic> map) {
    final courseCode = map['course_code'] ?? '';

    if (map['groups'] != null) {
      final groups = _groupsFrom(map['groups']);
      return CoursePrerequisites(
        courseCode: courseCode,
        groups: groups,
        hasPrerequisites: map['has_prerequisites'] ?? groups.isNotEmpty,
        erpGroups: _groupsFrom(map['erp_groups']),
      );
    }

    // Legacy shape.
    final legacy = (map['prereqs'] as List?)
            ?.map((e) => Prerequisite.fromMap(e as Map<String, dynamic>))
            .toList() ??
        const <Prerequisite>[];
    final allOne = (map['all_one'] as String?)?.toLowerCase() == 'one';
    final groups = _distinct(legacyToGroups(legacy, allOne: allOne));
    return CoursePrerequisites(
      courseCode: courseCode,
      groups: groups,
      hasPrerequisites: map['has_prerequisites'] ?? groups.isNotEmpty,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'course_code': courseCode,
      'groups': _distinct(groups).map((g) => g.toMap()).toList(),
      'has_prerequisites': hasPrerequisites,
      if (erpGroups.isNotEmpty)
        'erp_groups': _distinct(erpGroups).map((g) => g.toMap()).toList(),
    };
  }

  /// Legacy → grouped conversion. A slash-joined code becomes one group of
  /// OR-options; `all_one` collapses the whole flat list into a single group.
  static List<PrerequisiteGroup> legacyToGroups(
    List<Prerequisite> legacy, {
    required bool allOne,
  }) {
    if (legacy.isEmpty) return const [];
    if (allOne) {
      return [PrerequisiteGroup(legacy.expand(_splitCrossListed).toList())];
    }
    return legacy
        .map((p) => PrerequisiteGroup(_splitCrossListed(p).toList()))
        .toList();
  }

  /// "EEE/INSTR F243" → [EEE F243, INSTR F243]; a plain code stays as-is.
  static Iterable<Prerequisite> _splitCrossListed(Prerequisite p) {
    final code = p.courseCode.trim();
    final m = RegExp(
      r'^([A-Z]{2,6}(?:/[A-Z]{2,6})+)\s+(F\d{3}[A-Z]?|G\d{3}[A-Z]?)$',
      caseSensitive: false,
    ).firstMatch(code);
    if (m == null) return [p];
    final number = m.group(2)!;
    return m
        .group(1)!
        .split('/')
        .map((dept) => Prerequisite(courseCode: '${dept.trim()} $number', type: p.type));
  }
}

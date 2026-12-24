import '../utils/name_utils.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

/// One course inside a minor's requirement list.
class MinorCourse {
  const MinorCourse({
    required this.code,
    this.title = '',
    this.units,
    this.alternatives = const [],
  });

  final String code;

  /// Equally acceptable substitutes. Match progress on [codes], never on [code]
  /// alone.
  final List<String> alternatives;

  /// Every code that satisfies this requirement, preferred one first.
  List<String> get codes => [code, ...alternatives];

  /// Filled in from the course master when the catalogue loads, not persisted
  /// — see [toMap]. Empty for a code the catalogue doesn't carry.
  final String title;

  /// The Bulletin's unit count, null where it gives none. Can differ from the
  /// course master's credits for the current offering.
  final int? units;

  /// Still reads a stored `title` so documents written before titles were
  /// dropped keep working until their next save.
  factory MinorCourse.fromMap(Map<String, dynamic> map) => MinorCourse(
        code: (map['code'] ?? '').toString(),
        title: (map['title'] ?? '').toString(),
        units: (map['units'] as num?)?.toInt(),
        alternatives: ((map['alternatives'] as List<dynamic>?) ?? [])
            .map((a) => a.toString())
            .toList(),
      );

  /// No title: the course master has it, and a copy could go stale.
  Map<String, dynamic> toMap() => {
        'code': code,
        if (units != null) 'units': units,
        if (alternatives.isNotEmpty) 'alternatives': alternatives,
      };

  MinorCourse copyWith({
    String? code,
    String? title,
    int? units,
    List<String>? alternatives,
  }) =>
      MinorCourse(
        code: code ?? this.code,
        title: title ?? this.title,
        units: units ?? this.units,
        alternatives: alternatives ?? this.alternatives,
      );
}

/// A named set of courses within a minor. The Bulletin's names vary, so this is
/// free text.
class MinorCourseGroup {
  const MinorCourseGroup({
    required this.name,
    required this.courses,
    this.required,
  });

  final String name;
  final List<MinorCourse> courses;

  /// How many of [courses] must be cleared: all for a core group, fewer for
  /// electives. Null means unknown, not zero.
  final int? required;

  /// True for a group you must clear outright, which is what "core" means in
  /// practice regardless of the label the Bulletin used.
  bool get isMandatory => required != null && required! >= courses.length;

  factory MinorCourseGroup.fromMap(Map<String, dynamic> map) =>
      MinorCourseGroup(
        name: (map['name'] ?? '').toString(),
        courses: ((map['courses'] as List<dynamic>?) ?? [])
            .map((c) => MinorCourse.fromMap(Map<String, dynamic>.from(c as Map)))
            .toList(),
        required: (map['required'] as num?)?.toInt(),
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'courses': courses.map((c) => c.toMap()).toList(),
        if (required != null) 'required': required,
      };

  MinorCourseGroup copyWith({
    String? name,
    List<MinorCourse>? courses,
    int? required,
  }) =>
      MinorCourseGroup(
        name: name ?? this.name,
        courses: courses ?? this.courses,
        required: required ?? this.required,
      );
}

/// Where a minor sits in the admin review. Older documents stored only
/// `needsReview`: true maps to [notVerified], false to [verified].
enum MinorStatus {
  notVerified('Not verified'),
  inReview('In review'),
  verified('Verified');

  const MinorStatus(this.label);

  final String label;

  static MinorStatus fromData(Map<String, dynamic> data) {
    final raw = data['status'];
    if (raw is String) {
      for (final s in MinorStatus.values) {
        if (s.name == raw) return s;
      }
    }
    return data['needsReview'] == true ? notVerified : verified;
  }
}

/// A minor programme from the Bulletin. Kept in Firestore because it is
/// reissued yearly and the imported groupings need correcting by an admin.
class MinorProgramme {
  const MinorProgramme({
    required this.id,
    required this.name,
    this.description = '',
    this.minCourses,
    this.minUnits,
    this.groups = const [],
    this.campuses = const [],
    this.status = MinorStatus.verified,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String description;

  /// Minimum courses and units the minor itself demands. The institute-wide
  /// floor is 5 courses / 15 units (Bulletin, Part IV).
  final int? minCourses;
  final int? minUnits;

  final List<MinorCourseGroup> groups;

  /// Campus codes where this minor is offered. Empty means "not specified" and
  /// the UI shows it everywhere rather than hiding it.
  final List<String> campuses;

  /// Admin verification state. Seeded records start [MinorStatus.notVerified].
  final MinorStatus status;

  /// Anything not yet [MinorStatus.verified] is still on the review queue.
  bool get needsReview => status != MinorStatus.verified;

  final DateTime? updatedAt;

  int get courseCount =>
      groups.fold<int>(0, (total, g) => total + g.courses.length);

  /// Courses you have no choice about — the core groups, summed.
  int get mandatoryCourses => groups
      .where((g) => g.isMandatory)
      .fold<int>(0, (total, g) => total + g.courses.length);

  /// Courses you pick yourself, beyond the mandatory ones. Null until an admin
  /// has marked the core groups.
  int? get electiveCourses {
    if (minCourses == null || !groups.any((g) => g.isMandatory)) return null;
    final remaining = minCourses! - mandatoryCourses;
    return remaining < 0 ? null : remaining;
  }

  bool offeredAt(String? campusCode) =>
      campuses.isEmpty || campusCode == null || campuses.contains(campusCode);

  bool matches(String query) {
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return name.toLowerCase().contains(q) ||
        description.toLowerCase().contains(q) ||
        groups.any((g) => g.courses.any((c) =>
            c.code.toLowerCase().contains(q) ||
            titleMatches(c.title, q)));
  }

  factory MinorProgramme.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    return MinorProgramme.fromMap(data, id: doc.id);
  }

  factory MinorProgramme.fromMap(Map<String, dynamic> data, {required String id}) {
    final rawUpdated = data['updatedAt'];
    return MinorProgramme(
      id: id,
      name: (data['name'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      minCourses: (data['minCourses'] as num?)?.toInt(),
      minUnits: (data['minUnits'] as num?)?.toInt(),
      groups: ((data['groups'] as List<dynamic>?) ?? [])
          .map((g) =>
              MinorCourseGroup.fromMap(Map<String, dynamic>.from(g as Map)))
          .toList(),
      campuses: ((data['campuses'] as List<dynamic>?) ?? [])
          .map((c) => c.toString())
          .toList(),
      status: MinorStatus.fromData(data),
      updatedAt: rawUpdated is Timestamp
          ? rawUpdated.toDate()
          : rawUpdated is String
              ? DateTime.tryParse(rawUpdated)
              : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'name': name,
        'description': description,
        if (minCourses != null) 'minCourses': minCourses,
        if (minUnits != null) 'minUnits': minUnits,
        'groups': groups.map((g) => g.toMap()).toList(),
        'campuses': campuses,
        'status': status.name,
        // Derived, kept so an older app build still reads a review flag.
        'needsReview': needsReview,
      };

  MinorProgramme copyWith({
    String? name,
    String? description,
    int? minCourses,
    int? minUnits,
    List<MinorCourseGroup>? groups,
    List<String>? campuses,
    MinorStatus? status,
  }) =>
      MinorProgramme(
        id: id,
        name: name ?? this.name,
        description: description ?? this.description,
        minCourses: minCourses ?? this.minCourses,
        minUnits: minUnits ?? this.minUnits,
        groups: groups ?? this.groups,
        campuses: campuses ?? this.campuses,
        status: status ?? this.status,
        updatedAt: updatedAt,
      );
}

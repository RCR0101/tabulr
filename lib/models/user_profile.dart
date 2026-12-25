/// User-set defaults reused across the app (exam seating ID, CDC auto-load,
/// discipline/humanities electives, quick replace, …). All fields are optional
/// so a profile can be filled in incrementally.
class UserProfile {
  /// BITS campus ID, e.g. `2023A7PS0123H`.
  final String studentId;

  /// Primary branch code (keys of `branchCodeToName`, e.g. `A7`).
  final String? primaryBranch;

  /// Secondary branch code for dual-degree students, or null.
  final String? secondaryBranch;

  /// Current year-semester, e.g. `2-1` (matches the CDC loader's values).
  final String? currentSemester;

  /// The year they joined, which decides their curriculum. Null means the one
  /// in their BITS ID; see `currentStudentBatch`.
  final int? joinYear;

  /// Whether AI assistants connected to Tabulr may read this student's saved
  /// timetables, branch and BITS ID. `loadStudent` in functions/mcp.js checks
  /// it. Only [ProfileService.setAiAccess] writes it, so it is not in [toMap].
  final bool aiAccess;

  const UserProfile({
    this.studentId = '',
    this.primaryBranch,
    this.secondaryBranch,
    this.currentSemester,
    this.joinYear,
    this.aiAccess = false,
  });

  static const empty = UserProfile();

  bool get isEmpty =>
      studentId.isEmpty &&
      primaryBranch == null &&
      secondaryBranch == null &&
      currentSemester == null &&
      joinYear == null;

  factory UserProfile.fromMap(Map<String, dynamic> map) {
    String? nn(dynamic v) {
      if (v is String && v.trim().isNotEmpty) return v.trim();
      return null;
    }

    return UserProfile(
      studentId: (map['studentId'] as String?)?.trim() ?? '',
      primaryBranch: nn(map['primaryBranch']),
      secondaryBranch: nn(map['secondaryBranch']),
      currentSemester: nn(map['currentSemester']),
      joinYear: map['joinYear'] is int ? map['joinYear'] as int : null,
      aiAccess: map['aiAccess'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'studentId': studentId,
        'primaryBranch': primaryBranch,
        'secondaryBranch': secondaryBranch,
        'currentSemester': currentSemester,
        'joinYear': joinYear,
      };

  UserProfile copyWith({
    String? studentId,
    String? primaryBranch,
    String? secondaryBranch,
    String? currentSemester,
    int? joinYear,
    bool? aiAccess,
    bool clearSecondaryBranch = false,
  }) {
    return UserProfile(
      studentId: studentId ?? this.studentId,
      primaryBranch: primaryBranch ?? this.primaryBranch,
      secondaryBranch:
          clearSecondaryBranch ? null : (secondaryBranch ?? this.secondaryBranch),
      currentSemester: currentSemester ?? this.currentSemester,
      joinYear: joinYear ?? this.joinYear,
      aiAccess: aiAccess ?? this.aiAccess,
    );
  }
}

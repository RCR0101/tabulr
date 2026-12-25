import 'acad_resource_type.dart';

int? _asInt(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

String? _text(Object? v) => v == null || '$v'.trim().isEmpty ? null : '$v';

/// A link, or null where the drive had none ("NA").
String? _link(Object? v) => _text(v) == 'NA' ? null : _text(v)?.trim();

List<String> _strings(Object? v) => [
  if (v is List)
    for (final e in v) '$e',
];

/// One shared file in Acad Drives. Plain Dart: the MCP server compiles it to
/// JavaScript, without Firestore.
class AcadFile {
  AcadFile.fromJson(Map<String, dynamic> json)
    : id = '${json['id'] ?? ''}',
      name = _text(json['name']) ?? 'Unknown file',
      path = '${json['path'] ?? ''}',
      size = _asInt(json['size']) ?? 0,
      mimeType = '${json['mimeType'] ?? ''}',
      driveName = _text(json['driveName']),
      contributor = _text(json['contributor']),
      url = _link(json['url']),
      driveLink = switch (json['folderMetadata']) {
        final Map m => _link(m['drive_link']),
        _ => null,
      },
      uploadedAt = DateTime.tryParse('${json['uploadedAt'] ?? ''}'),
      _year = _asInt(json['year']) {
    applyTags({
      for (final k in _tagKeys)
        if (json.containsKey(k)) k: json[k],
    }, keepYear: true);
  }

  final String id;
  final String name;

  /// Folders and name inside its drive.
  final String path;
  final int size;
  final String mimeType;
  final String? driveName;
  final String? contributor;

  /// Tabulr's own copy.
  final String? url;

  /// The original in Google Drive.
  final String? driveLink;
  final DateTime? uploadedAt;

  // What an admin can correct.
  AcadResourceType type = AcadResourceType.other;
  String? exam;
  int? acadYear;

  /// 1, 2 or 'summer'.
  Object? semester;

  /// Null when the crawler gave none, which is not the same as an empty list.
  List<String>? courseCodes;
  List<String> tags = const [];

  int? _year;

  /// The bare year on the paper, for when its term isn't known.
  int? get year => _year;

  static const _tagKeys = [
    'resource_type', 'exam', 'acad_year', 'semester', 'course_codes', 'tags',
  ];

  /// Lays an admin's correction over the file. Mirrors applyOverride in
  /// scripts/acad-drives/acad-drive-master.js.
  void applyTags(Map<String, dynamic> fix, {bool keepYear = false}) {
    if (fix.containsKey('resource_type')) {
      type = AcadResourceType.fromKey(fix['resource_type'] as String?);
    }
    if (fix.containsKey('exam')) exam = fix['exam'] as String?;
    if (fix.containsKey('acad_year')) {
      acadYear = _asInt(fix['acad_year']);
      if (!keepYear) _year = null;
    }
    if (fix.containsKey('semester')) {
      final s = fix['semester'];
      semester = s is num ? s.toInt() : s;
    }
    if (fix.containsKey('course_codes')) {
      courseCodes = fix['course_codes'] == null ? null : _strings(fix['course_codes']);
    }
    if (fix.containsKey('tags')) tags = _strings(fix['tags']);
  }
}

/// A course with files in Acad Drives, as the course list shows it.
class AcadCourse {
  const AcadCourse({
    required this.code,
    this.name = '',
    this.fileCount = 0,
    this.driveCount = 0,
    this.pastPapers = const [],
    this.aliases = const [],
  });

  AcadCourse.fromJson(Map<String, dynamic> json)
    : this(
        code: '${json['code'] ?? ''}',
        fileCount: _asInt(json['fileCount']) ?? 0,
        driveCount: _asInt(json['driveCount']) ?? 0,
        pastPapers: [
          if (json['pyq'] case final List l)
            for (final n in l)
              if (_asInt(n) case final n?) n,
        ],
        aliases: _strings(json['aliases']),
      );

  final String code;
  final String name;
  final int fileCount;
  final int driveCount;

  /// `[count, firstYear, lastYear]`; the years are left off when no paper is
  /// dated, and it is empty when there are none.
  final List<int> pastPapers;

  /// Other codes with exactly the same files (cross-listings, old codes).
  final List<String> aliases;

  int get pastPaperCount => pastPapers.firstOrNull ?? 0;

  /// Its own code and the codes listed under it.
  Iterable<String> get codes => [
    code.trim().toUpperCase(),
    for (final a in aliases) a.toUpperCase(),
  ];

  AcadCourse named(String name) => AcadCourse(
    code: code,
    name: name,
    fileCount: fileCount,
    driveCount: driveCount,
    pastPapers: pastPapers,
    aliases: aliases,
  );
}

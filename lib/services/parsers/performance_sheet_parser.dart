import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/foundation.dart' show visibleForTesting;
// Deferred: about 1 MB that most sessions never need.
import 'package:syncfusion_flutter_pdf/pdf.dart' deferred as sf;
import '../../constants/app_constants.dart';
import '../../models/cgpa_data.dart';
import '../../models/course_type.dart';
import '../../models/all_course.dart';
import '../ui/secure_logger.dart';
import '../data/read_week_stub.dart'
    if (dart.library.js_interop) '../data/read_week_web.dart';

class ParsedCourseEntry {
  final String courseCode;
  final String? grade;
  final String? tag;

  ParsedCourseEntry({
    required this.courseCode,
    required this.grade,
    this.tag,
  });

  @override
  String toString() =>
      '$courseCode: ${grade ?? 'Pending'}${tag != null ? ' ($tag)' : ''}';
}

class ParsedSemester {
  final String rawName;
  final String normalizedName;
  final List<ParsedCourseEntry> courses;

  ParsedSemester({
    required this.rawName,
    required this.normalizedName,
    required this.courses,
  });

  @override
  String toString() => '$normalizedName: ${courses.length} courses';
}

class ParsedPerformanceSheet {
  final String? studentId;
  final String? studentName;
  final double? cgpa;
  final List<ParsedSemester> semesters;
  final List<String> warnings;

  /// Read off a picture of the page, so a letter could be wrong.
  final bool fromPicture;

  ParsedPerformanceSheet({
    this.studentId,
    this.studentName,
    this.cgpa,
    required this.semesters,
    this.warnings = const [],
    this.fromPicture = false,
  });

  int get totalCourses =>
      semesters.fold(0, (sum, sem) => sum + sem.courses.length);
}

/// A word and where it sits on its page. [y] is its middle.
typedef SheetWord =
    ({String text, int page, double left, double right, double y, double height});

/// [name] is null for the courses still to do, which have no grades to read.
typedef _Header = ({String? name, int page, double y, int column});

class PerformanceSheetParser {
  static final _validGrades = GradeConstants.allValid;
  static const _validTags = {...GradeConstants.electiveTags, 'R'};

  // "CS F211", "INSTR F243", "MATH U101", "BITS F421T", "BIO F215-1".
  static final _courseCodePattern = RegExp(
    r'(?<![A-Z])([A-Z]{2,5})\s{0,3}([FGKNU]\d{3}(?:[A-Z](?![A-Za-z]))?(?:-\d)?)',
  );

  static final _headerPattern = RegExp(
    r'((?:FIRST|SECOND)\s+SEMESTER|SUMMER\s+TERM)\s+(\d{4})\s*-\s*(?:\d{4}|\d{2})\b',
    caseSensitive: false,
  );

  static final _academicYearPattern = RegExp(
    r'Academic\s+Year\s+(\d{4})\s*-\s*\d{2,4}',
    caseSensitive: false,
  );

  static final _pendingPattern = RegExp(
    r'Pending\s+Courses|Year\s+\d\s+Sem\s+\d',
    caseSensitive: false,
  );

  static final _number = RegExp(r'^\d+(\.\d+)?$');

  static ParsedPerformanceSheet _failed(String why) =>
      ParsedPerformanceSheet(semesters: [], warnings: [why]);

  /// [onPicture] is told when the file has no text and is being read by eye,
  /// which takes several seconds.
  static Future<ParsedPerformanceSheet> parse(
    Uint8List file, {
    void Function()? onPicture,
    @visibleForTesting
    Future<String> Function(Uint8List file) readPicture = readPdfPicture,
  }) async {
    if (file.length > AppLimits.maxPdfSize) {
      return _failed('That file is too large (max 10 MB).');
    }
    final start = String.fromCharCodes(file.take(1024));
    // The format allows other bytes before the marker.
    final marker = start.indexOf('%PDF');
    if (marker < 0) {
      return _failed(
        RegExp(r'<!doctype|<html', caseSensitive: false).hasMatch(start)
            ? 'That file is a saved web page, not the sheet. ERP had probably '
                'signed you out. Sign in and download the sheet again.'
            : 'That file is not a PDF.',
      );
    }

    await sf.loadLibrary();
    final words = <SheetWord>[];
    try {
      final document = sf.PdfDocument(
        inputBytes: marker == 0 ? file : Uint8List.sublistView(file, marker),
      );
      try {
        for (final line in sf.PdfTextExtractor(document).extractTextLines()) {
          for (final word in line.wordCollection) {
            final text = word.text.trim().replaceAll(RegExp('[‐‑–—−]'), '-');
            if (text.isEmpty) continue;
            words.add((
              text: text,
              page: line.pageIndex,
              left: word.bounds.left,
              right: word.bounds.right,
              y: word.bounds.center.dy,
              height: word.bounds.height,
            ));
          }
        }
      } finally {
        document.dispose();
      }
    } catch (e) {
      return _failed(
        '$e'.contains('encrypted')
            ? 'That PDF is locked with a password. Import the one you '
                'downloaded from ERP.'
            : 'That PDF could not be opened. Download the sheet from ERP again.',
      );
    }
    final sheet = readWords(words);
    if (sheet.semesters.isNotEmpty) return sheet;
    // Printed sideways: each letter is stored alone, up or down the page.
    for (final way in [-1, 1]) {
      final turned = readWords([
        for (final w in words)
          (
            text: w.text,
            page: w.page,
            left: way * w.y,
            right: way * w.y + w.right - w.left,
            y: -way * w.left,
            height: w.height,
          ),
      ]);
      if (turned.semesters.isNotEmpty) return turned;
    }
    // "Microsoft Print to PDF" and scanners keep only the shapes of letters.
    try {
      onPicture?.call();
      final seen = readWords(wordsInPicture(await readPicture(file)), fromPicture: true);
      if (seen.semesters.isNotEmpty) return seen;
    } catch (e) {
      SecureLogger.warning('CGPA', 'Could not read a picture of a sheet', {'error': '$e'});
    }
    return words.isNotEmpty
        ? sheet
        : _failed(
            'That PDF is a picture, and Tabulr could not make out a performance '
            'sheet in it. Import the one you downloaded from ERP.',
          );
  }

  /// [json] from readPdfPicture, with the usual misreadings of a code put right.
  @visibleForTesting
  static List<SheetWord> wordsInPicture(String json) {
    final words = <SheetWord>[
      for (final [text as String, page as num, left as num, top as num, right as num, bottom as num]
          in (jsonDecode(json) as List).cast<List<dynamic>>())
        if (text
                .replaceAll(RegExp('[‐‑–—−]'), '-')
                // What is left of a table's lines.
                .replaceAll(RegExp(r'^[|\[\](){}~_.,]+|[|\[\](){}~_,]+$'), '')
            case final clean when clean.isNotEmpty)
          (
            text: clean,
            page: page.toInt(),
            left: left.toDouble(),
            right: right.toDouble(),
            y: (top + bottom) / 2,
            // Only the ink: a line of text is taller.
            height: (bottom - top) * 1.4,
          ),
    ];
    final number = RegExp(r'^[FGU][0-9IlOoS]{3}[A-Z]?$');
    for (var i = 1; i < words.length; i++) {
      final (before, word) = (words[i - 1], words[i]);
      if (!number.hasMatch(word.text) || !RegExp(r'^[A-Za-z]{2,5}$').hasMatch(before.text)) {
        continue;
      }
      SheetWord as(SheetWord w, String text) =>
          (text: text, page: w.page, left: w.left, right: w.right, y: w.y, height: w.height);
      words[i - 1] = as(before, before.text.toUpperCase());
      words[i] = as(
        word,
        word.text[0] +
            word.text
                .substring(1, 4)
                .replaceAll(RegExp('[Il]'), '1')
                .replaceAll(RegExp('[Oo]'), '0')
                .replaceAll('S', '5') +
            word.text.substring(4),
      );
    }
    // Units and grade read as one word: "3.0B", "30B", "40cC" and, with the
    // line between them taken for a digit, "3.08B".
    return [
      for (final w in words)
        if (_unitsAndGrade.firstMatch(w.text) case final m?
            when _gradeSeen(m.group(2)!) != null) ...[
          (text: m.group(1)!, page: w.page, left: w.left, right: w.left + (w.right - w.left) * .5, y: w.y, height: w.height),
          (text: _gradeSeen(m.group(2)!)!, page: w.page, left: w.left + (w.right - w.left) * .6, right: w.right, y: w.y, height: w.height),
        ] else if (RegExp(r'^\d{1,2}\.[05]\d$').hasMatch(w.text) &&
            // Beside a course only: elsewhere it may be a CGPA.
            words.any((c) => number.hasMatch(c.text) && c.page == w.page && c.right < w.left && (c.y - w.y).abs() < w.height / 2))
          // "3.08": units have one decimal, so the 8 is a B, read again on its own.
          (text: w.text.substring(0, w.text.length - 1), page: w.page, left: w.left, right: w.left + (w.right - w.left) * .6, y: w.y, height: w.height)
        else if (w.text.length < 4 && _gradeSeen(w.text) != null)
          (text: _gradeSeen(w.text)!, page: w.page, left: w.left, right: w.right, y: w.y, height: w.height)
        else
          w,
    ];
  }

  static final _unitsAndGrade = RegExp(r'^(\d{1,2}(?:\.\d)?)[18]?([A-Za-z€©]{1,3}-?)$');

  /// The grade in a reading of it: a lone C comes out as "c", "cC" or "€".
  static String? _gradeSeen(String text) {
    var t = text.replaceAll(RegExp('[€©]'), 'C').toUpperCase();
    if (t.length > 1 && t[0] == t[1]) t = t.substring(1);
    return _validGrades.contains(t) ? t : null;
  }

  /// Reads the sheet by where the words sit. Paper size, scale and the order
  /// the words are stored in all change with whatever last saved the file.
  @visibleForTesting
  static ParsedPerformanceSheet readWords(
    List<SheetWord> words, {
    bool fromPicture = false,
  }) {
    if (words.isEmpty) return _failed('No text found.');
    final heights = [for (final w in words) w.height]..sort();
    final unit = heights[heights.length ~/ 2];
    final rows = _rows(words, unit);
    final texts = [for (final row in rows) row.map((w) => w.text).join(' ')];

    String? studentId, studentName;
    double? cgpa;
    for (final text in texts.take(10)) {
      studentId ??= extractStudentId(text);
      studentName ??= _sanitize(
        RegExp(r"\bName:\s*([A-Za-z][A-Za-z\s.'-]*?)\s*(?=CGPA|ERP|Status|$)")
            .firstMatch(text)?.group(1),
        maxLen: 100,
      );
      final value = double.tryParse(
          RegExp(r'CGPA:\s*(\d+(?:\.\d+)?)').firstMatch(text)?.group(1) ?? '');
      if (value != null && value <= 10) cgpa ??= value;
    }

    final codes = <(String, SheetWord)>[];
    final names = <(RegExpMatch, SheetWord, SheetWord)>[];
    final years = <int>{};
    final pending = <(SheetWord, SheetWord)>[];
    for (int i = 0; i < rows.length; i++) {
      final row = rows[i], text = texts[i];
      SheetWord wordAt(int offset) {
        for (final word in row) {
          if (offset <= word.text.length) return word;
          offset -= word.text.length + 1;
        }
        return row.last;
      }

      for (final m in _academicYearPattern.allMatches(text)) {
        years.add(int.parse(m.group(1)!));
      }
      for (final m in _headerPattern.allMatches(text)) {
        years.add(int.parse(m.group(2)!));
        names.add((m, wordAt(m.start), wordAt(m.end)));
      }
      for (final m in _pendingPattern.allMatches(text)) {
        pending.add((wordAt(m.start), wordAt(m.end)));
      }
      for (final m in _courseCodePattern.allMatches(text)) {
        codes.add(('${m.group(1)} ${m.group(2)}', wordAt(m.start)));
      }
    }

    // Two semesters sit side by side. Each starts where its codes line up.
    final columns = <double>[];
    for (final left in [for (final c in codes) c.$2.left]..sort()) {
      if (columns.isEmpty || left - columns.last > unit * 8) columns.add(left);
    }
    int columnOf(double x) => math.max(0, columns.lastIndexWhere((c) => c <= x + unit));

    final academicYears = [
      for (final y in years.toList()..sort()) '$y-${y + 1}',
    ];
    final headers = <_Header>[];
    int summers = 0;
    for (final (match, first, last) in names) {
      final year = int.parse(match.group(2)!);
      final kind = match.group(1)!.toUpperCase().replaceAll(RegExp(r'\s+'), ' ');
      headers.add((
        name: '$kind $year-${year + 1}',
        page: first.page,
        y: first.y,
        column: columnOf((first.left + last.right) / 2),
      ));
    }
    for (final (first, last) in pending) {
      headers.add((
        name: null,
        page: first.page,
        y: first.y,
        column: columnOf((first.left + last.right) / 2),
      ));
    }
    headers.sort((a, b) =>
        a.page != b.page ? a.page.compareTo(b.page) : a.y.compareTo(b.y));

    // Every other word belongs to the nearest code in its column.
    final details = List.generate(codes.length, (_) => <SheetWord>[]);
    for (final row in rows) {
      for (final word in row) {
        final column = columnOf(word.left);
        int? nearest;
        double gap = unit * 1.2;
        for (int i = 0; i < codes.length; i++) {
          final at = codes[i].$2;
          final away = (at.y - word.y).abs();
          if (at.page == word.page && away < gap && columnOf(at.left) == column) {
            nearest = i;
            gap = away;
          }
        }
        if (nearest != null) details[nearest].add(word);
      }
    }

    final found = <_Header, List<ParsedCourseEntry>>{for (final h in headers) h: []};
    final unread = <String>[], homeless = <String>[];
    for (int i = 0; i < codes.length; i++) {
      final (code, at) = codes[i];
      final column = columnOf(at.left);
      final header = headers
          .where((h) =>
              h.column == column &&
              (h.page < at.page || (h.page == at.page && h.y < at.y)))
          .lastOrNull;
      if (header == null) {
        homeless.add(code);
        continue;
      }
      if (header.name == null) continue;
      details[i].sort((a, b) => a.left.compareTo(b.left));
      final (:grade, :tag, :clear) = _report([for (final w in details[i]) w.text]);
      if (!clear) unread.add(code);
      found[header]!.add(ParsedCourseEntry(courseCode: code, grade: grade, tag: tag));
    }

    final semesters = <ParsedSemester>[];
    for (final h in headers) {
      final raw = h.name;
      if (raw == null) continue;
      final name = normalizeSemesterName(raw, academicYears, summers);
      if (raw.startsWith('SUMMER')) summers++;
      if (found[h]!.isEmpty) continue;
      semesters.add(ParsedSemester(
          rawName: raw, normalizedName: name, courses: found[h]!));
    }

    final ungraded = [
      for (final s in semesters)
        for (final c in s.courses)
          if (c.grade == null) c.courseCode,
    ];
    return ParsedPerformanceSheet(
      studentId: studentId,
      studentName: studentName,
      cgpa: cgpa,
      semesters: _mergeSemesterFragments(semesters),
      fromPicture: fromPicture,
      warnings: [
        if (semesters.isEmpty)
          'That PDF does not look like a performance sheet. Import the one '
              'you downloaded from ERP.'
        else ...[
          if (fromPicture && ungraded.isNotEmpty)
            'No grade seen for ${ungraded.join(', ')}. If your sheet has one, add it after importing.',
          if (unread.isNotEmpty)
            'Could not read the grade for ${unread.join(', ')}. Add it yourself after importing.',
          if (homeless.isNotEmpty)
            'Left out ${homeless.join(', ')}: no semester is named above ${homeless.length == 1 ? 'it' : 'them'}.',
        ],
      ],
    );
  }

  /// Words that share a line, top to bottom and left to right. Some files hold
  /// each letter on its own, so pieces that touch are joined.
  static List<List<SheetWord>> _rows(List<SheetWord> words, double unit) {
    final sorted = [...words]..sort((a, b) =>
        a.page != b.page ? a.page.compareTo(b.page) : a.y.compareTo(b.y));
    final rows = <List<SheetWord>>[];
    for (final word in sorted) {
      final last = rows.lastOrNull?.first;
      if (last != null && last.page == word.page && word.y - last.y < unit * .6) {
        rows.last.add(word);
      } else {
        rows.add([word]);
      }
    }
    return [
      for (final row in rows)
        (row..sort((a, b) => a.left.compareTo(b.left))).fold([], (line, word) {
          final last = line.lastOrNull;
          if (last == null || word.left - last.right > unit * .12) {
            return line..add(word);
          }
          return line
            ..last = (
              text: last.text + word.text,
              page: last.page,
              left: last.left,
              right: word.right,
              y: last.y,
              height: last.height,
            );
        }),
    ];
  }

  /// The grade and tag come after the units. Titles hold lookalikes such as
  /// the I in "Mathematics I". Not [clear] when something there made no sense.
  static ({String? grade, String? tag, bool clear}) _report(List<String> line) {
    final units = line.lastIndexWhere(_number.hasMatch);
    var after = line.sublist(units + 1);
    if (units < 0) {
      final title = after.lastIndexWhere((t) =>
          t == 'I' || !(_validGrades.contains(t) || _validTags.contains(t)));
      after = after.sublist(title + 1);
    }
    String? grade, tag;
    bool clear = true;
    for (final word in after) {
      if (word == '-' && _validGrades.contains('$grade-')) {
        grade = '$grade-';
      } else if (grade == null && _validGrades.contains(word)) {
        grade = word;
      } else if (tag == null && _validTags.contains(word)) {
        tag = word;
      } else {
        clear = false;
      }
    }
    return (grade: grade, tag: tag, clear: clear || grade != null);
  }

  @visibleForTesting
  static String normalizeSemesterName(
    String rawName,
    List<String> academicYears,
    int summerCount,
  ) {
    final upper = rawName.toUpperCase();

    if (upper.contains('SUMMER')) {
      final match = RegExp(r'(\d{4})\s*-\s*(\d{4})').firstMatch(rawName);
      if (match != null) {
        final yearKey = '${match.group(1)}-${match.group(2)}';
        final yearIndex = academicYears.indexOf(yearKey);
        if (yearIndex >= 0) {
          // ST 1 follows year 2, ST 2 follows year 3, and so on.
          return 'ST ${yearIndex < 1 ? 1 : yearIndex}';
        }
      }
      return 'ST ${summerCount + 1}';
    }

    final match = RegExp(
      r'(FIRST|SECOND)\s+SEMESTER\s+(\d{4})\s*-\s*(\d{4})',
      caseSensitive: false,
    ).firstMatch(rawName);

    if (match != null) {
      final isFirst = match.group(1)!.toUpperCase() == 'FIRST';
      final startYear = match.group(2)!;
      final yearKey = '$startYear-${match.group(3)}';

      final yearIndex = academicYears.indexOf(yearKey);
      final yearNum = yearIndex >= 0 ? yearIndex + 1 : 1;
      final semNum = isFirst ? 1 : 2;

      return '$yearNum-$semNum';
    }

    return rawName;
  }

  /// The sheet as a CGPA record, counted one way throughout: [inHours] when the
  /// record it joins has decided, else whichever keeps more of the sheet.
  /// Courses with no weight that way are added to [leftOut] instead.
  static CGPAData toCGPAData(
    ParsedPerformanceSheet parsed,
    List<AllCourse> allCourses, {
    bool? inHours,
    List<String>? leftOut,
  }) {
    final courseMap = <String, AllCourse>{};
    for (final course in allCourses) {
      courseMap[course.courseCode.toUpperCase()] = course;
    }

    double? weightOf(String code, bool hours) {
      final course = courseMap[code.toUpperCase()];
      if (hours) return (course?.creditHours ?? 0) > 0 ? course!.creditHours : null;
      if (course == null) return 3.0;
      return course.isInCreditHours ? null : course.creditValue;
    }

    final codes = [
      for (final s in parsed.semesters)
        for (final c in s.courses) c.courseCode,
    ];
    int lost(bool hours) => codes.where((c) => weightOf(c, hours) == null).length;
    final hours =
        inHours ??
        (lost(true) < lost(false) ||
            (lost(true) == lost(false) && codes.any(CGPAData.isRevisedCode)));

    final semesterMap = <String, SemesterData>{};

    for (final semester in parsed.semesters) {
      final courses = <CourseEntry>[];

      for (final entry in semester.courses) {
        final lookup = courseMap[entry.courseCode.toUpperCase()];
        final weight = weightOf(entry.courseCode, hours);
        if (weight == null) {
          leftOut?.add(entry.courseCode);
          continue;
        }
        // ATCs minus NC — an NC report doesn't mark a course as ATC.
        final isATC = GradeConstants.atc.contains(entry.grade) &&
            entry.grade != 'NC';

        courses.add(CourseEntry(
          courseCode: entry.courseCode,
          courseTitle: lookup?.courseTitle ?? entry.courseCode,
          credits: weight,
          isInCreditHours: hours,
          courseType: isATC ? CourseType.atc : CourseType.normal,
          grade: entry.grade,
        ));
      }

      // An empty one would wipe what the record already has for it.
      if (courses.isEmpty) continue;

      final existing = semesterMap[semester.normalizedName];
      semesterMap[semester.normalizedName] = SemesterData(
        semesterName: semester.normalizedName,
        courses: [...?existing?.courses, ...courses],
      );
    }

    return CGPAData(semesters: semesterMap);
  }

  static List<ParsedSemester> _mergeSemesterFragments(
    List<ParsedSemester> semesters,
  ) {
    final merged = <String, ParsedSemester>{};
    for (final semester in semesters) {
      final existing = merged[semester.normalizedName];
      merged[semester.normalizedName] = existing == null
          ? semester
          : ParsedSemester(
              rawName: existing.rawName,
              normalizedName: existing.normalizedName,
              courses: [...existing.courses, ...semester.courses],
            );
    }
    return merged.values.toList();
  }

  @visibleForTesting
  static String? extractStudentId(String line) {
    final match = RegExp(
      r'Student ID:\s*([A-Z0-9]+?)(?=\s*(?:ERP\s*ID:|Status:|Name:|CGPA:|$))',
      caseSensitive: false,
    ).firstMatch(line);
    return _sanitize(match?.group(1), maxLen: 20);
  }

  static String? _sanitize(String? input, {int maxLen = 50}) {
    if (input == null || input.isEmpty) return null;
    final trimmed = input.length > maxLen ? input.substring(0, maxLen) : input;
    final cleaned = trimmed.replaceAll(RegExp(r'[^\w\s.\-/]'), '').trim();
    return cleaned.isEmpty ? null : cleaned;
  }
}

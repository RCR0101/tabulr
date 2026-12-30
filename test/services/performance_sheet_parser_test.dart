import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:timetable_maker/models/all_course.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/services/parsers/performance_sheet_parser.dart';

AllCourse _course(String code, String title, double credits) {
  return AllCourse(
    courseCode: code,
    courseTitle: title,
    creditValue: credits,
    type: 'Normal',
  );
}

ParsedPerformanceSheet _sheet(List<ParsedSemester> semesters) {
  return ParsedPerformanceSheet(semesters: semesters);
}

ParsedSemester _semester(String name, List<ParsedCourseEntry> courses) {
  return ParsedSemester(rawName: name, normalizedName: name, courses: courses);
}

ParsedCourseEntry _entry(String code, String? grade, {String? tag}) {
  return ParsedCourseEntry(courseCode: code, grade: grade, tag: tag);
}

/// A sheet as positioned words. Each line is `code | title | units | grade | tag`.
List<SheetWord> _words(List<String> left, {List<String> right = const []}) {
  const stops = [20.0, 75.0, 215.0, 236.0, 280.0];
  return [
    for (final (offset, lines) in [(0.0, left), (288.0, right)])
      for (final (row, line) in lines.indexed)
        for (final (column, cell) in line.split('|').indexed)
          for (final m in RegExp(r'\S+').allMatches(cell.trim()))
            (
              text: m[0]!.replaceAll('–', '-'),
              page: 0,
              left: offset + stops[column] + m.start * 5.2,
              right: offset + stops[column] + m.end * 5.2,
              y: 60 + row * 9.25,
              height: 7,
            ),
  ];
}

void main() {
  group('a sheet that is only a picture', () {
    /// As the reader hands them over: a table line still stuck to some, the
    /// decimal point lost, and lookalikes in the codes.
    final seen = jsonEncode([
      for (final (row, line) in [
        'FIRST SEMESTER 2024-2025',
        'Cs F2l1 DATA STRUCTURES 40 |A-',
        'CS FIOI COMPUTER THINGS 3.0 [B',
        'BITS F225 ENVIRONMENTAL STUDIES 30 GD R',
      ].indexed)
        for (final m in RegExp(r'\S+').allMatches(line))
          [m[0], 0, 20 + m.start * 5.2, 60 + row * 12, 20 + m.end * 5.2 - 1, 66 + row * 12],
    ]);

    test('has its misreadings put right', () {
      final sheet = PerformanceSheetParser.readWords(PerformanceSheetParser.wordsInPicture(seen), fromPicture: true);
      expect(sheet.fromPicture, isTrue);
      expect([for (final c in sheet.semesters.single.courses) (c.courseCode, c.grade, c.tag)],
          [('CS F211', 'A-', null), ('CS F101', 'B', null), ('BITS F225', 'GD', 'R')]);
    });

    test('splits a grade stuck to its units, and names what it could not see', () {
      final close = jsonEncode([
        for (final (row, line) in [
          'FIRST SEMESTER 2024-2025', 'CS F211 STRUCTURES 3.08B', 'CS F216 GRAPHS 30B', 'CS F212 DATABASE 4.0cC', 'CS F213 OBJECTS 40 €', 'CS F214 LOGIC 3.0A-', 'CS F215 DIGITAL 4.0',
        ].indexed)
          for (final m in RegExp(r'\S+').allMatches(line))
            [m[0], 0, 20 + m.start * 5.2, 60 + row * 12, 20 + m.end * 5.2 - 1, 66 + row * 12],
      ]);
      final sheet = PerformanceSheetParser.readWords(PerformanceSheetParser.wordsInPicture(close), fromPicture: true);
      expect([for (final c in sheet.semesters.single.courses) c.grade], ['B', 'B', 'C', 'C', 'A-', null]);
      expect(sheet.warnings.single, startsWith('No grade seen for CS F215.'));
    });

    test('takes "3.08" for 3.0 beside a course, but leaves a CGPA alone', () {
      final words = PerformanceSheetParser.wordsInPicture(jsonEncode([
        ['CGPA', 0, 20, 40, 40, 46], ['8.03', 0, 44, 40, 60, 46],
        ['CS', 0, 20, 60, 28, 66], ['F212', 0, 30, 60, 48, 66], ['DATABASE', 0, 60, 60, 90, 66],
        ['3.08', 0, 200, 60, 214, 66], ['B', 0, 210, 60, 214, 66],
      ]));
      expect([for (final w in words) w.text], ['CGPA', '8.03', 'CS', 'F212', 'DATABASE', '3.0', 'B']);
    });

    test('is read by eye only when it has no text, and says so if that fails too', () async {
      final empty = PdfDocument()..pages.add();
      final file = Uint8List.fromList(empty.saveSync());
      empty.dispose();
      var told = 0;
      final read = await PerformanceSheetParser.parse(file, onPicture: () => told++, readPicture: (_) async => seen);
      expect(read.totalCourses, 3);
      expect(told, 1);
      final failed = await PerformanceSheetParser.parse(file, readPicture: (_) async => throw 'no canvas');
      expect(failed.warnings.single, contains('could not make out'));
    });
  });

  group('readWords', () {
    List<(String, String?, String?)> read(List<String> lines) => [
          for (final semester in PerformanceSheetParser.readWords(_words(lines)).semesters)
            for (final c in semester.courses) (c.courseCode, c.grade, c.tag),
        ];
    const first = '  |  FIRST SEMESTER 2024-2025';

    test('reads 2026 codes, five-letter departments and thesis codes', () {
      for (final code in ['MATH U101', 'INSTR F243', 'BITS F421T', 'HSS N201T', 'BIO F215-1', 'BITS K101', 'CS G513']) {
        expect(read([first, '$code | SOME TITLE | 3.0 | A']), [(code, 'A', null)]);
      }
    });

    test('a course with no grade yet does not take its neighbour\'s', () {
      expect(
        read([
          first,
          'CS F111 | COMPUTER PROGRAMMING | 4.0 | A',
          'CS F303 | COMPUTER NETWORKS | 4.0 | | DEL',
          'MATH F111 | MATHEMATICS I | 3.0 | B-',
          'MATH F113 | MATHEMATICS I | 3.0',
        ]),
        [('CS F111', 'A', null), ('CS F303', null, 'DEL'), ('MATH F111', 'B-', null), ('MATH F113', null, null)],
      );
    });

    test('reads every grade and report, even the one that looks like a numeral', () {
      for (final grade in ['A-', 'E', 'NC', 'GD', 'PR', 'W', 'I', 'GA', 'SA']) {
        expect(read([first, 'BITS F312 | MATHEMATICS I | 6.0 | $grade | R']), [('BITS F312', grade, 'R')]);
      }
    });

    test('keeps semesters side by side apart, whatever their lengths', () {
      final sheet = PerformanceSheetParser.readWords(_words([
        'Academic Year 2023 - 2024', '  |  SUMMER TERM 2024-2025', 'BITS F221 | PRACTICE SCHOOL I | 5.0 | A',
      ], right: [
        '', '  |  SUMMER TERM 2025-2026', 'CHEM F243 | ORGANIC CHEMISTRY II | 3.0 | A | R',
        'EEE F214 | ELECTRONIC DEVICES | 3.0 | B- | R', 'HSS F346 | INTERNATIONAL RELATIONS | 3.0 | A | HEL',
      ]));
      expect([for (final s in sheet.semesters) '${s.normalizedName}: ${s.courses.join(', ')}'], [
        'ST 1: BITS F221: A',
        'ST 2: CHEM F243: A (R), EEE F214: B- (R), HSS F346: A (HEL)',
      ]);
    });

    test('leaves out the courses still to do', () {
      expect(
        read([first, 'CS F111 | COMPUTER PROGRAMMING | 4.0 | A', 'Pending Courses', ' | Year 4 Sem 2', 'CS F303 | COMPUTER NETWORKS | 4.0']),
        [('CS F111', 'A', null)],
      );
    });

    test('says which grade it could not read', () {
      final sheet = PerformanceSheetParser.readWords(_words([first, 'CS F111 | COMPUTER PROGRAMMING | 4.0 | Q7']));
      expect(sheet.semesters.single.courses.single.grade, isNull);
      expect(sheet.warnings.single, contains('CS F111'));
    });

    test('says which courses have no semester above them', () {
      final sheet = PerformanceSheetParser.readWords(
          _words(['CS F211 | DATA STRUCTURES | 4.0 | B', first, 'CS F111 | COMPUTER PROGRAMMING | 4.0 | A']));
      expect(sheet.totalCourses, 1);
      expect(sheet.warnings.single, contains('CS F211'));
    });

    test('reads years from the semesters when the year headings are missing', () {
      final sheet = PerformanceSheetParser.readWords(_words([
        '  |  FIRST SEMESTER 2024-25', 'CS F111 | COMPUTER PROGRAMMING | 4.0 | A',
        '  |  FIRST SEMESTER 2025–2026', 'CS F211 | DATA STRUCTURES | 4.0 | B',
      ]));
      expect(sheet.semesters.map((s) => s.normalizedName), ['1-1', '2-1']);
    });
  });

  // One sheet, saved the way different apps and printers save it.
  group('any PDF of the sheet reads the same', () {
    const left = [
      'Student ID: 2024A7PS0000H', 'Name: ASHA RAO', 'CGPA: 8.25', 'Academic Year 2024 - 2025',
      '  |  FIRST SEMESTER 2024-2025', 'Course No. | Course Title | Units | Grade | Tag',
      'BIO F111 | GENERAL BIOLOGY | 3.0 | C-', 'BITS F110 | ENGINEERING GRAPHICS | 2.0 | A',
      'MATH F111 | MATHEMATICS I | 3.0 | B', 'CS F303 | COMPUTER NETWORKS | 4.0 | | DEL', '',
      'Academic Year 2025 - 2026', '  |  FIRST SEMESTER 2025-2026', 'EEE F111 | ELECTRICAL SCIENCES | 3.0 | NC | R',
      'Pending Courses', '  |  Year 3 Sem 1', 'BITS F412 | PRACTICE SCHOOL II | 20.0',
    ];
    const right = [
      '', '', '', '', '  |  SECOND SEMESTER 2024-2025', 'Course No. | Course Title | Units | Grade | Tag',
      'CS F111 | COMPUTER PROGRAMMING | 4.0 | A-', 'HSS F234 | SOCIOLOGY | 3.0 | B- | HEL',
    ];
    const want = [
      '1-1: BIO F111: C-, BITS F110: A, MATH F111: B, CS F303: Pending (DEL)',
      '1-2: CS F111: A-, HSS F234: B- (HEL)',
      '2-1: EEE F111: NC (R)',
    ];

    Future<void> check(
      Size paper, {
      double scale = 1,
      bool letters = false,
      bool shuffled = false,
      bool sideways = false,
      int before = 0,
    }) async {
      final document = PdfDocument()
        ..pageSettings.size = paper
        ..pageSettings.margins.all = 0;
      final page = document.pages.add();
      final font = PdfStandardFont(PdfFontFamily.helvetica, 7 * scale);
      final words = _words(left, right: right);
      if (shuffled) words.shuffle(math.Random(4));
      if (sideways) {
        page.graphics
          ..translateTransform(paper.width, 0)
          ..rotateTransform(90);
      }
      for (final w in words) {
        double x = w.left * scale;
        for (final piece in letters ? w.text.split('') : [w.text]) {
          page.graphics.drawString(piece, font,
              bounds: Rect.fromLTWH(x, w.y * scale, 0, 0));
          x += font.measureString(piece).width;
        }
      }
      final bytes = [...List.filled(before, 10), ...await document.save()];
      document.dispose();

      final sheet = await PerformanceSheetParser.parse(Uint8List.fromList(bytes));
      expect([for (final s in sheet.semesters) '${s.normalizedName}: ${s.courses.join(', ')}'], want);
      expect((sheet.studentId, sheet.studentName, sheet.cgpa), ('2024A7PS0000H', 'ASHA RAO', 8.25));
      expect(sheet.warnings, isEmpty);
    }

    for (final (name, size, scale) in [
      ('Letter', PdfPageSize.letter, 1.0), ('A4', PdfPageSize.a4, .96), ('A3', PdfPageSize.a3, 1.4),
      ('A5', PdfPageSize.a5, .68), ('Legal', PdfPageSize.legal, 1.0),
    ]) {
      test('on $name', () => check(size, scale: scale));
    }
    test('with each letter stored alone, as Chrome does', () => check(PdfPageSize.a4, scale: .96, letters: true));
    test('with the words stored out of order', () => check(PdfPageSize.a4, scale: .96, shuffled: true));
    test('printed sideways', () => check(PdfPageSize.a4, scale: .9, letters: true, sideways: true));
    test('with bytes before the PDF marker', () => check(PdfPageSize.letter, before: 7));
  });

  group('student metadata', () {
    test('stops a compact student ID before the ERP label', () {
      const line =
          'Student ID:2023B2A30926HERP ID:41120230926Status:Normal';

      expect(
        PerformanceSheetParser.extractStudentId(line),
        '2023B2A30926H',
      );
    });

    test('reads a spaced student ID', () {
      expect(
        PerformanceSheetParser.extractStudentId(
          'Student ID: 2023A7PS0124H ERP ID: 41120230124',
        ),
        '2023A7PS0124H',
      );
    });
  });

  group('normalizeSemesterName', () {
    test('first semester maps to year-1', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'FIRST SEMESTER 2025-2026',
        ['2025-2026'],
        0,
      );

      expect(result, '1-1');
    });

    test('second semester maps to year-2', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'SECOND SEMESTER 2025-2026',
        ['2025-2026'],
        0,
      );

      expect(result, '1-2');
    });

    test('second academic year increments year number', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'FIRST SEMESTER 2026-2027',
        ['2025-2026', '2026-2027'],
        0,
      );

      expect(result, '2-1');
    });

    test('summer term uses counter', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'SUMMER TERM 2025-2026',
        ['2025-2026'],
        0,
      );

      expect(result, 'ST 1');
    });

    test('unknown summer year falls back to the encounter counter', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'SUMMER TERM 2026-2027',
        ['2025-2026'],
        1,
      );

      expect(result, 'ST 2');
    });

    test('summer term uses academic year when earlier summers are absent', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'SUMMER TERM 2026-2027',
        ['2023-2024', '2024-2025', '2025-2026', '2026-2027'],
        0,
      );

      expect(result, 'ST 3');
    });

    test('unknown year defaults to year 1', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'FIRST SEMESTER 2030-2031',
        ['2025-2026'],
        0,
      );

      expect(result, '1-1');
    });

    test('unrecognized format returns raw name', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'SOME OTHER FORMAT',
        ['2025-2026'],
        0,
      );

      expect(result, 'SOME OTHER FORMAT');
    });

    test('case insensitive matching', () {
      final result = PerformanceSheetParser.normalizeSemesterName(
        'First Semester 2025-2026',
        ['2025-2026'],
        0,
      );

      expect(result, '1-1');
    });
  });

  group('toCGPAData', () {
    test('converts parsed courses with catalog lookup', () {
      final parsed = _sheet([
        _semester('1-1', [
          _entry('CS F111', 'A'),
          _entry('MATH F112', 'B'),
        ]),
      ]);
      final catalog = [
        _course('CS F111', 'Computer Programming', 4.0),
        _course('MATH F112', 'Mathematics I', 3.0),
      ];

      final result = PerformanceSheetParser.toCGPAData(parsed, catalog);

      expect(result.semesters.length, 1);
      final sem = result.semesters['1-1']!;
      expect(sem.courses.length, 2);
      expect(sem.courses[0].courseTitle, 'Computer Programming');
      expect(sem.courses[0].credits, 4.0);
      expect(sem.courses[0].grade, 'A');
      expect(sem.courses[1].courseTitle, 'Mathematics I');
      expect(sem.courses[1].credits, 3.0);
    });

    test('a sheet is counted one way throughout', () {
      AllCourse both(String code, double units, double hours) => AllCourse(
          courseCode: code, courseTitle: code, creditValue: units, creditHours: hours, type: 'Normal');
      final catalog = [
        both('MATH U101', 0, 10),
        both('PHY U110', 0, 3),
        both('BIO G512', 5, 15),
        both('CS F111', 4, 0),
        both('CS F211', 4, 0),
      ];
      List<(String, double, bool)> read(List<String> codes, {bool? inHours, List<String>? leftOut}) => [
            for (final s in PerformanceSheetParser.toCGPAData(
                    _sheet([_semester('1-1', [for (final c in codes) _entry(c, 'A')])]), catalog,
                    inHours: inHours, leftOut: leftOut)
                .semesters
                .values)
              for (final c in s.courses) (c.courseCode, c.credits, c.isInCreditHours),
          ];

      final out = <String>[];
      expect(read(['MATH U101', 'PHY U110', 'UNKNOWN F999'], leftOut: out),
          [('MATH U101', 10.0, true), ('PHY U110', 3.0, true)]);
      expect(out, ['UNKNOWN F999']); // no invented 3 among hours
      // Published both ways, and nothing says 2026: units, as before.
      expect(read(['BIO G512']), [('BIO G512', 5.0, false)]);
      expect(read(['CS F111', 'CS F211', 'PHY U110']), [('CS F111', 4.0, false), ('CS F211', 4.0, false)]);
      expect(read(['BIO G512', 'CS F111'], inHours: true), [('BIO G512', 15.0, true)]);
      expect(read(['CS F111'], inHours: true), isEmpty);
    });

    test('GD grade produces ATC course type', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('BITS F312', 'GD')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['1-1']!.courses[0].courseType, CourseType.atc);
    });

    test('PR grade produces ATC course type', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('BITS F411', 'PR')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['1-1']!.courses[0].courseType, CourseType.atc);
    });

    test('normal grades produce Normal course type', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('CS F111', 'A')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['1-1']!.courses[0].courseType, CourseType.normal);
    });

    test('defaults to 3.0 credits when course not in catalog', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('CS F999', 'A')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['1-1']!.courses[0].credits, 3.0);
    });

    test('defaults to course code as title when not in catalog', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('CS F999', 'A')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['1-1']!.courses[0].courseTitle, 'CS F999');
    });

    test('case-insensitive course code lookup', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('cs f111', 'A')]),
      ]);
      final catalog = [_course('CS F111', 'Computer Programming', 4.0)];

      final result = PerformanceSheetParser.toCGPAData(parsed, catalog);

      expect(result.semesters['1-1']!.courses[0].courseTitle, 'Computer Programming');
      expect(result.semesters['1-1']!.courses[0].credits, 4.0);
    });

    test('multiple semesters produce separate entries', () {
      final parsed = _sheet([
        _semester('1-1', [_entry('CS F111', 'A')]),
        _semester('1-2', [_entry('CS F211', 'B')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters.length, 2);
      expect(result.semesters.containsKey('1-1'), isTrue);
      expect(result.semesters.containsKey('1-2'), isTrue);
    });

    test('keeps repeated course attempts in their actual semesters', () {
      final parsed = _sheet([
        _semester('3-2', [_entry('CS F111', 'D')]),
        _semester('ST 2', [_entry('CS F111', 'A')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['3-2']!.courses.single.grade, 'D');
      expect(result.semesters['ST 2']!.courses.single.grade, 'A');
      expect(result.latestAttempts()['CS F111']!.semester, 'ST 2');
    });

    test('merges separate fragments of the same semester', () {
      final parsed = _sheet([
        _semester('2-2', [_entry('CS F211', 'A')]),
        _semester('2-2', [_entry('CS F212', 'B')]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(
        result.semesters['2-2']!.courses.map((course) => course.courseCode),
        ['CS F211', 'CS F212'],
      );
    });

    test('imports pending courses with a null grade', () {
      final parsed = _sheet([
        _semester('ST 2', [_entry('CS F303', null)]),
      ]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters['ST 2']!.courses.single.grade, isNull);
    });

    test('empty parsed sheet produces empty CGPAData', () {
      final parsed = _sheet([]);

      final result = PerformanceSheetParser.toCGPAData(parsed, []);

      expect(result.semesters, isEmpty);
    });
  });

  group('parse', () {
    Future<String> why(List<int> bytes) async {
      final sheet = await PerformanceSheetParser.parse(Uint8List.fromList(bytes));
      expect(sheet.semesters, isEmpty);
      return sheet.warnings.single;
    }

    test('says what is wrong with a file it cannot read', () async {
      expect(await why([]), contains('not a PDF'));
      expect(await why([0x25, 0x50]), contains('not a PDF'));
      expect(await why('<!DOCTYPE html><title>Sign-in</title>'.codeUnits), contains('saved web page'));
      expect(await why('%PDF-1.7 cut short'.codeUnits), contains('could not be opened'));
    });

    test('tells a scan, a locked file and some other PDF apart', () async {
      Future<List<int>> make(void Function(PdfDocument) build) async {
        final document = PdfDocument();
        build(document);
        final bytes = await document.save();
        document.dispose();
        return bytes;
      }

      expect(await why(await make((d) => d.pages.add())), contains('picture'));
      expect(
        await why(await make((d) {
          d.security.userPassword = 'x';
          d.pages.add();
        })),
        contains('locked'),
      );
      expect(
        await why(await make((d) => d.pages.add().graphics
            .drawString('Hostel fee receipt', PdfStandardFont(PdfFontFamily.helvetica, 9)))),
        contains('does not look like'),
      );
    });
  });

  group('ParsedPerformanceSheet', () {
    test('totalCourses sums across semesters', () {
      final sheet = _sheet([
        _semester('1-1', [_entry('CS F111', 'A'), _entry('CS F211', 'B')]),
        _semester('1-2', [_entry('CS F311', 'C')]),
      ]);

      expect(sheet.totalCourses, 3);
    });

    test('totalCourses is 0 for empty sheet', () {
      final sheet = _sheet([]);

      expect(sheet.totalCourses, 0);
    });
  });

  group('ParsedCourseEntry', () {
    test('toString without tag', () {
      final entry = _entry('CS F111', 'A');
      expect(entry.toString(), 'CS F111: A');
    });

    test('toString with tag', () {
      final entry = _entry('CS F111', 'A', tag: 'HEL');
      expect(entry.toString(), 'CS F111: A (HEL)');
    });

    test('toString labels an ungraded registration as pending', () {
      final entry = _entry('CS F303', null);
      expect(entry.toString(), 'CS F303: Pending');
    });
  });

  group('ParsedSemester', () {
    test('toString shows course count', () {
      final semester = _semester('1-1', [_entry('CS F111', 'A')]);
      expect(semester.toString(), '1-1: 1 courses');
    });
  });
}

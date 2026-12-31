import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/screens/acad_drives_screen.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';

import '../helpers/preview_harness.dart';

/// Renders the Acad Drives screen to PNGs. The shard is shaped on the real CS
/// F111 one.
const _titles = {
  'CS F111': 'Computer Programming',
  'MATH F111': 'Mathematics I',
  'MATH F112': 'Mathematics II',
  'BIO F110': 'Biology Laboratory',
  'CHEM F111': 'General Chemistry',
  // Long enough for two lines in a narrow column.
  'PHY F111': 'Mechanics, Oscillations, Waves, Optics and Introductory Modern Physics',
  'EEE F111': 'Electrical Sciences',
  'ME F112': 'Workshop Practice',
  'BITS F110': 'Engineering Graphics',
  'CS F211': 'Data Structures and Algorithms',
  'CS F214': 'Logic in Computer Science',
  'ECON F211': 'Principles of Economics',
  'HSS F222': 'Linguistics',
};

const _index = [
  ('MATH F112', 1955, 37),
  ('CS F211', 1320, 16),
  ('unclassified', 1097, 34),
  ('CS F214', 1041, 17),
  ('CS F111', 923, 10),
  ('MATH F111', 812, 9),
  ('CHEM F111', 604, 8),
  ('PHY F111', 512, 7),
  ('EEE F111', 455, 7),
  ('ME F112', 301, 5),
  ('BITS F110', 204, 4),
  ('BIO F110', 140, 6),
  ('ECON F211', 90, 3),
  ('HSS F222', 3, 1),
];

/// Past papers per course as the index carries them; HSS F222 has undated ones
/// only, ME F112 none at all.
const _pyq = {
  'MATH F112': [96, 2009, 2025],
  'CS F211': [58, 2014, 2024],
  'CS F214': [31, 2017, 2023],
  'CS F111': [21, 2016, 2024],
  'MATH F111': [44, 2011, 2025],
  'CHEM F111': [27, 2015, 2024],
  'PHY F111': [19, 2018, 2024],
  'EEE F111': [33, 2016, 2025],
  'BITS F110': [6, 2019, 2019],
  'BIO F110': [4, 2022, 2024],
  'ECON F211': [9, 2018, 2023],
  'HSS F222': [2],
};

/// Codes the index lists under another code (same files).
const _aliases = {'CS F211': ['IS F211', 'MAC F242']};

const _drives = {
  'All Semester - Computer Science Course Resources': {
    'link': 'https://drive.google.com/drive/folders/a',
    'contributor': 'Divyateja Pasupuleti',
  },
  'ACAD DRIVE 2024 (First Year Courses)': {
    'link': 'https://drive.google.com/drive/folders/b',
    'contributor': 'Arnav, Devank, Vedaang',
  },
  'Acad drive 23-24 by UMAANG ,Kevin & Rajas': {
    'contributor': 'Umaang, Kevin & Rajas',
  },
  'OPAC': {'link': 'https://drive.google.com/drive/folders/d'},
};

Map<String, dynamic> _file(String drive, String path, String type,
    {String? exam, int? year, int? acadYear, int? semester, int size = 480000, String mime = 'application/pdf'}) {
  final name = path.split('/').last;
  return {
    'id': '$drive/$path',
    'name': name,
    'path': path,
    'storagePath': 'tabulr_drives/CS_F111/${path.hashCode}.pdf',
    'size': size,
    'mimeType': mime,
    'driveName': drive,
    'driveFileId': 'g${path.hashCode}',
    'resource_type': type,
    if (exam != null) 'exam': exam,
    if (year != null) 'year': year,
    if (acadYear != null) 'acad_year': acadYear,
    if (semester != null) 'semester': semester,
  };
}

Map<String, dynamic> _shard() {
  const cs = 'All Semester - Computer Science Course Resources';
  const fy = 'ACAD DRIVE 2024 (First Year Courses)';
  const um = 'Acad drive 23-24 by UMAANG ,Kevin & Rajas';
  return {
    'code': 'CS F111',
    'drives': _drives,
    'files': [
      for (var y = 2016; y <= 2024; y++) ...[
        // CS F111 runs in both semesters; the paper prints its term.
        _file(cs, 'CS F111 - Computer Programming/PYQs/Midsem $y.pdf', 'pyq', exam: 'midsem', year: y, acadYear: y, semester: 1),
        _file(cs, 'CS F111 - Computer Programming/PYQs/Compre $y.pdf', 'pyq', exam: 'compre', year: y, acadYear: y - 1, semester: 2),
      ],
      _file(cs, 'CS F111 - Computer Programming/PYQs/Solutions/Midsem 2023 solutions.pdf', 'solutions', exam: 'midsem', year: 2023, acadYear: 2023, semester: 1),
      for (var l = 1; l <= 14; l++)
        _file(cs, 'CS F111 - Computer Programming/Lecture Slides/L$l - ${['Intro', 'Number systems', 'Algorithms', 'C basics', 'Operators', 'Control flow', 'Loops', 'Arrays', 'Strings', 'Functions', 'Recursion', 'Pointers', 'Structures', 'Files'][l - 1]}.pptx', 'lectures', mime: 'application/vnd.openxmlformats-officedocument.presentationml.presentation'),
      for (var l = 1; l <= 10; l++)
        _file(cs, 'CS F111 - Computer Programming/Labs/Lab $l/lab$l.c', 'assignments', size: 1240, mime: 'text/x-csrc'),
      _file(fy, 'Sem 1/CP/Handout CS F111 2024-25.pdf', 'handout'),
      _file(fy, 'Sem 1/CP/Let Us C - Yashavant Kanetkar.pdf', 'books', size: 9800000),
      _file(fy, 'Sem 1/CP/Notes/Pointers cheat sheet.pdf', 'notes'),
      _file(fy, 'Sem 1/CP/Notes/Complete CP notes (handwritten).pdf', 'notes', size: 21000000),
      for (var t = 1; t <= 6; t++)
        _file(fy, 'Sem 1/CP/Tutorials/Tut $t.pdf', 'assignments'),
      _file(fy, 'Sem 1/CP/Quiz 1 2023.pdf', 'pyq', exam: 'quiz', year: 2023),
      _file(um, 'First Year/CP/Midsem 2022.pdf', 'pyq', exam: 'midsem', year: 2022),
      _file(um, 'First Year/CP/random.docx', 'other', mime: 'application/msword'),
      _file(um, 'First Year/CP/IMG_2041.jpg', 'other', mime: 'image/jpeg'),
      _file('OPAC', 'CS F111/Lab test 1 2019.pdf', 'pyq', year: 2019),
    ],
  };
}

final _client = MockClient((req) async {
  final path = req.url.path;
  if (path.endsWith('acad-drives-index.json')) {
    return http.Response(jsonEncode({
      'courses': [
        for (final (code, files, drives) in _index)
          {
            'code': code,
            'fileCount': files,
            'driveCount': drives,
            if (_pyq[code] case final pyq?) 'pyq': pyq,
            if (_aliases[code] case final a?) 'aliases': a,
          },
      ],
    }), 200);
  }
  if (path.endsWith('/files/CS_F111.json')) {
    return http.Response(jsonEncode(_shard()), 200);
  }
  return http.Response('', 404);
});

/// The page has looping animations, so pumpAndSettle never returns.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

/// Picks from the list of file types.
Future<void> _show(WidgetTester tester, String what) async {
  await tester.tap(find.byType(AppDropdown<Object>));
  await _settle(tester);
  await tester.tap(find.textContaining(what).last);
  await _settle(tester);
}

void main() {
  setUpAll(loadPreviewFont);

  testWidgets('papers split by exam, other types by drive; every course list can be sorted', (tester) async {
    usePreviewSurface(tester, const Size(2400, 6000));
    SharedPreferences.setMockInitialValues({});
    AcadDrivesScreen.enrolledCodesForTest = {'CS F111', 'MATH F111'};
    addTearDown(() => AcadDrivesScreen.enrolledCodesForTest = null);
    CoursesMasterService().seedForTest([
      for (final e in _titles.entries)
        CourseMasterEntry(courseCode: e.key, title: e.value, credits: 3, type: 'Normal'),
    ]);
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(
        theme: previewTheme(Brightness.light),
        home: const AcadDrivesScreen(),
      ));
      await _settle(tester);
      // All course groups share a single sort order.
      expect(find.text('Most files'), findsOneWidget);
      expect(find.text('Saved files'), findsOneWidget);

      await tester.tap(find.text('CS F111').first);
      await _settle(tester);
      await _show(tester, 'Past papers · ');
      await _settle(tester);
      for (final heading in ['Mid-sem  10', 'Compre  9', 'Quiz  1', 'Exam not marked  1']) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
      // Papers read as the term printed on them; a bare year stays a year.
      expect(find.text('2024-25 · Sem 1 · 469\u00a0KB'), findsOneWidget);
      expect(find.text('2023-24 · Sem 2 · 469\u00a0KB'), findsOneWidget);
      expect(find.text('2022 · 469\u00a0KB'), findsOneWidget);
      // The type chip filters to one type, bringing it on screen.
      await _show(tester, 'Labs & tutorials · ');
      await _settle(tester);
      for (final heading in [
        'All Semester - Computer Science Course Resources  10',
        'ACAD DRIVE 2024 (First Year Courses)  6',
      ]) {
        expect(find.text(heading), findsOneWidget, reason: heading);
      }
    }, () => _client);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a course listed under another code is yours and findable by that code', (tester) async {
    usePreviewSurface(tester, const Size(2400, 3000));
    SharedPreferences.setMockInitialValues({});
    AcadDrivesScreen.enrolledCodesForTest = {'IS F211'};
    addTearDown(() => AcadDrivesScreen.enrolledCodesForTest = null);
    CoursesMasterService().seedForTest([
      for (final e in _titles.entries)
        CourseMasterEntry(courseCode: e.key, title: e.value, credits: 3, type: 'Normal'),
    ]);
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(theme: previewTheme(Brightness.light), home: const AcadDrivesScreen()));
      await _settle(tester);
      expect(find.text('Your courses'), findsOneWidget);
      final row = find.textContaining('also IS F211, MAC F242', findRichText: true);
      expect(row, findsOneWidget);
      // It sits in Your courses, above All courses.
      expect(tester.getTopLeft(row).dy, lessThan(tester.getTopLeft(find.textContaining('All courses')).dy));

      await tester.enterText(find.byType(TextField).first, 'MAC F242');
      await _settle(tester);
      expect(find.textContaining('also IS F211, MAC F242', findRichText: true), findsOneWidget);

      // Another page (Course History) asks for a course: it opens.
      addTearDown(() => AcadDrivesScreen.requestedCourse.value = null);
      AcadDrivesScreen.requestedCourse.value = (code: 'CS F111', papers: false);
      await _settle(tester);
      expect(find.text('58 files from 4 drives shared by students'), findsOneWidget);
    }, () => _client);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets("your instructor's files can be picked out", (tester) async {
    usePreviewSurface(tester, const Size(2400, 6000));
    SharedPreferences.setMockInitialValues({});
    AcadDrivesScreen.enrolledCodesForTest = {'CS F111'};
    AcadDrivesScreen.instructorsForTest = {'CS F111': {'Rajas Kulkarni'}};
    addTearDown(() {
      AcadDrivesScreen.enrolledCodesForTest = null;
      AcadDrivesScreen.instructorsForTest = null;
    });
    CoursesMasterService().seedForTest([
      for (final e in _titles.entries)
        CourseMasterEntry(courseCode: e.key, title: e.value, credits: 3, type: 'Normal'),
    ]);
    await http.runWithClient(() async {
      await tester.pumpWidget(MaterialApp(theme: previewTheme(Brightness.light), home: const AcadDrivesScreen()));
      await _settle(tester);
      await tester.tap(find.text('CS F111').first);
      await _settle(tester);
      // The drive "Acad drive 23-24 by UMAANG ,Kevin & Rajas" holds three files.
      expect(find.text('Midsem 2024.pdf'), findsOneWidget);
      await _show(tester, 'From your instructor · 3');
      await _settle(tester);
      expect(find.text('random.docx'), findsOneWidget);
      expect(find.text('Midsem 2024.pdf'), findsNothing);
    }, () => _client);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('an exam soon opens its papers; a paper links its solution; old papers ask for newer', (tester) async {
    usePreviewSurface(tester, const Size(2400, 6000));
    SharedPreferences.setMockInitialValues({});
    AcadDrivesScreen.enrolledCodesForTest = {'CS F111', 'MATH F111'};
    AcadDrivesScreen.examsForTest = {
      'CS F111': (midsem: DateTime(2027, 10, 1), compre: DateTime(2027, 12, 6)),
      'MATH F111': (midsem: null, compre: DateTime(2028, 1, 20)), // too far off
    };
    AcadDrivesScreen.clockForTest = () => DateTime(2027, 12, 1);
    addTearDown(() {
      AcadDrivesScreen.enrolledCodesForTest = null;
      AcadDrivesScreen.examsForTest = null;
      AcadDrivesScreen.clockForTest = null;
    });
    CoursesMasterService().seedForTest([
      for (final e in _titles.entries)
        CourseMasterEntry(courseCode: e.key, title: e.value, credits: 3, type: 'Normal'),
    ]);
    await http.runWithClient(() async {
      await tester.pumpWidget(RepaintBoundary(
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: previewTheme(Brightness.light), home: const AcadDrivesScreen()),
      ));
      await _settle(tester);
      expect(find.text('Exams coming up'), findsOneWidget);
      expect(find.text('CS F111 · Compre in 5 days'), findsOneWidget);
      expect(find.textContaining('MATH F111 ·'), findsNothing);
      await capturePreview(tester, 'acad_drives_exams_soon');

      await tester.tap(find.text('CS F111 · Compre in 5 days'));
      await _settle(tester);
      // Opened on past papers only: a lecture file isn't listed.
      expect(find.textContaining('Past papers'), findsWidgets);
      expect(find.text('L1 - Intro.pptx'), findsNothing);
      // Midsem 2023-24 Sem 1 has a solution from the same exam and term; no other paper does.
      expect(find.text('Solution'), findsOneWidget);
      // The newest paper (2024) is three years old by the clock.
      expect(find.text('Newest past paper is from 2024.'), findsOneWidget);
      // Every file can be reported.
      await tester.tap(find.byTooltip('More').first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Report a problem'), findsOneWidget);
    }, () => _client);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a long course list is browsed by department', (tester) async {
    usePreviewSurface(tester, const Size(820, 2400));
    SharedPreferences.setMockInitialValues({});
    AcadDrivesScreen.enrolledCodesForTest = {'CS F111'};
    addTearDown(() => AcadDrivesScreen.enrolledCodesForTest = null);
    final client = MockClient((_) async => http.Response(jsonEncode({
      'courses': [
        for (final (d, n) in [('BITS', 21), ('CS', 14), ('HSS', 9), ('INSTR', 6), ('SNS', 4), ('ZZ', 1)])
          for (var i = 0; i < n; i++)
            {
              'code': '$d F${111 + i}', 'fileCount': 90 - i, 'driveCount': 2,
              if (d == 'CS' && i == 1) 'aliases': ['IS F112'],
            },
        {'code': 'unclassified', 'fileCount': 5, 'driveCount': 1},
      ],
    }), 200));
    await http.runWithClient(() async {
      await tester.runAsync(() => AcadDrivesService().fetchAllCoursesData(refresh: true));
      await tester.pumpWidget(RepaintBoundary(
        child: MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeService().getLightThemeData(AppTheme.everforest), home: const AcadDrivesScreen()),
      ));
      await _settle(tester);
      expect(find.text('CS F113'), findsNothing);
      await capturePreview(tester, 'acad_drives_departments');
      expect(find.text('Unsorted files'), findsOneWidget);

      // A course under two codes is in both departments.
      await tester.tap(find.text('IS'));
      await _settle(tester);
      expect(find.textContaining('CS F112', findRichText: true), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await _settle(tester);
      await tester.tap(find.text('CS'));
      await _settle(tester);
      expect(find.textContaining('Computer Science', findRichText: true), findsOneWidget);
      expect(find.text('CS F113'), findsOneWidget);
      expect(find.text('BITS F113'), findsNothing);
      // A search still covers every department.
      await tester.enterText(find.byType(TextField).first, 'BITS F113');
      await _settle(tester);
      expect(find.text('BITS F113'), findsWidgets);
    }, () => client);
    await tester.pumpWidget(const SizedBox());
    // The list is kept between tests: put the usual one back.
    await http.runWithClient(
      () => tester.runAsync(() => AcadDrivesService().fetchAllCoursesData(refresh: true)),
      () => _client,
    );
    await tester.pump(const Duration(seconds: 10));
  });

  const sizes = [('phone', Size(820, 1700)), ('desktop', Size(2400, 1600))];
  final tag = const String.fromEnvironment('ACAD_PREVIEW_TAG', defaultValue: 'after');

  for (final (sizeName, size) in sizes) {
    for (final (name, brightness) in previewBrightnesses) {
      testWidgets('acad drives $sizeName — $name', (tester) async {
        usePreviewSurface(tester, size);
        SharedPreferences.setMockInitialValues({});
        AcadDrivesScreen.enrolledCodesForTest = {
          'CS F111', 'MATH F111', 'CHEM F111', 'EEE F111', 'BIO F110',
        };
        addTearDown(() => AcadDrivesScreen.enrolledCodesForTest = null);
        CoursesMasterService().seedForTest([
          for (final e in _titles.entries)
            CourseMasterEntry(
                courseCode: e.key, title: e.value, credits: 3, type: 'Normal'),
        ]);

        await http.runWithClient(() async {
          await tester.pumpWidget(RepaintBoundary(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: brightness == Brightness.dark ? ThemeService().getDarkThemeData(AppTheme.oneDark) : ThemeService().getLightThemeData(AppTheme.monokai),
              home: const AcadDrivesScreen(),
            ),
          ));
          await _settle(tester);
          await capturePreview(tester, 'acad_drives_${tag}_${sizeName}_courses_$name');

          await tester.tap(find.text('CS F111').first);
          await _settle(tester);
          await capturePreview(tester, 'acad_drives_${tag}_${sizeName}_course_$name');
          await _show(tester, 'Past papers · ');
          await _settle(tester);
          await capturePreview(tester, 'acad_drives_${tag}_${sizeName}_papers_$name');
        }, () => _client);
        // Lets the page's delayed timers (tour start, toasts) run out.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  }
}

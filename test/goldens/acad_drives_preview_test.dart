import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/screens/acad_drives_screen.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

import '../helpers/preview_harness.dart';

/// Renders the Acad Drives screen (course list, then one course) so the design
/// can be looked at. Writing the PNGs is the point.
///
/// The shard is shaped on the real CS F111 one (923 files, 10 drives, every
/// resource type, most files undated): drive names are long and chosen by
/// students, contributors are several people, and `unclassified` sits in the
/// index as a course.
const _titles = {
  'CS F111': 'Computer Programming',
  'MATH F111': 'Mathematics I',
  'MATH F112': 'Mathematics II',
  'BIO F110': 'Biology Laboratory',
  'CHEM F111': 'General Chemistry',
  'PHY F111': 'Mechanics, Oscillations and Waves',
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
    {String? exam, int? year, int size = 480000, String mime = 'application/pdf'}) {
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
        _file(cs, 'CS F111 - Computer Programming/PYQs/Midsem $y.pdf', 'pyq', exam: 'midsem', year: y),
        _file(cs, 'CS F111 - Computer Programming/PYQs/Compre $y.pdf', 'pyq', exam: 'compre', year: y),
      ],
      _file(cs, 'CS F111 - Computer Programming/PYQs/Solutions/Midsem 2023 solutions.pdf', 'solutions', exam: 'midsem', year: 2023),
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

void main() {
  setUpAll(loadPreviewFont);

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
              theme: previewTheme(brightness),
              home: const AcadDrivesScreen(),
            ),
          ));
          await _settle(tester);
          await capturePreview(tester, 'acad_drives_${tag}_${sizeName}_courses_$name');

          await tester.tap(find.text('CS F111').first);
          await _settle(tester);
          await capturePreview(tester, 'acad_drives_${tag}_${sizeName}_course_$name');
        }, () => _client);
        // Lets the page's delayed timers (tour start, toasts) run out.
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      });
    }
  }
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/widgets/acad_drives/file_card.dart';
import 'package:timetable_maker/screens/acad_drives_screen.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';

/// 3,000 files: D1 has 20 week folders of 100 lectures, D2 a PYQ tree.
Map<String, dynamic> _shard() => {
  'code': 'CS F111',
  'drives': {
    'D1': {'link': 'https://drive.google.com/drive/folders/d1', 'contributor': 'Asha'},
    'D2': {},
  },
  'files': [
    for (var w = 1; w <= 20; w++)
      for (var i = 0; i < 100; i++)
        {'id': 'd1-$w-$i', 'name': 'lec$i.pdf', 'path': 'Lectures/Week $w/lec$i.pdf', 'storagePath': 'tabulr_drives/CS_F111/D1/lec$w-$i.pdf', 'size': 1000 + i, 'mimeType': 'application/pdf', 'driveName': 'D1', 'driveFileId': 'g$w$i', 'resource_type': 'lectures'},
    for (var i = 0; i < 1000; i++)
      {'id': 'd2-$i', 'name': 'q$i.pdf', 'path': 'PYQ/${2015 + i % 10}/q$i.pdf', 'storagePath': 'tabulr_drives/CS_F111/D2/q$i.pdf', 'size': 10, 'mimeType': 'application/pdf', 'driveName': 'D2', 'resource_type': 'pyq', 'year': 2015 + i % 10},
  ],
};

final _client = MockClient((req) async {
  final path = req.url.path;
  if (path.endsWith('acad-drives-index.json')) {
    return http.Response(jsonEncode({'courses': [{'code': 'CS F111', 'fileCount': 3000, 'driveCount': 2, 'pyq': [1000, 2015, 2024]}]}), 200);
  }
  if (path.endsWith('/files/CS_F111.json')) return http.Response(jsonEncode(_shard()), 200);
  return http.Response('', 404);
});

int _builtFileCards() => find
    .byType(FileCard, skipOffstage: false)
    .evaluate()
    .length;

/// Real I/O (mock HTTP, prefs) needs runAsync; the page has looping
/// animations, so pumpAndSettle would never return.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 50)));
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  test('shardUrl matches the crawler and url is rebuilt from storagePath', () {
    expect(
      AcadDrivesService.shardUrl('CS  F111').path,
      endsWith('/tabulr_meta/acad-drives/files/CS_F111.json'),
    );
    expect(AcadDrivesService.shardUrl('BITS F/A').path, endsWith('/BITS_F-A.json'));
    final f = AcadDrivesService.normalizeFile(
      {'storagePath': 'tabulr_drives/x.pdf', 'url': 'https://old/x.pdf', 'driveFileId': 'g1'},
      {'contributor': 'Asha'},
    );
    expect(f['url'], '${AppUrls.acadDrivesBase}/tabulr_drives/x.pdf');
    // Signed in: the worker's link token rides along, since a new tab can't
    // send the sign-in header.
    AcadDrivesService.fileToken = 'f1H.9.s+g';
    addTearDown(() => AcadDrivesService.fileToken = null);
    expect(
      AcadDrivesService.normalizeFile({'storagePath': 'a.pdf'})['url'],
      '${AppUrls.acadDrivesBase}/a.pdf?t=f1H.9.s%2Bg',
    );
    expect(f['folderMetadata'], {'drive_link': 'https://drive.google.com/file/d/g1/view'});
    expect(f['contributor'], 'Asha');
  });

  testWidgets('a 3,000-file course builds only the rows on screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // The zone carries the mock client into every request the page makes.
    await http.runWithClient(() async {
    await tester.pumpWidget(const MaterialApp(home: AcadDrivesScreen()));
    await _settle(tester);
    // The index's past-paper summary reaches the course row.
    expect(find.text('1000 past papers · 2015–2024'), findsOneWidget);
    await tester.tap(find.text('CS F111').first);
    await _settle(tester);

    // Opens grouped by type, every section expanded: still only the rows on
    // screen build, not 3,000.
    expect(find.text('Past papers · 1000'), findsOneWidget);
    expect(_builtFileCards(), inInclusiveRange(1, 39));

    await tester.tap(find.text('By folder'));
    await _settle(tester);
    // Positive control: the course really loaded, all three top folders shown.
    expect(find.text('Lectures'), findsOneWidget);
    expect(find.text('PYQ'), findsOneWidget);
    expect(find.text('2000 files · shared by Asha'), findsOneWidget);
    // Every file sits in a collapsed folder, so no file row exists yet.
    expect(_builtFileCards(), 0);

    await tester.tap(find.text('Lectures'));
    await _settle(tester);
    // Natural sort: Week 9 before Week 10 (plain string order puts it last).
    double y(String t) =>
        tester.getTopLeft(find.text(t, skipOffstage: false)).dy;
    expect(y('Week 9'), lessThan(y('Week 10')));
    await tester.tap(find.text('Week 2'));
    await _settle(tester);
    final built = _builtFileCards();
    expect(built, greaterThan(0));
    // Week 2 holds 100 files; only those in the viewport (plus cache) build.
    expect(built, lessThan(40));

    // Collapsing the drive removes every row under it.
    await tester.tap(find.text('D1'));
    await _settle(tester);
    expect(find.text('Lectures'), findsNothing);
    expect(_builtFileCards(), 0);
    }, () => _client);
  });

  test('words inside files match from their start, and all must be there', () {
    final words = AcadCourseWords.fromJson({
      'files': ['a', 'b', 'c', 'd'],
      'words': {
        'heap': [0, 2],
        'heaps': [3],
        'sorting': [2, 1],
      },
    });
    expect(words.search('heap'), {'a', 'c', 'd'});
    expect(words.search('heap sort'), {'c', 'd'});
    expect(words.search('heap laplace'), isEmpty);
    expect(words.search('of'), isEmpty);
  });

  testWidgets('searching a course finds files by what they say', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1440, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var asked = 0;
    final client = MockClient((req) async {
      if (!req.url.path.endsWith('/words/CS_F111.json')) {
        return http.Response.fromStream(await _client.send(http.Request(req.method, req.url)));
      }
      asked++;
      return http.Response(jsonEncode({
        'files': ['d2-7', 'd2-8'],
        'words': {'laplace': [0], 'transform': [0, 1]},
      }), 200);
    });
    await http.runWithClient(() async {
      await tester.pumpWidget(const MaterialApp(home: AcadDrivesScreen(initialCourse: 'CS F111')));
      await _settle(tester);
      expect(asked, 0); // nothing is fetched until someone searches
      await tester.enterText(find.byType(TextField).first, 'laplace trans');
      await _settle(tester);
      expect(find.text('q7.pdf'), findsOneWidget);
      expect(find.text('q8.pdf'), findsNothing);
      expect(find.text('Mentions "laplace trans"'), findsOneWidget);
      expect(asked, 1);
      // The tutorial keeps retrying for a few seconds.
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }, () => client);
  });
}

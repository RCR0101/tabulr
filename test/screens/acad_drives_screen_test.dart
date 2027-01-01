import 'package:timetable_maker/services/data/student_features.dart';
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';
import 'package:timetable_maker/widgets/common/app_button.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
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

class _Auth extends Mock implements FirebaseAuth {}

class _User extends Mock implements User {}

/// Holds the submission until [answer] completes.
class _SlowDb extends FakeFirebaseFirestore {
  final answer = Completer<void>();
  int sent = 0;

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    sent++;
    await answer.future;
    return super.runTransaction(transactionHandler);
  }
}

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
    expect(f['folderMetadata'], {'drive_link': 'https://drive.google.com/file/d/g1/view'});
    expect(f['contributor'], 'Asha');
  });

  test('a file link carries the current token, renewed before it runs out', () async {
    var now = DateTime(2026, 12, 1, 9);
    AcadDrivesService.clock = () => now;
    addTearDown(() {
      AcadDrivesService.clock = DateTime.now;
      AcadDrivesService.fileToken = null;
    });
    const url = '${AppUrls.acadDrivesBase}/a.pdf';
    var asked = 0;
    await http.runWithClient(() async {
      await AcadDrivesService().ensureFileToken();
      expect(AcadDrivesService.withToken(url), '$url?t=f1H.1.s%2Bg');
      await AcadDrivesService().ensureFileToken();
      expect(asked, 1);
      now = now.add(const Duration(hours: 23));
      await AcadDrivesService().ensureFileToken();
      expect(AcadDrivesService.withToken(url), '$url?t=f1H.2.s%2Bg');
    }, () => MockClient((_) async =>
        http.Response('', 200, headers: {'x-file-token': 'f1H.${++asked}.s+g'})));
    // Other sites never see it.
    expect(AcadDrivesService.withToken('https://drive.google.com/x'), 'https://drive.google.com/x');
  });

  for (final cancelled in [false, true]) {
    testWidgets('sharing a drive twice sends it once and keeps the page (cancelled: $cancelled)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      final user = _User();
      when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
      when(() => user.uid).thenReturn('u');
      when(user.getIdToken).thenAnswer((_) async => 't');
      final auth = _Auth();
      when(() => auth.currentUser).thenReturn(user);
      final db = _SlowDb();
      AuthService().authForTest = auth;
      AcadDrivesService().firestoreForTest = db;
      addTearDown(() {
        tester.view.reset();
        AuthService().authForTest = null;
        AcadDrivesService().firestoreForTest = null;
      });
      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: AcadDrivesScreen()));
        await _settle(tester);
        final access = StudentFeatures.instance;
        addTearDown(() => access.apply(null));
        access.apply({'drive_submissions_off': true, 'drive_files_off': true});
        await _settle(tester);
        expect(find.text('Share a drive'), findsNothing);
        expect(find.textContaining('File access is paused'), findsOneWidget);
        access.apply(null);
        await _settle(tester);
        await tester.tap(find.text('Share a drive').first);
        await _settle(tester);
        final fields = find.descendant(of: find.byType(Dialog), matching: find.byType(TextField));
        await tester.enterText(fields.at(0), 'drive.google.com/x');
        await tester.enterText(fields.at(1), 'Notes');
        await tester.enterText(fields.at(2), 'Me');
        await tester.tap(find.text('Submit'));
        await tester.pump(const Duration(milliseconds: 100));
        expect(db.sent, 0, reason: 'the rules refuse a link without https');

        await tester.enterText(fields.at(0), 'https://drive.google.com/x');
        // Twice before the page can redraw, then again while it sends.
        await tester.tap(find.text('Submit'));
        await tester.tap(find.text('Submit'));
        await tester.pump(const Duration(milliseconds: 100));
        await tester.tapAt(tester.getCenter(find.byType(AppButton).last));
        if (cancelled) await tester.tap(find.text('Cancel'));
        // Answered while the pop-up is still fading out.
        db.answer.complete();
        await tester.pump(const Duration(milliseconds: 20));
        await _settle(tester);

        expect(db.sent, 1);
        expect(find.byType(Dialog), findsNothing);
        expect(find.byType(AcadDrivesScreen), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      }, () => _client);
    });
  }

  for (final bits in [true, false]) {
    testWidgets('reporting a file ${bits ? 'sends what the rules ask for' : 'needs a BITS account'}', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1440, 1000);
      tester.view.devicePixelRatio = 1;
      final email = bits ? 'x@hyderabad.bits-pilani.ac.in' : 'x@gmail.com';
      final user = _User();
      when(() => user.email).thenReturn(email);
      when(() => user.uid).thenReturn('u');
      when(user.getIdToken).thenAnswer((_) async => 't');
      final auth = _Auth();
      when(() => auth.currentUser).thenReturn(user);
      final db = FakeFirebaseFirestore();
      final said = <String>[];
      AuthService().authForTest = auth;
      AcadDrivesService().firestoreForTest = db;
      ToastService.presenter =
          ({required message, required type, actionLabel, onAction, onNever}) => said.add(message);
      addTearDown(() {
        tester.view.reset();
        AuthService().authForTest = null;
        AcadDrivesService().firestoreForTest = null;
        ToastService.presenter = null;
      });
      Future<void> openReport() async {
        await tester.tap(find.byTooltip('More').first);
        await _settle(tester);
        await tester.tap(find.text('Report a problem').last);
        await _settle(tester);
      }

      await http.runWithClient(() async {
        await tester.pumpWidget(const MaterialApp(home: AcadDrivesScreen(initialCourse: 'CS F111')));
        await _settle(tester);

        await tester.tap(find.byTooltip('More').first);
        await _settle(tester);
        await tester.tap(find.text('File details'));
        await _settle(tester);
        expect(find.text('10 B'), findsWidgets);
        await tester.tapAt(const Offset(5, 5));
        await _settle(tester);

        await openReport();
        if (!bits) {
          expect(find.byType(Dialog), findsNothing);
          expect(said, ['Sign in with your BITS email to report a file.']);
        } else {
          await tester.tap(find.text('Cancel'));
          await _settle(tester);
          expect((await db.collection('acad_drives_reports').get()).docs, isEmpty);

          await openReport();
          await tester.tap(find.text("It won't open, or it's blank"));
          await tester.pump();
          await tester.enterText(
            find.descendant(of: find.byType(Dialog), matching: find.byType(TextField)),
            '  page 2 is blank ',
          );
          await tester.tap(find.text('Send report'));
          await _settle(tester);
          final sent = (await db.collection('acad_drives_reports').get()).docs.single.data();
          expect(sent.remove('reportedAt'), isA<Timestamp>());
          expect(sent.remove('fileId'), startsWith('d2-'));
          expect(sent.remove('fileName'), endsWith('.pdf'));
          expect(sent, {
            'courseCode': 'CS F111',
            'reason': 'broken',
            'note': 'page 2 is blank',
            'reportedBy': email,
            'status': 'open',
          });
          expect(said, ['Thanks. Someone will check this file.']);
        }
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 10));
      }, () => _client);
    });
  }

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

    // Opens on the first few files of each type.
    expect(find.text('All files · 3000'), findsOneWidget);
    expect(_builtFileCards(), 6);
    // A type opens on its groups, then on every file: still only the rows on
    // screen are built.
    await tester.tap(find.text('See all 1000'));
    await _settle(tester);
    expect(_builtFileCards(), 8);
    await tester.tap(find.text('See all 1000'));
    await _settle(tester);
    expect(_builtFileCards(), inInclusiveRange(9, 39));
    await tester.tap(
      find.widgetWithText(AppDropdown<Object>, 'Past papers · 1000'),
    );
    await _settle(tester);
    await tester.tap(find.text('All files · 3000').last);
    await _settle(tester);
    expect(_builtFileCards(), 6);

    await tester.tap(find.text('Show folders'));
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

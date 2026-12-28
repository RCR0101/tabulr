// Links from the MCP server; workers/tabulr-mcp/test/tools.test.mjs checks
// that it writes these same ones.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/screens/timetables_screen.dart' show freeName;
import 'package:timetable_maker/services/data/timetable_sharing_service.dart';
import 'package:timetable_maker/utils/app_routes.dart';

import '../helpers/test_data.dart';

void main() {
  final snap = jsonDecode(
    File('workers/tabulr-mcp/test/fixtures/hyderabad-mini.json').readAsStringSync(),
  ) as Map;
  final courses = [
    for (final e in (snap['courses'] as Map).entries)
      Course.fromJson(Map<String, dynamic>.from(e.value as Map), courseCode: e.key as String),
  ];
  Future<SharedTimetableData?> open(String link, {Campus campus = Campus.hyderabad, List<Course>? from}) =>
      TimetableSharingService.sharedFromPicks(
        AppRoutes.shareCodeInText(link)!, campus, () async => from ?? courses);
  Matcher refuses(String text) =>
      throwsA(isA<FormatException>().having((e) => e.message, 'message', contains(text)));

  /// [body] as the server would finish it.
  String link(String body, [String name = '']) =>
      'https://tabulr.net/s/$body.${TimetableSharingService.linkCheck(body)}${name.isEmpty ? '' : '.~$name'}';

  test('import rejects different practicals but ignores a repeated pick', () async {
    await expectLater(open(link('hyderabad-2026-1.CSF212_P1.CSF212_P2')), refuses('Choose one'));
    expect((await open(link('hyderabad-2026-1.CSF212_P1_P1')))!.sections, hasLength(1));
  });

  test('opens the sections named in the link', () async {
    // Written out in full: the server's own test expects this exact link.
    final data = await open(
        'https://tabulr.net/s/hyderabad-2026-1.CSF212_L1_P1.MATHF211_L1_T1.xe78ez.~Sem_1_2026-27');
    expect([for (final s in data!.sections) '${s.courseCode} ${s.sectionId}'],
        ['CS F212 L1', 'CS F212 P1', 'MATH F211 L1', 'MATH F211 T1']);
    expect(data.name, 'Sem 1 2026-27');
    expect(data.creditBasis, CreditBasis.units);
  });

  test('a shared timetable is only added where its section ids mean the same', () {
    SharedTimetableData shared({String campus = 'goa', String? term}) => SharedTimetableData(
      code: 'x', name: 'x', ownerName: 'x', campus: campus, term: term, createdAt: DateTime(2026),
      sections: [makeSelectedSection(), makeSelectedSection(sectionId: 'L9')],
    );
    const now = '2026-2027_sem2';
    expect(shared().importProblem(Campus.pilani, now), contains('for Goa. Switch to that campus'));
    expect(shared(term: '2026-2027_sem1').importProblem(Campus.goa, now), contains('another semester'));
    expect(shared(term: now).importProblem(Campus.goa, now), isNull);
    // Shares from before these were stored.
    expect(shared().importProblem(Campus.goa, now), isNull);
    expect(shared(campus: '').importProblem(Campus.goa, now), isNull);
    // Free Time compares hours, which are the same on every campus.
    expect(shared().importProblem(null, now), isNull);
    expect(shared(term: '2026-2027_sem1').importProblem(null, now), contains('another semester'));

    final (:here, :gone) = shared().splitBy([makeCourse()]);
    expect([for (final s in here) s.sectionId], ['L1']);
    expect(gone, ['CS F111-L9']);
  });

  test('a name from a link is plain and short', () async {
    Future<String> name(String n) async => (await open(link('hyderabad-2026-1.CSF212_L1', n)))!.name;
    expect(await name('2-1_fewest_gaps'), '2-1 fewest gaps');
    expect(await name('%3Cb%3Ehi%3C%2Fb%3E'), 'hi');
    expect(await name('a' * 200), hasLength(60));
    expect(await name(''), 'My timetable');
  });

  test('finds codes and ids printed with spaces and brackets', () async {
    final source = courses.first;
    final odd = Course.fromJson({
      ...source.toJson(),
      'sections': [
        {...source.sections.first.toJson(), 'sectionId': 'L2R\nM'},
      ],
    }, courseCode: 'BITS F240 (RMIT)');
    final data = await open('https://tabulr.net/s/goa-x.BITSF240%28RMIT%29_L2RM.owpgic.~My_timetable',
        campus: Campus.goa, from: [odd]);
    expect(data!.sections.single.courseCode, 'BITS F240 (RMIT)');
    expect(data.sections.single.sectionId, 'L2R\nM');
  });

  test('says what is wrong instead of importing part of it', () async {
    await expectLater(open(link('pilani-2026-1.CSF212_L1')), refuses('is for Pilani'));
    await expectLater(open(link('hyderabad-2026-1.CSF212_L1_P99')), refuses('CSF212 P99'));
    await expectLater(open(link('hyderabad-2026-1.CSF999_L1')), refuses('CSF999 L1'));
  });

  test('last semester\'s link does not become this semester\'s classes', () async {
    expect(TimetableSharingService.termOf(courses), '2026-1');
    expect(TimetableSharingService.termOf(const []), isNull);
    await expectLater(open(link('hyderabad-2025-2.CSF212_L1')), refuses('another semester'));
    expect(await open(link('hyderabad-x.CSF212_L1')), isNotNull); // dates weren't out yet
  });

  test('a link copied wrongly is refused, not opened as another section', () async {
    final good = link('hyderabad-2026-1.CSF212_L1_P1');
    for (final bad in [good.replaceFirst('_P1', '_P2'), good.substring(0, good.length - 2), 'hyderabad.CSF212_L1']) {
      await expectLater(open(bad), refuses('incomplete or was changed'), reason: bad);
    }
  });

  test('an ordinary share code is left to Firestore', () async {
    expect(await open('https://tabulr.net/s/5f2c9b1a-0000-4000-8000-abcdefabcdef'), isNull);
    expect(await open('hyderabad'), isNull);
  });

  test('an import never takes a name already in use', () {
    expect(freeName('2-1', {}), '2-1');
    expect(freeName('2-1', {'2-1'}), '2-1 (2)');
    expect(freeName('2-1', {'2-1', '2-1 (2)'}), '2-1 (3)');
  });
}

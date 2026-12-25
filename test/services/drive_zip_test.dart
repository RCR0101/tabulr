import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timetable_maker/models/acad_file.dart';
import 'package:timetable_maker/services/data/drive_zip.dart';

void main() {
  ({String path, AcadFile file}) file(String name, [String? url]) =>
      (path: 'PYQ/$name', file: AcadFile.fromJson({'name': name, 'url': url ?? 'https://x.test/$name'}));

  test('the zip holds what arrived, and every other file has a reason', () async {
    final zip = DriveZip([file('a.pdf'), file('gone.pdf'), file('b.pdf'), file('plain.pdf', 'http://x.test/p'), file('none.pdf', 'NA')]);
    expect(zip.total, 3);
    final progress = <int>[];
    await http.runWithClient(
      () => zip.fetch(progress.add),
      () => MockClient((r) async => http.Response(r.url.path, r.url.path == '/gone.pdf' ? 404 : 200)),
    );
    expect(progress, [1, 2, 3]);
    expect({for (final f in zip.failures) f.path}, {'PYQ/gone.pdf', 'PYQ/plain.pdf', 'PYQ/none.pdf'});
    final archive = ZipDecoder().decodeBytes((await zip.encode())!);
    expect([for (final f in archive.files) f.name], ['PYQ/a.pdf', 'PYQ/b.pdf']);
  });

  test("once the day's limit is spent, nothing more is asked for", () async {
    final zip = DriveZip([file('a'), file('b'), file('c')]);
    var asked = 0;
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((_) async {
      asked++;
      return http.Response('', 429, headers: {'x-limit': 'day'});
    }));
    expect((asked, zip.fetched, zip.failures.length), (1, 0, 3));
  });

  test('cancelling stops at once', () async {
    final zip = DriveZip([file('a'), file('b')]);
    var asked = 0;
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((_) async {
      asked++;
      zip.cancelled = true;
      return http.Response('', 200);
    }));
    expect((asked, zip.fetched), (1, 0));
  });
}

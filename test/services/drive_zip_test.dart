import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/acad_file.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';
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

  test('no name can put a file outside the folder', () async {
    final zip = DriveZip([file('../../a.pdf'), (path: '/etc/b.pdf', file: file('b.pdf').file), (path: r'x\..\c.pdf', file: file('c.pdf').file)]);
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((r) async => http.Response('x', 200)));
    final archive = ZipDecoder().decodeBytes((await zip.encode())!);
    expect([for (final f in archive.files) f.name], ['PYQ/a.pdf', 'etc/b.pdf', 'x/c.pdf']);
  });

  test("once the day's limit is spent, nothing more is asked for", () async {
    final zip = DriveZip([file('a'), file('b'), file('c')]);
    var asked = 0;
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((_) async {
      asked++;
      return http.Response('', 429, headers: {'x-limit': 'day'});
    }));
    expect((asked, zip.fetched, zip.failures.length), (1, 0, 3));
    expect(zip.retryBatch().total, 0);
  });

  test('retry requests only transient failures with original folder paths', () async {
    final zip = DriveZip([
      file('ok'), file('gone'), file('retry'), file('network'),
      file('plain', 'http://x.test/plain'), file('absent', 'NA'),
    ]);
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((r) async {
      if (r.url.path == '/network') throw http.ClientException('offline');
      return http.Response('', switch (r.url.path) {
        '/gone' => 404, '/retry' => 503, _ => 200,
      });
    }));
    final retry = zip.retryBatch();
    expect(retry.total, 2);
    final paths = <String>[];
    await http.runWithClient(() => retry.fetch((_) {}), () => MockClient((r) async {
      paths.add(r.url.path);
      return http.Response('file', 200);
    }));
    expect(paths, ['/retry', '/network']);
    final archive = ZipDecoder().decodeBytes((await retry.encode())!);
    expect(archive.files.map((f) => f.name), ['PYQ/retry', 'PYQ/network']);
    expect(retry.retryBatch().total, 0);
    expect(zip.fetched, 1);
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

  test('each file is asked for with the link token of that moment', () async {
    addTearDown(() => AcadDrivesService.fileToken = null);
    AcadDrivesService.fileToken = 'old';
    final zip = DriveZip([file('a', '${AppUrls.acadDrivesBase}/a'), file('b')]);
    AcadDrivesService.fileToken = 'new';
    final asked = <String>[];
    await http.runWithClient(() => zip.fetch((_) {}), () => MockClient((r) async {
      asked.add('${r.url}');
      return http.Response('', 200);
    }));
    expect(asked, ['${AppUrls.acadDrivesBase}/a?t=new', 'https://x.test/b']);
  });
}

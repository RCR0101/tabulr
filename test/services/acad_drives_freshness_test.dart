import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:timetable_maker/services/data/acad_drives_service.dart';

import '../helpers/fake_path_provider.dart';

/// Reloading the page shows what the crawler last found, and still works when
/// the Worker can't be reached.
void main() {
  test('a late index response cannot restore a signed-out token', () async {
    final drives = AcadDrivesService()..forgetAccount();
    final started = Completer<void>();
    final result = Completer<http.Response>();
    final client = MockClient((_) {
      started.complete();
      return result.future;
    });
    AcadDrivesService.fileToken = 'former';
    final pending = http.runWithClient(
      () => drives.fetchAllCoursesData(),
      () => client,
    );
    await started.future;
    drives.forgetAccount();
    expect(AcadDrivesService.fileToken, isNull);
    result.complete(http.Response('{"courses":[]}', 200,
        headers: {'x-file-token': 'late'}));
    await expectLater(pending, throwsStateError);
    expect(AcadDrivesService.fileToken, isNull);
  });

  test('a rebuilt index reaches students on the next load', () async {
    final dir = await Directory.systemTemp.createTemp('drives_fresh_test');
    addTearDown(() => dir.delete(recursive: true));
    PathProviderPlatform.instance = FakePathProvider(dir.path);
    final drives = AcadDrivesService();

    var build = 1;
    var online = true;
    var shardReads = 0;
    final client = MockClient((r) async {
      if (!online) throw const SocketException('offline');
      if (r.url.path.contains('/files/')) {
        shardReads++;
        return http.Response(
          jsonEncode({
            'files': [
              for (var i = 0; i < build; i++) {'id': '$i', 'name': 'f$i.pdf'},
            ],
          }),
          200,
        );
      }
      return http.Response(
        jsonEncode({
          'updatedAt': 'build $build',
          'courses': [
            for (var i = 0; i < build; i++) {'code': 'CS F11$i', 'name': 'x'},
          ],
        }),
        200,
      );
    });

    Future<(int, int)> reload() => http.runWithClient(() async {
      drives.forgetAccount();
      final courses = await drives.fetchAllCoursesData();
      final files = await drives.fetchCourseFiles('CS F110');
      return (courses.length, files.files.length);
    }, () => client);

    expect(await reload(), (1, 1));
    expect(await reload(), (1, 1));
    expect(shardReads, 1, reason: 'nothing was rebuilt, so the copy is good');
    build = 2;
    expect(await reload(), (2, 2));
    expect(shardReads, 2);
    // Pressing refresh on the list also drops courses opened before it.
    build = 3;
    await http.runWithClient(() async {
      await drives.fetchAllCoursesData(refresh: true);
      expect((await drives.fetchCourseFiles('CS F110')).files, hasLength(3));
    }, () => client);
    build = 2;
    await reload();
    online = false;
    expect(await reload(), (2, 2));
  });
}

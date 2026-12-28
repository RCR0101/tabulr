import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/app_tools.dart';

import '../../tool/link_previews.dart';
import '../helpers/preview_harness.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every link opens the same Flutter app with its own preview', () async {
    final routes = {
      for (final item in AppDestinations.all) item.slug,
      for (final tool in AppTool.values)
        if (AppTools.of(tool).segment case final segment?) segment,
    };
    expect(previews.keys, unorderedEquals({...routes, 'home', 'shared'}));
    final hosting =
        jsonDecode(File('firebase.json').readAsStringSync())['hosting'];
    final rewrites = hosting['rewrites'] as List;
    expect(rewrites.first['source'], '/cal/**');
    expect(rewrites.last['source'], '**');
    final paths = {
      for (final item in rewrites) item['source']: item['destination'],
    };
    for (final slug in routes) {
      expect(paths['/$slug'], '/previews/$slug.html');
    }
    expect(paths['/s/**'], '/previews/shared.html');
    expect(paths['/acad-drives/**'], '/previews/acad-drives.html');

    final out = Platform.environment['TABULR_WEB_DIR'];
    final shell = File('${out ?? 'web'}/index.html').readAsStringSync();
    if (out != null) {
      expect(shell, contains('<base href="/">'));
      Directory('$out/previews').createSync(recursive: true);
    }
    await loadPreviewFont();
    for (final slug in previews.keys) {
      final html = previewHtml(shell, slug);
      for (final tag in [
        'og:title',
        'og:description',
        'og:image',
        'twitter:image',
        'twitter:title',
        'description',
      ]) {
        expect('="$tag"'.allMatches(html), hasLength(1), reason: '$slug $tag');
      }
      expect('<title>'.allMatches(html), hasLength(1));
      expect(
        html.substring(0, 3000),
        contains('property="og:image" content="$origin/previews/$slug.png"'),
      );
      if (slug != 'shared') {
        expect(
          html,
          contains(
            'property="og:url" content="$origin/${slug == "home" ? "" : slug}"',
          ),
        );
      } else {
        expect(html, isNot(contains('property="og:url"')));
      }
      expect(html.split('<body').last, shell.split('<body').last);
      expect(html, contains('flutter_bootstrap.js'));
      final bytes = await renderCard(slug);
      expect(bytes.length, lessThan(300000));
      final header = bytes.buffer.asByteData();
      expect(header.getUint32(16), 1200);
      expect(header.getUint32(20), 630);
      if (out != null) {
        File('$out/previews/$slug.png').writeAsBytesSync(bytes);
        File(
          slug == 'home' ? '$out/index.html' : '$out/previews/$slug.html',
        ).writeAsStringSync(html);
      }
    }
  });
}

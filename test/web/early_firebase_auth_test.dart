import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/web_firebase_config.dart';

/// web/index.html starts Firebase Auth before the app boots, and FlutterFire
/// adopts that work instead of loading Firebase itself. That only holds while
/// the page loads the same SDK version, one module for every FlutterFire web
/// plugin, and creates Auth with FlutterFire's exact options. Each drift is a
/// silent slowdown or, for a missing module, a crash at startup.
void main() {
  final html = File('web/index.html').readAsStringSync();

  /// Root directory of a resolved package, wherever the pub cache lives.
  Directory pkg(String name) {
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map<String, dynamic>;
    final p = (config['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == name);
    final root = Uri.parse(p['rootUri'] as String);
    return Directory.fromUri(
      root.isAbsolute
          ? root
          : Directory('.dart_tool').absolute.uri.resolveUri(root),
    );
  }

  String read(Directory d, String rel) => File('${d.path}/$rel').readAsStringSync();

  test('the page loads the SDK version FlutterFire loads', () {
    final sdk = RegExp(r"supportedFirebaseJsSdkVersion = '([^']+)'")
        .firstMatch(read(pkg('firebase_core_web'), 'lib/src/firebase_sdk_version.dart'))!
        .group(1);
    final page = RegExp(r"const FIREBASE_SDK = '([^']+)'").firstMatch(html)!.group(1);
    expect(page, sdk);
  });

  test('the page loads one module per FlutterFire web plugin', () {
    // Every *_web plugin that registers a Firebase service, as resolved now.
    final config =
        jsonDecode(File('.dart_tool/package_config.json').readAsStringSync())
            as Map<String, dynamic>;
    final plugins = (config['packages'] as List)
        .map((p) => (p as Map<String, dynamic>)['name'] as String)
        .where((n) => n.endsWith('_web') && (n.startsWith('firebase_') || n.startsWith('cloud_')));
    final services = <String>{'app'}; // core registers itself as 'app'
    for (final p in plugins) {
      for (final f in Directory('${pkg(p).path}/lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        for (final m in RegExp(r"registerService\(\s*'([a-z-]+)'")
            .allMatches(f.readAsStringSync())) {
          services.add(m.group(1)!);
        }
      }
    }
    final block = RegExp(r'const MODULES = \{([^}]*)\}').firstMatch(html)!.group(1)!;
    final page = RegExp(r"firebase_\w+: '([a-z-]+)'")
        .allMatches(block)
        .map((m) => m.group(1)!)
        .toSet();
    expect(page, services,
        reason: 'A FlutterFire web plugin was added or removed: update MODULES');
  });

  test('Auth is created with FlutterFire\'s own options', () {
    final src = read(pkg('firebase_auth_web'), 'lib/src/interop/auth.dart');
    final flutterfire = RegExp(r'getAuthInstance\(App app\) \{(.*?)\n\}', dotAll: true)
        .firstMatch(src)!
        .group(1)!;
    // Same persistence order, error map and redirect resolver as the page.
    for (final name in [
      'indexedDBLocalPersistence',
      'browserLocalPersistence',
      'browserSessionPersistence',
      'debugErrorMap',
      'browserPopupRedirectResolver',
    ]) {
      expect(flutterfire, contains(name), reason: 'FlutterFire dropped $name');
      expect(html, contains('a.$name'), reason: 'page lacks $name');
    }
    final order = ['indexedDBLocalPersistence', 'browserLocalPersistence', 'browserSessionPersistence'];
    List<int> at(String s) => [for (final n in order) s.indexOf(n)];
    expect(at(flutterfire), orderedEquals([...at(flutterfire)]..sort()));
    expect(at(html), orderedEquals([...at(html)]..sort()));
  });

  test('the config generator reads the web options and the auth domain', () {
    final options = parseWebOptions(
      File('lib/firebase_options.dart.sample').readAsStringSync(),
    );
    expect(options.keys, containsAll(['apiKey', 'appId', 'projectId', 'authDomain']));
    final js = webFirebaseConfigJs(options, authDomain: ' Tabulr.NET ');
    expect(js, contains('"authDomainOverride":"tabulr.net"'));
    expect(js, startsWith('// Generated'));
  });
}

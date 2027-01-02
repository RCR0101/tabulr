import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Runs the start-up script of web/index.html in Node: when it decides that a
/// start is stuck, and what it then deletes.
void main() {
  final html = File('web/index.html').readAsStringSync();
  final script = RegExp(r'<script>(.*?)</script>', dotAll: true)
      .allMatches(html)
      .map((m) => m.group(1)!)
      .singleWhere((s) => s.contains('BOOT_FAIL_LIMIT = '));

  /// Opens the page [ms].length times with [stored] in the browser, each left
  /// after that many milliseconds, or null to reach the first frame. Returns
  /// what is stored at the end and the databases deleted.
  ({Map<String, dynamic> stored, List<dynamic> deleted}) visit(
    Map<String, String> stored,
    List<int?> ms, {
    bool error = false,
  }) {
    final result = Process.runSync('node', ['-e', '''
const vm = require('vm');
const stored = ${jsonEncode(stored)}, deleted = [];
const storage = new Proxy(stored, { get: (t, k) => ({
  getItem: (k) => k in t ? t[k] : null, setItem: (k, v) => { t[k] = String(v); },
  removeItem: (k) => { delete t[k]; }, clear: () => { for (const k in t) delete t[k]; },
})[k] ?? t[k] });
(async () => {
  for (const ms of ${jsonEncode(ms)}) {
    const on = {};
    const window = { addEventListener: (n, f) => (on[n] ??= []).push(f), location: { reload() {} } };
    const fire = (n, e) => (on[n] || []).forEach((f) => f(e || {}));
    vm.runInNewContext(${jsonEncode(script)}, {
      window, navigator: {}, localStorage: storage, location: { origin: 'https://tabulr.net' },
      performance: { now: () => ms }, setTimeout, clearTimeout, AbortController, console,
      caches: { keys: async () => [] },
      indexedDB: {
        databases: async () => [{ name: 'firestore/x' }, { name: 'firebaseLocalStorageDb' }],
        deleteDatabase: (name) => { deleted.push(name); const r = {}; setTimeout(() => r.onsuccess()); return r; },
      },
      fetch: async () => ({ json: async () => ({ version: '1' }) }),
      document: { createElement: () => ({}), querySelector: () => null, body: { appendChild() {} } },
    });
    await new Promise((r) => setTimeout(r, 30));
    if ($error) fire('error', { message: 'boom' });
    // What the page's other script does on the first frame.
    if (ms === null) ['boot_fails', 'boot_purged'].forEach((k) => delete stored[k]);
    else fire('pagehide');
  }
  console.log(JSON.stringify({ stored, deleted }));
})();
''']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    final out = jsonDecode('${result.stdout}'.trim()) as Map<String, dynamic>;
    return (
      stored: out['stored'] as Map<String, dynamic>,
      deleted: out['deleted'] as List,
    );
  }

  const mine = {
    'flutter.user_timetables_list': '["1"]',
    'flutter.timetable_1': '{}',
    'flutter.user_timetable_data': '{}',
    'flutter.cgpa_draft_someone_main': '{}',
    'flutter.guest_import_declined_ids': '[]',
    'firebase:host': 'x',
    'flutter.theme_mode': '1',
  };

  test('leaving while it loads never counts as a broken start', () {
    final after = visit(mine, [3000, 3000, 3000, 3000]);
    expect(after.deleted, isEmpty);
    expect(after.stored, containsPair('flutter.theme_mode', '1'));
  });

  test('two stuck starts clear the stores, but not timetables or the sign-in', () {
    final after = visit(mine, [30000, 30000, 1000]);
    expect(after.deleted, ['firestore/x']);
    expect(
      after.stored.keys,
      containsAll(mine.keys.where((k) => k != 'flutter.theme_mode')),
    );
    expect(after.stored.keys, isNot(contains('flutter.theme_mode')));
  });

  test('a start that crashes counts however soon it is closed', () {
    expect(visit(mine, [500, 500, 500], error: true).deleted, isNotEmpty);
  });

  test('if clearing did not help, the sign-in goes too and timetables stay', () {
    final after = visit(mine, [30000, 30000, 30000, 30000, 30000, 30000]);
    expect(after.deleted, contains('firebaseLocalStorageDb'));
    expect(after.stored.keys, isNot(contains('firebase:host')));
    expect(after.stored, containsPair('flutter.timetable_1', '{}'));
  });

  test('the first frame clears both counters, and the kept keys are the app\'s own', () {
    expect(html, contains('localStorage.removeItem(BOOT_FAIL_KEY)'));
    expect(html, contains('localStorage.removeItem(BOOT_PURGED_KEY)'));
    final keys = File('lib/constants/app_constants.dart').readAsStringSync();
    for (final key in ['user_timetable_data', 'cgpa_draft_', 'user_timetables_list', 'guest_import_declined_ids']) {
      expect(keys, contains("'$key'"));
    }
  });

  test('the page is stamped with the version it ships in', () {
    final version = jsonDecode(File('web/version.json').readAsStringSync())['version'];
    expect(html, contains('<meta name="app-version" content="$version">'));
  });

  /// What happens, in order, when a browser that last ran [ran] opens a page of
  /// release [page] while [live] is out. `start` is the app, `reload` the page.
  List<dynamic> order({String? ran, required String page, required String live, bool repaired = true}) {
    final result = Process.runSync('node', ['-e', '''
const vm = require('vm'), log = [];
const t = { ...(${jsonEncode(ran)} && { app_version: ${jsonEncode(ran)} }), ...($repaired && { asset_cache_bust_v1: '1' }) };
const window = { addEventListener() {}, location: { reload: () => log.push('reload') } };
vm.runInNewContext(${jsonEncode(script)}, {
  window, navigator: {}, location: { origin: 'https://tabulr.net' }, performance: { now: () => 0 }, setTimeout, clearTimeout, AbortController, console,
  localStorage: { getItem: (k) => k in t ? t[k] : null, setItem: (k, v) => { t[k] = String(v); }, removeItem: (k) => { delete t[k]; } },
  caches: { keys: async () => [] }, indexedDB: {},
  fetch: async (url) => {
    const what = url.startsWith('version.json') ? 'version' : 'repair';
    log.push(what);
    await new Promise((r) => setTimeout(r, 20));
    log.push(what + ' answered');
    return { json: async () => ({ version: ${jsonEncode(live)} }) };
  },
  document: { createElement: () => ({}), querySelector: () => ({ content: ${jsonEncode(page)} }), body: { appendChild: (e) => log.push('start ' + e.src) } },
});
setTimeout(() => console.log(JSON.stringify([...log, 'app_version ' + t.app_version, 'repaired ' + t.asset_cache_bust_v1])), 120);
''']);
    expect(result.exitCode, 0, reason: '${result.stderr}');
    return jsonDecode('${result.stdout}'.trim()) as List;
  }

  group('the order of a start', () {
    test('the release it ran last starts without waiting for the version', () {
      expect(order(ran: '1', page: '1', live: '1'), [
        'version', 'start flutter_bootstrap.js?v=1', 'version answered', 'app_version 1', 'repaired 1',
      ]);
    });

    test('an old page brought back after a release is loaded again', () {
      final log = order(ran: '1', page: '1', live: '2');
      expect(log.last, 'repaired 1');
      expect(log, containsAllInOrder(['version answered', 'reload', 'app_version 2']));
    });

    test('the first visit after a release starts the new one, in one go', () {
      expect(order(ran: '1', page: '2', live: '2'), [
        'version', 'version answered', 'start flutter_bootstrap.js?v=2', 'app_version 2', 'repaired 1',
      ]);
    });

    test('a page and a browser both behind load again and start nothing', () {
      final log = order(ran: '1', page: '2', live: '3');
      expect(log, contains('reload'));
      expect(log.where((e) => '$e'.startsWith('start')), isEmpty);
    });

    test('a new browser skips the repair, and one from before it does not', () {
      expect(order(page: '1', live: '1', repaired: false), [
        'version', 'version answered', 'start flutter_bootstrap.js?v=1', 'app_version 1', 'repaired 1',
      ]);
      final old = order(ran: '1', page: '1', live: '1', repaired: false);
      expect(old.where((e) => e == 'repair'), hasLength(5));
      expect(old.indexOf('repair answered'), lessThan(old.indexOf('start flutter_bootstrap.js?v=1')));
    });
  });

  test('every font asked for early is one the app has', () {
    // A name that no longer exists would fetch index.html at every start.
    final early = RegExp(r"if \(!oldFiles\) \[(.*?)\]", dotAll: true).firstMatch(html)!.group(1)!;
    final files = RegExp("'([^']+)'").allMatches(early).map((m) => m.group(1)!).toList();
    expect(files, hasLength(5));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    for (final file in files.where((f) => f.startsWith('assets/assets/'))) {
      final source = file.replaceFirst('assets/', '');
      expect(File(source).existsSync(), isTrue, reason: file);
      expect(pubspec, contains('asset: $source'));
    }
    expect(RegExp(r'asset: assets/fonts/\S+').allMatches(pubspec).map((m) => m.group(0)).toSet(), hasLength(2));
  });
}

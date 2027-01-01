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
      document: { createElement: () => ({}), body: { appendChild() {} } },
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
}

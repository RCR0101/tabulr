import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Today's exceptions. These lists only get shorter: fix the new code instead
/// of adding to them.
const _utilsUsingUi = {
  'lib/utils/app_routes.dart',
  'lib/utils/area_accent.dart',
  'lib/utils/design_constants.dart',
  'lib/utils/guide_content.dart',
  'lib/utils/page_info_helper.dart',
};

const _maxLines = 1400;

/// Older widgets still set their own. Lower it as they move to the theme.
const _fixedFontSizes = 293;

const _ui = ['lib/screens', 'lib/widgets'];

final _usesUi = RegExp(
  r'''^\s*(import|export)\s+['"].*\b(screens|widgets)/''',
  multiLine: true,
);

/// Which part of the app may use which. A failure names the file and the line.
void main() {
  Iterable<File> dartFiles(List<String> folders) => [
    for (final folder in folders)
      ...Directory(folder)
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart')),
  ];

  // Matches whole files, so a call split over two lines still counts.
  List<String> uses(List<String> folders, RegExp what) => [
    for (final f in dartFiles(folders))
      for (final m in what.allMatches(f.readAsStringSync()))
        '${f.path}:${'\n'.allMatches(m.input.substring(0, m.start)).length + 1}: '
            '${m[0]!.trim()}',
  ];

  void onlyIn(Set<String> allowed, List<String> found, String fix) {
    expect(
      found.where((use) => !allowed.contains(use.split(':').first)),
      isEmpty,
      reason: '$fix Do not add the file to the list in this test.',
    );
    expect(
      allowed.difference({for (final use in found) use.split(':').first}),
      isEmpty,
      reason: 'Fixed, thank you. Take these files off the list in this test.',
    );
  }

  test('services and models do not use screens or widgets', () {
    expect(
      uses(['lib/services', 'lib/models', 'lib/repositories'], _usesUi),
      isEmpty,
      reason: 'Return data and let the screen show it.',
    );
  });

  test('route presentation, dropdowns and tabs stay in shared controls', () {
    final rawCalls = uses(
      _ui,
      RegExp(
        r'\b(?:showDialog|showAdaptiveDialog|showModalBottomSheet|DropdownButton(?:FormField)?|TabBar)\s*(?:<[^;()]*>)?\s*\(',
      ),
    );
    expect(
      rawCalls.where((line) => !line.startsWith('lib/widgets/common/')),
      isEmpty,
      reason:
          'Use AppDialog, AppDropdown or AppTabBar. Add reusable variants in widgets/common.',
    );
  });

  test('UI delegates local storage to services', () {
    expect(
      uses(
        _ui,
        RegExp(
          r'package:shared_preferences/|\bSharedPreferences(?:Async|WithCache)?\.',
        ),
      ),
      isEmpty,
      reason:
          'Use StudentStore for student records or a typed data service for local settings.',
    );
  });

  test('screens and widgets reach Firestore through a service', () {
    expect(
      uses(_ui, RegExp(r'FirebaseFirestore\s*\.\s*instance')),
      isEmpty,
      reason: 'Move the read or write into a class in lib/services/data.',
    );
  });

  test('screens and widgets call Cloud Functions through a service', () {
    expect(
      uses(_ui, RegExp(r'package:cloud_functions/')),
      isEmpty,
      reason: 'Move the call into a service, such as AdminService.',
    );
  });

  test('utils do not use screens or widgets', () {
    onlyIn(
      _utilsUsingUi,
      uses(['lib/utils'], _usesUi),
      'Move the code into lib/widgets, or pass in what it needs.',
    );
  });

  test('all libraries and parts stay within the file size limit', () {
    final oversized = <String>[];
    for (final file in dartFiles(['lib'])) {
      final lines = file.readAsLinesSync().length;
      if (lines > _maxLines) oversized.add('${file.path} has $lines lines');
    }
    expect(
      oversized,
      isEmpty,
      reason:
          'Keep files within $_maxLines lines. Extract a dialog, a section '
          'or its logic into a separate file.',
    );
  });

  test('text uses the theme, with no new fixed sizes', () {
    final fixed = uses(['lib'], RegExp(r'fontSize: ?\d')).where(
      (use) => !use.startsWith('lib/services/ui/theme_service.dart'),
    );
    expect(
      fixed.length,
      lessThanOrEqualTo(_fixedFontSizes),
      reason: 'Use Theme.of(context).textTheme, with copyWith for the rest.',
    );
  });

  test('the deploy check watches all app code in the MCP generator', () {
    final script = File('scripts/deploy-backend.sh').readAsStringSync();
    final seen = <String>{};
    void follow(String path) {
      if (!seen.add(path)) return;
      for (final m in RegExp(
        r"^(?:import|export|part) '([^']+)'",
        multiLine: true,
      ).allMatches(File(path).readAsStringSync())) {
        final uri = Uri.parse(m[1]!);
        if (uri.scheme.isEmpty) {
          follow(Uri.parse(path).resolveUri(uri).path);
        } else if (m[1]!.startsWith('package:timetable_maker/')) {
          follow('lib/${uri.pathSegments.skip(1).join('/')}');
        }
      }
    }

    follow('tool/mcp_generator.dart');
    expect(
      seen.where(
        (f) =>
            !f.startsWith('lib/models/') &&
            f != 'lib/constants/app_constants.dart' &&
            !script.contains(f),
      ),
      isEmpty,
      reason: 'Add these files to tabulr-mcp in scripts/deploy-backend.sh.',
    );
  });
}

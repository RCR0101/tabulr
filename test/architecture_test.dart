import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Today's exceptions. These lists only get shorter: fix the new code instead
/// of adding to them.
const _functionsInUi = {
  'lib/screens/credits_screen.dart',
  'lib/widgets/admin/data_freshness_panel.dart',
  'lib/widgets/admin/timetable_changes_review.dart',
  'lib/widgets/admin/upstream_notices_panel.dart',
};

const _utilsUsingUi = {
  'lib/utils/app_routes.dart',
  'lib/utils/area_accent.dart',
  'lib/utils/design_constants.dart',
  'lib/utils/guide_content.dart',
  'lib/utils/page_info_helper.dart',
};

const _maxLines = 1400;

const _longFiles = {
  'lib/mixins/timetable_editor_mixin.dart': 2135,
  'lib/screens/acad_drives_screen.dart': 2214,
  'lib/screens/admin/course_management_screen.dart': 1445,
  'lib/screens/calendar_screen.dart': 1860,
  'lib/screens/course_announcements_screen.dart': 1849,
  'lib/screens/exam_seating_screen.dart': 1405,
  'lib/services/ui/theme_service.dart': 1805,
  'lib/widgets/command_palette.dart': 1675,
  'lib/widgets/timetable/timetable_grid.dart': 1978,
  'lib/widgets/timetable_generator_widget.dart': 1497,
  'lib/widgets/timetable_widget.dart': 1488,
};

const _ui = ['lib/screens', 'lib/widgets', 'lib/mixins'];

final _usesUi = RegExp(
  r'''^\s*(import|export)\s+['"].*\b(screens|widgets|mixins)/''',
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

  test('screens and widgets reach Firestore through a service', () {
    expect(
      uses(_ui, RegExp(r'FirebaseFirestore\s*\.\s*instance')),
      isEmpty,
      reason: 'Move the read or write into a class in lib/services/data.',
    );
  });

  test('screens and widgets call Cloud Functions through a service', () {
    onlyIn(
      _functionsInUi,
      uses(_ui, RegExp(r'package:cloud_functions/')),
      'Move the call into a service, such as AdminService.',
    );
  });

  test('utils do not use screens or widgets', () {
    onlyIn(
      _utilsUsingUi,
      uses(['lib/utils'], _usesUi),
      'Move the code into lib/widgets, or pass in what it needs.',
    );
  });

  test('long files only get shorter', () {
    final lengths = {
      for (final f in dartFiles(['lib'])) f.path: f.readAsLinesSync().length,
    };
    expect(
      [
        for (final MapEntry(key: path, value: n) in lengths.entries)
          if (n > (_longFiles[path] ?? _maxLines))
            '$path has $n lines, the limit is ${_longFiles[path] ?? _maxLines}',
      ],
      isEmpty,
      reason:
          'Move a dialog, a section or the logic into its own file. Do not '
          'raise the limit.',
    );
    expect(
      [
        for (final MapEntry(key: path, value: limit) in _longFiles.entries)
          if ((lengths[path] ?? 0) <= _maxLines)
            '$path: take it off the list'
          else if (lengths[path]! < limit - 50)
            '$path: lower its limit to ${lengths[path]}',
      ],
      isEmpty,
      reason: 'These files got shorter. Update _longFiles in this test.',
    );
  });
}

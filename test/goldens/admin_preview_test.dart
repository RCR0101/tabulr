import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/admin_todo.dart';
import 'package:timetable_maker/models/data_freshness.dart';
import 'package:timetable_maker/widgets/admin/admin_todo_panel.dart';
import 'package:timetable_maker/widgets/admin/admin_workspace.dart';

import '../helpers/preview_harness.dart';

/// The to-do list and the shared admin list, on a phone and a desktop.
void main() {
  setUpAll(loadPreviewFont);

  const todos = [
    AdminTodo(title: 'Timetable is from last term', detail: 'Pilani, Goa. Upload the new booklet.', page: AdminPage.timetable, urgent: true),
    AdminTodo(title: '3 bug reports to answer', detail: 'New, or the student wrote back.', page: AdminPage.bugs),
    AdminTodo(title: '6 courses have no class times', detail: 'Hyderabad. Students can add them, but nothing shows on the grid.', page: AdminPage.courses, codes: ['BITS F101']),
    AdminTodo(title: 'Pilani loads slowly for students', detail: 'Switch to Pilani and open a timetable once. That saves a fast copy for everyone.'),
  ];

  for (final (name, brightness) in previewBrightnesses) {
    for (final (device, size) in [('phone', const Size(780, 1500)), ('desktop', const Size(2000, 1300))]) {
      testWidgets('render admin pieces - $device $name', (tester) async {
        usePreviewSurface(tester, size);
        final opened = <AdminTodo>[];
        final search = TextEditingController();
        addTearDown(search.dispose);
        await tester.pumpWidget(MaterialApp(
          theme: previewTheme(brightness),
          home: Scaffold(
            body: AdminWorkspace(
              padding: EdgeInsets.zero,
              child: ListView(children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: AdminTodoPanel(freshness: Future.value(const []), onOpen: opened.add, itemsForTest: todos),
                ),
                AdminCampusBar(campusId: 'hyderabad', onCampus: (_) {}, controller: search, onSearch: (_) {}, hint: 'Search by name or chamber'),
                AdminListRow(title: 'Professor One', subtitle: 'B-124 · 4 classes', onTap: () {}),
                AdminListRow(title: 'Professor Two', subtitle: 'No chamber yet · no email', subtitleIsProblem: true, onTap: () {}),
              ]),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        await capturePreview(tester, 'admin_pieces_${device}_$name');
        await tester.tap(find.text('3 bug reports to answer'));
        await tester.tap(find.text('Pilani loads slowly for students')); // nowhere to go
        expect(opened.map((t) => t.page), [AdminPage.bugs]);
      });
    }
  }
}

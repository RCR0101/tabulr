import 'package:timetable_maker/models/acad_file.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/models/timetable_display.dart';
import 'package:timetable_maker/screens/admin/drive_submissions_screen.dart';
import 'package:timetable_maker/screens/degree_audit_screen.dart';
import 'package:timetable_maker/services/core/bottleneck_analyzer.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/design_constants.dart';
import 'package:timetable_maker/widgets/acad_tag_editor.dart';
import 'package:timetable_maker/widgets/admin/admin_workspace.dart';
import 'package:timetable_maker/widgets/admin/data_freshness_panel.dart';
import 'package:timetable_maker/widgets/admin/upstream_notices_panel.dart';
import 'package:timetable_maker/widgets/common/tabulr_surface.dart';
import 'package:timetable_maker/widgets/search_filter_widget.dart';
import 'package:timetable_maker/widgets/timetable/course_palette.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';

import '../helpers/preview_harness.dart';

/// Lays out the reworked admin, audit, filter and swap screens at phone and
/// desktop widths and fails on any overflow. PREVIEW=1 also writes the PNGs.
void main() {
  setUpAll(loadPreviewFont);

  Widget audit() {
    const grades = {
      'BITS F225': 'GD', 'CS F111': 'A', 'MATH F111': 'B-', 'BIO F111': 'A-', 'EEE F111': 'E',
      'MATH F112': 'B', 'CS F213': 'A', 'CS F214': 'C',
    };
    final record = AcademicRecord(cgpa: 8, attempts: {
      for (final e in grades.entries)
        AcademicRecord.normalizeCode(e.key): (
          semester: '1-1',
          entry: CourseEntry(courseCode: e.key, courseTitle: e.key, credits: 3, courseType: CourseType.normal, grade: e.value),
        ),
    });
    final slots = {
      '1-1': ['BITS F225', 'MATH F111', 'BIO F111', 'EEE F111'],
      '1-2': ['CS F111', 'MATH F112', 'PHY F111'],
      '2-1': ['CS F213', 'CS F214', 'CS F215|EEE F215'],
      '2-2': ['CS F211', 'CS F212', 'CS F241'],
    };
    return DegreeAuditView(
      audit: DegreeAuditor.audit(
        cdcsBySemester: {for (final e in slots.entries) e.key: CdcSlot.parseAll(e.value)},
        record: record,
      ),
      record: record,
      titles: const {
        'BITSF225': 'Environmental Studies', 'CSF111': 'Computer Programming', 'MATHF111': 'Mathematics I',
        'CSF211': 'Data Structures and Algorithms', 'CSF212': 'Database Systems', 'CSF215': 'Digital Design',
        'EEEF215': 'Digital Design', 'CSF241': 'Microprocessors Programming and Interfacing',
      },
      units: const {'CSF111': 4, 'CSF213': 4, 'CSF211': 4, 'PHYF111': 4, 'BITSF225': 2, 'CSF212': 5},
      needs: const {
        'CSF211': [['CS F111']],
        'CSF212': [['CS F211', 'CS F213'], ['CS F111']],
        'CSF241': [['CS F215', 'EEE F215']],
      },
      current: const {'CSF211', 'CSF241'},
      report: const BottleneckReport(
        bottlenecks: [CourseBottleneck(code: 'CSF211', parity: OfferingParity.sem2Only, gatesDownstream: 2)],
        criticalPath: ['CSF211', 'CSF212', 'CSF241'],
      ),
    );
  }

  Widget admin() => AdminWorkspace(
        child: Column(spacing: AppDesign.spacingMd, children: [
          AdminSection(
            title: 'Upstream changes',
            subtitle: '3 new since you last looked. Apply them, then mark done.',
            trailing: const Icon(Icons.campaign_rounded, size: 19),
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final d in [
                {'kind': 'timetable_changes', 'title': 'Timetable changes 6', 'preview': '14 rows', 'attachments': [{'name': 'timetable-changes-6.pdf', 'url': 'https://x'}]},
                {'kind': 'seating', 'applicable': true, 'title': 'Mid-sem seating arrangement', 'preview': '412 courses, 38 rooms'},
                {'kind': 'bulletin', 'title': 'Bulletin 2026-27'},
              ])
                UpstreamNoticeRow(data: d, onClose: (_) {}, onApply: () {}, onReview: () {}),
            ]),
          ),
          DataFreshnessPanel(rows: Future.value([
            FreshnessRow('Timetable', {'hyderabad': DateTime.now(), 'pilani': DateTime.now(), 'goa': null}, howTo: 'Timetable Upload below'),
            FreshnessRow('Prerequisites', {null: DateTime.now()}, howTo: 'scripts/upload-prerequisites.js'),
          ])),
        ]),
      );

  Widget drives() => AdminWorkspace(
        child: ReviewQueue(
          title: '5 submissions to review',
          onSelect: () {},
          rejectLabel: 'Reject all',
          onRejectAll: () {},
          approveLabel: 'Approve all',
          onApproveAll: () {},
          cards: [
            for (var i = 0; i < 5; i++)
              TabulrSurface(
                padding: const EdgeInsets.all(AppDesign.spacingMd),
                child: Text('Drive $i${i == 1 ? '\nwith a second line' : ''}'),
              ),
          ],
        ),
      );

  Section sec(String id, List<DayOfWeek> days, List<int> hours) => Section(
        sectionId: id, type: SectionType.L, instructor: 'Dr. B', room: '2205',
        schedule: [ScheduleEntry(days: days, hours: hours)],
      );
  TimetableSlot slot(DayOfWeek d, List<int> h, String code) => TimetableSlot(
        day: d, hours: h, courseCode: code, courseTitle: 'Mathematics III', sectionId: 'L1', instructor: 'Dr. A', room: '6101');
  final week = [
    for (final d in [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F]) slot(d, [2], 'MATH F211'),
    for (final d in [DayOfWeek.M, DayOfWeek.T]) slot(d, [3, 4], 'CS F211'),
    slot(DayOfWeek.Th, [6], 'BIO F111'),
  ];
  Widget grid() => Builder(
        builder: (context) => TimetableGrid(
          slots: week,
          layout: TimetableLayout.vertical,
          size: TimetableSize.medium,
          palette: CoursePalette.forCourses(context, week.map((s) => s.courseCode)),
          incompleteSelectionWarnings: const ['MATH F211 has no tutorial picked'],
          alternatives: [
            Course(courseCode: 'MATH F211', courseTitle: 'Mathematics III', lectureCredits: 3, practicalCredits: 0, totalCredits: 3, sections: [
              sec('L1', [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F], [2]),
              for (var i = 2; i < 6; i++) sec('L$i', [DayOfWeek.M, DayOfWeek.W], [2]),
              sec('L6', [DayOfWeek.T, DayOfWeek.Th], [4]),
              sec('L7', [DayOfWeek.T, DayOfWeek.Th], [4]),
            ]),
          ],
          onSectionSwap: (_, _, _) {},
          onRemoveSection: (_, _) {},
        ),
      );

  Widget filters() => SingleChildScrollView(
        child: SearchFilterWidget(onSearchChanged: (_, _) {}, hasBranch: true),
      );

  Widget tagEditor() => Center(
        child: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAcadTagEditor(context, AcadFile.fromJson({
              'name': 'DSA Midsem 2022.pdf', 'resource_type': 'pyq', 'exam': 'midsem', 'acad_year': 2022, 'semester': 1,
              'tags': ['Makeup'],
            }), course: 'CS F211'),
            child: const Text('open'),
          ),
        ),
      );

  Future<void> swap(WidgetTester tester) async {
    await tester.longPress(find.byKey(const ValueKey('block-MATH F211-L1-2')).first);
    await tester.pumpAndSettle();
  }

  Future<void> openFilters(WidgetTester tester) async {
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    // Selecting is what used to overflow: "Clear" joins the presets.
    for (final label in ['MWF', 'Morning']) {
      await tester.ensureVisible(find.text(label));
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }
  }

  final screens = <(String, Widget Function(), Future<void> Function(WidgetTester)?, double?)>[
    ('audit', audit, null, null),
    ('admin', () => SingleChildScrollView(child: admin()), null, null),
    ('drive_queue', () => SingleChildScrollView(child: drives()), null, null),
    ('swap', grid, swap, 760),
    // The editor's side panel: narrow whatever the screen.
    ('filters', filters, openFilters, 380),
    ('tag_editor', tagEditor, (t) async {
      await t.tap(find.text('open'));
      await t.pumpAndSettle();
    }, null),
  ];
  for (final (name, build, act, maxWidth) in screens) {
    for (final (device, size) in [('phone', const Size(780, 1900)), ('desktop', const Size(2480, 1900))]) {
      for (final (label, brightness) in previewBrightnesses) {
        testWidgets('$name $device $label', (tester) async {
          usePreviewSurface(tester, size);
          await tester.pumpWidget(RepaintBoundary(
            key: const ValueKey('screen'),
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: brightness == Brightness.dark
                  ? ThemeService().getDarkThemeData(AppTheme.githubDark)
                  : ThemeService().getLightThemeData(AppTheme.githubDark),
              home: Scaffold(
                body: Align(
                  alignment: Alignment.topLeft,
                  child: SizedBox(width: maxWidth, child: build()),
                ),
              ),
            ),
          ));
          await tester.pumpAndSettle();
          await act?.call(tester);
          expect(tester.takeException(), isNull);
          if (Platform.environment['PREVIEW'] != null) {
            await capturePreview(tester, 'round3_${name}_${device}_$label', boundaryFinder: find.byKey(const ValueKey('screen')));
          }
        });
      }
    }
  }
}

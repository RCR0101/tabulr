import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/elective_requirements.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/core/elective_progress.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/widgets/app_workspaces.dart';
import 'package:timetable_maker/widgets/common/tabulr_surface.dart';
import 'package:timetable_maker/widgets/semester_outlook.dart';

import '../helpers/preview_harness.dart';

const targets = ElectiveRequirement(
  huelUnitsMin: 8,
  huelCoursesMin: 3,
  delUnitsMin: 12,
  delCoursesMin: 4,
  opelUnitsMin: 15,
  opelCoursesMin: 5,
);

DegreeAudit sample(int cores, int dels, int opels) {
  List<ClearedElective> cleared(int count) => List.generate(
    count,
    (i) => ClearedElective(
      courseCode: 'CS F3$i',
      courseTitle: 'Elective',
      semester: '2-2',
      grade: 'A',
      credits: 3,
    ),
  );
  return DegreeAudit(
    requirements: List.generate(
      32,
      (i) => CoreRequirement(
        semester: '2-2',
        slot: CdcSlot(['CS F$i']),
        status: i < cores ? CoreStatus.cleared : CoreStatus.pending,
      ),
    ),
    delCourses: cleared(dels),
    clearedDels: dels,
    huelCourses: cleared(3),
    clearedHuels: 3,
    opelCourses: cleared(opels),
    clearedOpels: opels,
  );
}

void main() {
  setUpAll(loadPreviewFont);
  test('both targets matter, including fractional units', () {
    const req = ElectiveRequirement(
      huelUnitsMin: 9,
      huelCoursesMin: 4,
      delUnitsMin: 12,
      opelUnitsMin: 0,
    );
    final byCount = ElectiveProgress(
      ElectivePool.humanities,
      sample(32, 4, 5),
      req,
    );
    expect(byCount.coursesLeft, 1);
    expect(byCount.fraction, .75);
    expect(byCount.met, isFalse);
    const partial = DegreeAudit(
      requirements: [],
      clearedDels: 4,
      delCourses: [
        ClearedElective(
          courseCode: 'CS F301',
          courseTitle: 'Elective',
          semester: '2-2',
          grade: 'B',
          credits: 11.5,
        ),
      ],
    );
    expect(
      ElectiveProgress(ElectivePool.discipline, partial, targets).unitsLeft,
      .5,
    );
  });
  for (final (name, width, scale, complete, dark) in [
    ('complete', 998.0, 1.0, true, true),
    ('desktop', 998.0, 1.0, false, false),
    ('phone', 390.0, 1.0, false, true),
    ('large', 320.0, 1.5, false, false),
  ]) {
    testWidgets('Graduation outlook $name', (tester) async {
      usePreviewSurface(tester, Size(width * 2, 2400));
      final actual = complete ? sample(32, 4, 5) : sample(26, 3, 2);
      final projected = complete ? actual : sample(30, 4, 3);
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme:
              dark
                  ? ThemeService().getDarkThemeData(AppTheme.tabulr)
                  : ThemeService().getLightThemeData(AppTheme.tabulr),
          builder:
              (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: child!,
              ),
          home: AreaAccent(
            workspace: AppWorkspace.degree,
            child: Scaffold(
              body: SingleChildScrollView(
                child: RepaintBoundary(
                  key: const ValueKey('card'),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: TabulrSurface(
                      child: SemesterOutlook(
                        data: (
                          primaryBranch: 'A7',
                          secondaryBranch: null,
                          batch: 2024,
                          record: AcademicRecord.empty,
                          cores: const {},
                          dels: const {},
                          huels: const {},
                          audit: actual,
                          electiveReq: targets,
                        ),
                        projected: projected,
                        checks: complete ? 0 : 2,
                        unknown: name == 'large',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Graduation outlook'));
      await tester.pumpAndSettle();
      expect(find.text('Met'), findsNWidgets(complete ? 3 : 1));
      expect(
        find.text(complete ? '4/4 courses' : '3 → 4/4 courses'),
        findsOneWidget,
      );
      expect(
        find.text(complete ? '12/12 units' : '9 → 12/12 units'),
        findsOneWidget,
      );
      if (!complete) {
        expect(find.text('Planned'), findsOneWidget);
        expect(find.text('2 courses · 6 U left'), findsOneWidget);
        expect(find.text('2 unplanned'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await capturePreview(
        tester,
        'graduation_outlook_$name',
        boundaryFinder: find.byKey(const ValueKey('card')),
      );
    });
  }
}

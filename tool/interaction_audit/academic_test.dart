// This isolated Flutter test uses the same service seams as the CI tests.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:io';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/all_course.dart';
import 'package:timetable_maker/screens/minors_screen.dart';
import 'package:timetable_maker/screens/person_screen.dart';
import 'package:timetable_maker/screens/semester_plan_screen.dart';
import 'package:timetable_maker/services/parsers/performance_sheet_parser.dart';
import 'package:timetable_maker/widgets/cgpa/course_selection_dialog.dart';
import 'package:timetable_maker/widgets/cgpa/performance_sheet_preview_dialog.dart';
import 'package:timetable_maker/widgets/semester_outlook.dart';
import 'package:timetable_maker/models/academic_record.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/cgpa_data.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_history.dart';
import 'package:timetable_maker/models/course_type.dart';
import 'package:timetable_maker/models/elective_pool.dart';
import 'package:timetable_maker/models/minor_programme.dart';
import 'package:timetable_maker/models/minor_progress.dart';
import 'package:timetable_maker/models/prerequisite.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/repositories/prerequisites_repository.dart';
import 'package:timetable_maker/screens/cgpa_calculator_screen.dart';
import 'package:timetable_maker/screens/cgpa_target_screen.dart';
import 'package:timetable_maker/screens/cgpa_trajectory_screen.dart';
import 'package:timetable_maker/screens/course_catalog_screen.dart';
import 'package:timetable_maker/screens/course_guide_screen.dart';
import 'package:timetable_maker/screens/course_screen.dart';
import 'package:timetable_maker/screens/degree_audit_screen.dart';
import 'package:timetable_maker/screens/elective_finder_screen.dart';
import 'package:timetable_maker/screens/elective_shortlist_screen.dart';
import 'package:timetable_maker/screens/professors_screen.dart';
import 'package:timetable_maker/screens/semester_scenario_screen.dart';
import 'package:timetable_maker/services/core/bottleneck_analyzer.dart';
import 'package:timetable_maker/services/core/degree_auditor.dart';
import 'package:timetable_maker/services/core/elective_fit.dart';
import 'package:timetable_maker/services/core/semester_forecast.dart';
import 'package:timetable_maker/services/core/semester_plan.dart';
import 'package:timetable_maker/services/data/branch_structure_service.dart';
import 'package:timetable_maker/services/data/course_guide_service.dart';
import 'package:timetable_maker/services/data/course_history_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/professor_service.dart';
import 'package:timetable_maker/services/data/student_batch.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/utils/course_code.dart';
import 'package:timetable_maker/utils/demo_data.dart';
import 'package:timetable_maker/utils/name_utils.dart';
import 'package:timetable_maker/widgets/charts/cgpa_trajectory_chart.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/common/app_dropdown.dart';
import 'package:timetable_maker/widgets/course_guide_widget.dart';
import 'package:timetable_maker/widgets/elective_course_list.dart';
import 'package:timetable_maker/widgets/minor_details.dart';
import 'package:timetable_maker/widgets/semester_destination.dart';
import 'package:timetable_maker/widgets/semester_plan_board.dart';
import '../../test/helpers/fake_path_provider.dart';
import '../../test/helpers/mock_services.dart';
import '../../test/helpers/preview_harness.dart';
import '../../test/helpers/test_data.dart';
import '../../test/helpers/test_service_setup.dart';
import '../../test/models/academic_record_test.dart' show recordOf;
import '../../test/widgets/elective_course_list_test.dart' show makeLink;

final _courses = {
  for (final (code, title, units) in [
    ('CS F211', 'Data Structures and Algorithms', 4.0),
    ('CS F213', 'Object Oriented Programming', 4.0),
    ('MATH F211', 'Mathematics III', 3.0),
    ('CS F214', 'Logic in Computer Science', 3.0),
    ('CS F372', 'Operating Systems', 4.0),
    ('CS F301', 'Principles of Programming Languages', 3.0),
    ('BITS F464', 'Machine Learning', 3.0),
    ('TEST F001', 'Hours only', 0.0),
    ('TEST F002', 'Large course', 22.0),
  ])
    normalizeCourseCode(code): CourseMasterEntry(
      courseCode: code,
      title: title,
      credits: units,
      creditHours: units == 0 ? 12 : 0,
      type: 'Normal',
    ),
};

MinorCourse _c(String code, String title, {List<String> or = const []}) =>
    MinorCourse(code: code, title: title, units: 3, alternatives: or);

final _minor = MinorProgramme(
  id: 'ds',
  name: 'Data Science',
  description: 'Statistics, machine learning and the systems behind them.',
  minCourses: 5,
  minUnits: 15,
  groups: [
    MinorCourseGroup(
      name: 'Core courses',
      required: 3,
      courses: [
        _c('CS F320', 'Foundations of Data Science'),
        _c('MATH F432', 'Applied Statistical Methods', or: ['ECON F342']),
        _c('BITS F464', 'Machine Learning'),
      ],
    ),
    MinorCourseGroup(
      name: 'Electives',
      courses: [
        _c('CS F415', 'Data Mining'),
        _c('CS F425', 'Deep Learning'),
        _c('BITS F453', 'Computational Learning Theory'),
      ],
    ),
  ],
);

SemesterData _semester(String name, List<String?> grades, {double units = 3}) =>
    SemesterData(
      semesterName: name,
      courses: [
        for (final (i, g) in grades.indexed)
          CourseEntry(
            courseCode: 'CS F${name[0]}${name[2]}$i',
            courseTitle: 'Course $i of $name',
            credits: units,
            courseType: CourseType.normal,
            grade: g,
          ),
      ],
    );

// Diagnostic driver, outside CI. Test completion records successful navigation.
// Inspect OVERFLOW and SHOT lines separately for layout defects and truncation.
// Use only in-memory mock and seed data. No saves or remote services required.
void main() {
  Directory('build/interaction-audit/academic').createSync(recursive: true);
  setUpAll(() async {
    registerFallbackValues();
    await loadPreviewFont();
  });
  for (final (mode, size, scale) in [
    ('large', const Size(640, 1280), 1.35),
    ('desktop', const Size(2240, 1480), 1.0),
    ('phone', const Size(720, 1480), 1.0),
  ]) {
    final phone = mode != 'desktop';
    final theme =
        phone
            ? ThemeService().getLightThemeData(AppTheme.tabulr)
            : ThemeService().getDarkThemeData(AppTheme.tabulr);
    void inspect(
      String name,
      Future<void> Function(
        WidgetTester t,
        Future<void> Function(Widget) pump,
        Future<void> Function(String) cap,
        Future<void> Function(Finder) tap,
      )
      run,
    ) {
      testWidgets('$name $mode', (t) async {
        usePreviewSurface(t, size);
        String stage = 'start';
        final original = FlutterError.onError;
        FlutterError.onError = (e) {
          if (e.exceptionAsString().contains('overflowed by')) {
            debugPrint('OVERFLOW $name $mode $stage ${e.exceptionAsString()}');
            debugPrint(e.toString());
            return;
          }
          original!(e);
        };
        Future<void> pump(Widget w) async {
          await t.pumpWidget(
            RepaintBoundary(
              child: MaterialApp(
                theme: theme,
                debugShowCheckedModeBanner: false,
                builder:
                    (context, child) => MediaQuery(
                      data: MediaQuery.of(
                        context,
                      ).copyWith(textScaler: TextScaler.linear(scale)),
                      child: child!,
                    ),
                home: w,
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        Future<void> cap(String shot) async {
          await t.pumpAndSettle();
          final cut =
              find
                  .byType(RichText)
                  .evaluate()
                  .map((e) => e.renderObject as RenderParagraph)
                  .where(
                    (p) =>
                        p.hasSize &&
                        p.didExceedMaxLines &&
                        p.text.toPlainText().length > 1,
                  )
                  .map((p) => p.text.toPlainText())
                  .toSet();
          debugPrint('SHOT ${name}_${mode}_$shot cut=$cut');
          await capturePreview(
            t,
            '../../build/interaction-audit/academic/${name}_${mode}_$shot',
          );
          stage = 'after $shot';
        }

        Future<void> tap(Finder f) async {
          stage = f.toString();
          expect(f, findsWidgets);
          await t.ensureVisible(f.first);
          await t.pumpAndSettle();
          expect(f.first.hitTestable(), findsOneWidget);
          await t.tap(f.first);
          await t.pumpAndSettle();
        }

        try {
          await run(t, pump, cap, tap);
        } finally {
          FlutterError.onError = original;
          await t.pumpWidget(const SizedBox());
          await t.pump(const Duration(seconds: 30));
        }
      });
    }

    Widget launcher(void Function(BuildContext) open) => Scaffold(
      body: Builder(
        builder:
            (ctx) => TextButton(
              onPressed: () => open(ctx),
              child: const Text('Launch'),
            ),
      ),
    );
    inspect('importWeek', (t, pump, cap, tap) async {
      await pump(
        launcher(
          (ctx) => CourseSelectionDialog.open(
            ctx,
            timetables: [
              makeTimetable(
                name: 'Algorithms plan',
                courses: twoCourseNoClash(),
                selectedSections: [
                  makeSelectedSection(),
                  makeSelectedSection(courseCode: 'MATH F112'),
                  makeSelectedSection(courseCode: 'OLD F111'),
                ],
              ),
            ],
            semesters: ['1-1', '1-2'],
          ),
        ),
      );
      await tap(find.text('Launch'));
      await tap(find.byType(AppDropdown<Timetable>));
      await tap(find.textContaining('Algorithms plan').last);
      await tap(find.byType(AppDropdown<String>));
      await tap(find.text('1-1').last);
      await cap('chosen');
      await tap(find.text('MATH F112'));
      await t.ensureVisible(find.text('OLD F111'));
      await cap('stale');
    });
    inspect('sheet', (t, pump, cap, tap) async {
      await pump(
        launcher(
          (ctx) => PerformanceSheetPreviewDialog.open(
            ctx,
            parsed: ParsedPerformanceSheet(
              studentName: 'Aditya Sharma',
              fromPicture: true,
              cgpa: 8.1,
              semesters: [
                ParsedSemester(
                  rawName: '1-1',
                  normalizedName: '1-1',
                  courses: [
                    ParsedCourseEntry(courseCode: 'CS F111', grade: 'B'),
                    ParsedCourseEntry(courseCode: 'MATH F112', grade: null),
                  ],
                ),
              ],
            ),
            allCourses: [
              AllCourse(
                courseCode: 'CS F111',
                courseTitle: 'Computer Programming',
                creditValue: 3,
                type: 'Normal',
              ),
            ],
          ),
        ),
      );
      await tap(find.text('Launch'));
      await cap('initial');
      await tap(find.text('1-1'));
      await t.ensureVisible(find.textContaining('MATH F112').last);
      await cap('expanded');
    });
    inspect('minorSection', (t, pump, cap, tap) async {
      final courses = twoCourseNoClash();
      final link = makeLink(availableCourses: courses);
      await pump(
        launcher(
          (ctx) => MinorsScreen.openSections(ctx, courses.first, link.link),
        ),
      );
      await tap(find.text('Launch'));
      await tap(find.text('CS F111'));
      await tap(find.text('Add'));
      await cap('added');
    });
    inspect('suggest', (t, pump, cap, tap) async {
      await pump(
        launcher(
          (ctx) => PersonScreen.requestChamber(
            ctx,
            Professor(
              id: 'p1',
              name: 'Dr. Asha Rao',
              chamber: 'D-207',
              email: 'asha@example.com',
              schedule: [],
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
          ),
        ),
      );
      await tap(find.text('Launch'));
      await cap('chamber');
      await tap(find.text('Cancel'));
    });
    inspect('planConflict', (t, pump, cap, tap) async {
      await pump(launcher(SemesterPlanScreen.confirmPreviewCopy));
      await tap(find.text('Launch'));
      await cap('copy');
      await tap(find.text('Cancel'));
    });
    inspect('corePicker', (t, pump, cap, tap) async {
      await pump(
        launcher(
          (ctx) => SemesterPlanScreen.chooseRequirement(
            ctx,
            const [
              CoreRequirement(
                semester: '1-1',
                slot: CdcSlot(['CS F211', 'CS F213']),
                status: CoreStatus.failed,
              ),
            ],
            courses: _courses,
            due: (r) => -1,
          ),
        ),
      );
      await tap(find.text('Launch'));
      await cap('options');
      await tap(find.text('CS F211'));
    });
    final cores = {
      '1-1': [
        const CdcSlot(['CS F111']),
        const CdcSlot(['CS F211', 'CS F213']),
      ],
    };
    final auditData = (
      primaryBranch: 'A7',
      secondaryBranch: null,
      batch: 2024,
      record: AcademicRecord.empty,
      cores: cores,
      dels: const <String>{},
      huels: const <String>{},
      audit: DegreeAuditor.audit(
        cdcsBySemester: cores,
        record: AcademicRecord.empty,
      ),
      electiveReq: null,
    );
    inspect('outlook', (t, pump, cap, tap) async {
      await pump(
        Scaffold(
          body: ListView(
            children: [
              SemesterOutlook(
                data: auditData,
                projected: auditData.audit,
                checks: 0,
                unknown: false,
              ),
            ],
          ),
        ),
      );
      await tap(find.text('Graduation outlook'));
      await cap('expanded');
    });
    inspect('projection', (t, pump, cap, tap) async {
      await pump(
        SemesterScenarioScreen(
          original: [
            ['CS F211'],
            [],
          ],
          plan: const SemesterPlan('semesters', 'Main', 4052),
          label: (i) => 'Semester ${i + 1}',
          courses: _courses,
          actual: AcademicRecord.empty,
          audit: auditData,
          requirements: const [],
          forecast: null,
          minors: Future.value([_minor]),
          balance: false,
        ),
      );
      await tap(find.text('All requirements'));
      await tap(find.text('Remaining requirements'));
      await cap('requirements');
      await t.scrollUntilVisible(
        find.byType(AppDropdown<MinorProgramme>),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(find.byType(AppDropdown<MinorProgramme>));
      await tap(find.text('Data Science').last);
      await tap(find.text('Explore minor courses'));
      await tap(find.byTooltip('Try CS F320'));
      await cap('placement');
    });
    group('CoursePrerequisites', () {
      CoursePrerequisites needs(String code, List<String> first) =>
          CoursePrerequisites(
            courseCode: code,
            hasPrerequisites: first.isNotEmpty,
            groups: [
              for (final c in first)
                PrerequisiteGroup([Prerequisite(courseCode: c, type: 'pre')]),
            ],
          );

      setUp(() {
        CoursesMasterService().seedForTest([
          for (final (code, title) in [
            ('CS F211', 'Data Structures & Algorithms'),
            ('CS F111', 'Computer Programming'),
            ('CS F222', 'Discrete Structures for Computer Science'),
            ('CS F364', 'Design & Analysis of Algorithms'),
            ('CS F999', 'A Course That Is Not Running'),
          ])
            CourseMasterEntry(
              courseCode: code,
              title: title,
              credits: 4,
              type: 'Normal',
            ),
        ]);
        Map<String, dynamic> term(String id, String who) => {
          'term': id,
          'courses': {
            'CS F211': {
              'ic': [who],
              'instructors': [who, 'PROF SECOND NAME'],
              'sections': 6,
            },
          },
        };
        CourseHistoryService().seedForTest(
          CourseHistory.fromBundle([
            term('2024-25-2', 'ASHA RAO'),
            term('2025-26-2', 'VIKRAM SEN'),
          ]),
        );
        CourseScreen.signedInForTest = true;
        CourseScreen.prerequisitesForTest = [
          needs('CS F211', ['CS F111', 'CS F222']),
          needs('CS F364', ['CS F211']),
        ];
        CourseScreen.offeredForTest = [
          makeCourse(
            courseCode: 'CS F211',
            courseTitle: 'Data Structures & Algorithms',
            sections: [
              for (var i = 1; i <= 8; i++)
                makeSection(
                  sectionId: 'L$i',
                  days: [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F],
                  hours: [i],
                  instructor: 'VIKRAM SEN',
                ),
              for (var i = 1; i <= 2; i++)
                makeSection(
                  sectionId: 'P$i',
                  type: SectionType.P,
                  days: [DayOfWeek.T],
                  hours: [i, i + 1],
                  instructor: 'Prof Second Name',
                ),
            ],
            midSemExam: makeExam(
              date: DateTime(2026, 3, 10),
              timeSlot: TimeSlot.MS1,
            ),
          ),
          // Listed without sections, so it is not really running.
          makeCourse(courseCode: 'CS F999', sections: []),
        ];
      });
      tearDown(() {
        CourseScreen.signedInForTest = null;
        CourseScreen.prerequisitesForTest = null;
        CourseScreen.offeredForTest = null;
        CourseHistoryService().seedForTest(CourseHistory.empty);
        CoursesMasterService().resetForTest();
      });

      inspect('course', (t, pump, cap, tap) async {
        await pump(CourseScreen(code: 'CS F211'));
        await tap(find.text('Show 4 more lectures'));
        await cap('expanded');
        if (phone) await tap(find.text('Prerequisites'));
        await tap(find.textContaining('CS F364 ·'));
        await cap('chain');
      });
      inspect('guest', (t, pump, cap, tap) async {
        CourseScreen.signedInForTest = false;
        await pump(CourseScreen(code: 'CS F211'));
        await cap('restricted');
      });
    });
    group('directory', () {
      Map<String, dynamic> term(String id, Map<String, List<String>> courses) =>
          {
            'term': id,
            'courses': {
              for (final MapEntry(:key, :value) in courses.entries)
                key: {
                  'ic': [value.first],
                  'instructors': value,
                  'sections': 2,
                },
            },
          };

      setUp(() {
        CourseHistoryService().seedForTest(
          CourseHistory.fromBundle([
            term('2025-26-2', {
              'CS F211': ['ASHA RAO', 'VIKRAM SEN'],
              'CS F241': ['ASHA RAO'],
              'EEE F241': ['ASHA RAO'],
              'INSTR F241': ['ASHA RAO'],
            }),
            term('2026-27-1', {
              'CS F215': ['ASHA RAO'],
              'ECE F215': ['ASHA RAO'],
              'EEE F215': ['ASHA RAO'],
              'CS F364': ['ASHA RAO'],
            }),
          ]),
        );
        CoursesMasterService().seedForTest([
          for (final (code, title) in [
            ('CS F211', 'DATA STRUCTURES & ALGO'),
            ('CS F215', 'DIGITAL DESIGN'),
            ('ECE F215', 'DIGITAL DESIGN'),
            ('EEE F215', 'DIGITAL DESIGN'),
            ('CS F241', 'MICROPROC & INTERFACING'),
            ('EEE F241', 'MICROPROCESSORS & INTERFACING'),
            ('INSTR F241', 'MICROPROC & INTERFACING'),
            ('CS F364', 'DESIGN & ANALYSIS OF ALGO'),
          ])
            CourseMasterEntry(
              courseCode: code,
              title: readableTitle(title),
              credits: 3,
              type: 'Normal',
            ),
        ]);
        ProfessorScheduleEntry lecture(
          String code,
          List<int> hours,
          List<String> d,
        ) => ProfessorScheduleEntry(
          courseCode: code,
          courseTitle: '',
          sectionId: 'L1',
          room: 'F102',
          days: d,
          hours: hours,
        );
        final now = DateTime(2026);
        ProfessorService().seedForTest([
          Professor(
            id: 'p1',
            name: 'Dr. Asha Rao',
            chamber: 'D-207',
            email: 'asha@example.com',
            schedule: [
              lecture('CS F215', const [2], const ['M', 'W', 'F']),
              lecture('ECE F215', const [2], const ['M', 'W', 'F']),
              lecture('EEE F215', const [2], const ['M', 'W', 'F']),
              lecture('CS F364', const [4], const ['T', 'Th']),
            ],
            createdAt: now,
            updatedAt: now,
          ),
        ]);
      });
      tearDown(() {
        CourseHistoryService().seedForTest(CourseHistory.empty);
        ProfessorService().seedForTest(const []);
      });

      inspect('chamber', (t, pump, cap, tap) async {
        final now = DateTime(2026);
        ProfessorService().seedForTest([
          Professor(
            id: 'p1',
            name: 'Dr. Asha Rao',
            chamber: 'New Academic Block A-207',
            email: 'asha@example.com',
            schedule: [],
            createdAt: now,
            updatedAt: now,
          ),
        ]);
        await pump(const ProfessorsScreen());
        await cap('long');
      });
      inspect('faculty', (t, pump, cap, tap) async {
        CourseScreen.signedInForTest = false;
        CourseScreen.offeredForTest = const [];
        addTearDown(() {
          CourseScreen.signedInForTest = null;
          CourseScreen.offeredForTest = null;
        });
        await pump(const ProfessorsScreen());
        await t.enterText(find.byType(TextField), 'data struct');
        await t.pump(const Duration(milliseconds: 300));
        await cap('more');
        await tap(find.text('Show 1 more'));
        await cap('everyone');
        await tap(find.text('Dr. Asha Rao'));
        await cap('details');
        await tap(find.text('Data Structures & Algorithms'));
        await cap('follow');
      });
    });
    group('CourseEntry', () {
      CourseEntry course(
        String code,
        String title,
        double units, [
        String? grade,
      ]) => CourseEntry(
        courseCode: code,
        courseTitle: title,
        credits: units,
        courseType: CourseType.normal,
        grade: grade,
      );
      SemesterData sem(String name, List<CourseEntry> courses) =>
          SemesterData(semesterName: name, courses: courses);

      final data = CGPAData(
        semesters: {
          '1-1': sem('1-1', [
            course('MATH F111', 'Mathematics I', 3, 'B'),
            course('PHY F111', 'Mechanics, Oscillations and Waves', 3, 'A-'),
            course('CS F111', 'Computer Programming', 4, 'B'),
          ]),
          '1-2': sem('1-2', [
            course('MATH F112', 'Mathematics II', 3),
            course('EEE F111', 'Electrical Sciences', 3),
            course('CHEM F111', 'General Chemistry', 3),
            course('BITS F112', 'Technical Report Writing', 2, 'A'),
          ]),
        },
      );

      inspect('grade', (t, pump, cap, tap) async {
        await pump(CgpaTargetScreen(cgpaData: data));
        await cap('initial');
        await tap(find.byTooltip('Fix the MATH F112 grade'));
        await cap('lock');
        await tap(find.text('B · 8 points'));
        await cap('fixed');
        await t.enterText(find.byType(TextField).first, '11');
        await cap('invalid');
      });
    });
    group('Course', () {
      Course course(
        String code,
        String title,
        List<DayOfWeek> days,
        int hour, {
        int exam = 0,
        List<Section> more = const [],
      }) => makeCourse(
        courseCode: code,
        courseTitle: title,
        practicalCredits: 0,
        sections: [
          makeSection(days: days, hours: [hour]),
          ...more,
        ],
        midSemExam:
            exam == 0
                ? null
                : makeExam(
                  date: DateTime(2026, 3, exam),
                  timeSlot: TimeSlot.MS2,
                ),
        endSemExam: exam == 0 ? null : makeExam(date: DateTime(2026, 5, exam)),
      );
      const mwf = [DayOfWeek.M, DayOfWeek.W, DayOfWeek.F];
      const tth = [DayOfWeek.T, DayOfWeek.Th];

      final dsa = course(
        'CS F211',
        'Data Structures and Algorithms',
        mwf,
        2,
        exam: 10,
        more: [
          makeSection(
            sectionId: 'T1',
            type: SectionType.T,
            days: [DayOfWeek.T],
            hours: [1],
          ),
          makeSection(
            sectionId: 'T2',
            type: SectionType.T,
            days: [DayOfWeek.Th],
            hours: [1],
          ),
        ],
      );
      final dbms = course('CS F212', 'Database Systems', mwf, 3, exam: 12);
      final ml = course('BITS F464', 'Machine Learning', tth, 4, exam: 14);
      final nn = course(
        'BITS F312',
        'Neural Networks and Fuzzy Logic',
        mwf,
        9,
        exam: 15,
      );
      final writing = course('HSS F222', 'Linguistics', tth, 5, exam: 9);
      final film = course('GS F241', 'Creative Thinking', mwf, 5, exam: 8);
      final clash = course(
        'HSS F235',
        'Introductory Philosophy',
        mwf,
        3,
        exam: 7,
      );
      final catalog = [dsa, dbms, ml, nn, writing, film, clash];
      final fit = ElectiveFit(
        core: [
          [dsa],
          [dbms],
        ],
        selected: const [],
        catalog: catalog,
      );
      Future<List<Course>> pool(ElectivePool p) async => switch (p) {
        ElectivePool.discipline => [ml, nn],
        ElectivePool.humanities => [writing, film, clash],
        ElectivePool.open => const [],
      };

      Widget finder(void Function(List<SelectedSection>) used) =>
          ElectiveFinderScreen(
            fit: fit,
            catalog: catalog,
            loadPool: pool,
            basis: CreditBasis.units,
            shortlist: const {'HSS F222'},
            useLabel: 'Use this week',
            onUse: (sections, name) async {
              used(sections);
              return false;
            },
          );
      Widget shortlist({void Function(String)? removed}) =>
          ElectiveShortlistScreen(
            courses: [ml, writing, clash],
            notRunning: const ['GS F232'],
            poolOf:
                (c) =>
                    c == ml ? ElectivePool.discipline : ElectivePool.humanities,
            blockedBy: fit.blockedBy,
            onRemove: removed ?? (_) {},
            onFind: () async {},
          );

      inspect('finder', (t, pump, cap, tap) async {
        await pump(finder((_) {}));
        await cap('summary');
        if (phone) await tap(find.text('Edit'));
        await cap('prefs');
        await tap(find.text('Only from my shortlist'));
        if (phone) {
          await t.drag(find.byType(ListView).first, const Offset(0, 950));
          await t.pumpAndSettle();
          await tap(find.text('Done'));
        }
        await t.ensureVisible(find.text('No week to show'));
        await cap('blocked');
        await t.drag(find.byType(ListView).first, const Offset(0, 900));
        await t.pumpAndSettle();
        if (phone) await tap(find.text('Edit'));
        await tap(find.byTooltip('Fewer DELs'));
        if (phone) {
          await t.drag(find.byType(ListView).first, const Offset(0, 950));
          await t.pumpAndSettle();
          await tap(find.text('Done'));
        }
        await cap('one');
        if (phone) {
          await tap(find.text('Week'));
          await cap('preview');
        }
      });
      inspect('fourElectives', (t, pump, cap, tap) async {
        await pump(finder((_) {}));
        if (phone) await tap(find.text('Edit'));
        await tap(find.byTooltip('More DELs'));
        await tap(find.byTooltip('More HUELs'));
        if (phone) {
          await t.drag(find.byType(ListView).first, const Offset(0, 950));
          await t.pumpAndSettle();
          await tap(find.text('Done'));
        }
        await cap('ready');
        await tap(find.text('4 electives'));
        await cap('expanded');
      });
      inspect('findererror', (t, pump, cap, tap) async {
        var offline = true;
        await pump(
          ElectiveFinderScreen(
            fit: fit,
            catalog: catalog,
            loadPool:
                (p) async => offline ? throw Exception('offline') : pool(p),
            basis: CreditBasis.units,
            shortlist: const {},
            useLabel: 'Use this week',
            onUse: (sections, name) async => false,
          ),
        );
        if (find.text('Couldn’t load electives').evaluate().isEmpty) {
          await t.drag(find.byType(ListView).first, const Offset(0, -490));
          await t.pumpAndSettle();
        }
        await t.ensureVisible(find.text('Couldn’t load electives'));
        await cap('offline');
        offline = false;
        await tap(find.text('Retry'));
        expect(find.text('Use this week'), findsOneWidget);
        await cap('recovered');
      });
      inspect('shortlist', (t, pump, cap, tap) async {
        await pump(shortlist());
        if (phone) {
          await tap(find.byType(AppDropdown<Course>));
          await cap('choose');
          await tap(find.text('HSS F235').last);
        }
        await cap('clash');
        await tap(find.byTooltip('Remove HSS F235 from shortlist'));
        await cap('removed');
      });
    });
    group('CourseGuideEntry', () {
      CourseGuideEntry entry(String code, String name, double credits) =>
          CourseGuideEntry(
            code: code,
            name: name,
            credits: credits,
            type: 'Normal',
          );

      // The awkward cases: a long title, a three-way choice, uneven credits and a
      // fractional unit.
      final semesters = <String, List<CourseGuideSlot>>{
        '2-2': [
          CourseGuideSlot([entry('BITS F225', 'Environmental Studies', 3)]),
          CourseGuideSlot([
            entry('ECON F211', 'Principles of Economics', 3),
            entry('MGTS F211', 'Principles of Management', 3),
          ]),
          CourseGuideSlot([entry('MF F219', 'Manufacturing Processes', 3)]),
          CourseGuideSlot([
            entry(
              'MF F220',
              'Computer Aided Design and Manufacturing Laboratory',
              1.5,
            ),
          ]),
          CourseGuideSlot([
            entry('CS F211', 'Data Structures and Algorithms', 4),
            entry('CS F213', 'Object Oriented Programming', 3),
            entry('CS F214', 'Logic in Computer Science', 3),
          ]),
        ],
        '3-1': [
          CourseGuideSlot([
            entry('MF F311', 'Advanced Manufacturing Processes', 3),
          ]),
          CourseGuideSlot([
            entry('MF F317', 'Production Planning and Control', 3),
          ]),
          CourseGuideSlot([entry('MATH F212', 'Optimization', 3)]),
        ],
      };

      inspect('curriculum', (t, pump, cap, tap) async {
        await pump(
          Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  for (final sem in semesters.keys)
                    CourseGuideSemesterCard(
                      semester: sem,
                      slots: semesters[sem]!,
                      initiallyExpanded: true,
                    ),
                ],
              ),
            ),
          ),
        );
        await cap('choice');
        await t.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -450),
        );
        await cap('tail');
      });
    });
    group('minors', () {
      final record = recordOf({
        'CS F320': (grade: 'A', credits: 3),
        'ECON F342': (grade: 'B', credits: 3),
        'CS F415': (grade: 'B-', credits: 3),
        'CS F425': (grade: 'E', credits: 3),
      });

      inspect('minor', (t, pump, cap, tap) async {
        await pump(
          Scaffold(
            body: MinorDetails(
              minor: _minor,
              progress: MinorProgress.of(_minor, record),
              record: record,
              degreeCodes: null,
              onOpenCourse: (_) {},
              addAction: (c) => c.code == 'BITS F464' ? () {} : null,
            ),
          ),
        );
        await cap('expanded');
        await t.drag(find.byType(ListView).first, const Offset(0, -450));
        await cap('tail');
      });
    });
    group('Widget', () {
      Widget audit() {
        const grades = {
          'BITS F225': 'GD',
          'CS F111': 'A',
          'MATH F111': 'B-',
          'BIO F111': 'A-',
          'EEE F111': 'E',
          'MATH F112': 'B',
          'CS F213': 'A',
          'CS F214': 'C',
        };
        final record = AcademicRecord(
          cgpa: 8,
          attempts: {
            for (final e in grades.entries)
              AcademicRecord.normalizeCode(e.key): (
                semester: '1-1',
                entry: CourseEntry(
                  courseCode: e.key,
                  courseTitle: e.key,
                  credits: 3,
                  courseType: CourseType.normal,
                  grade: e.value,
                ),
              ),
          },
        );
        final slots = {
          '1-1': ['BITS F225', 'MATH F111', 'BIO F111', 'EEE F111'],
          '1-2': ['CS F111', 'MATH F112', 'PHY F111'],
          '2-1': ['CS F213', 'CS F214', 'CS F215|EEE F215'],
          '2-2': ['CS F211', 'CS F212', 'CS F241'],
        };
        return DegreeAuditView(
          audit: DegreeAuditor.audit(
            cdcsBySemester: {
              for (final e in slots.entries) e.key: CdcSlot.parseAll(e.value),
            },
            record: record,
          ),
          record: record,
          titles: const {
            'BITSF225': 'Environmental Studies',
            'CSF111': 'Computer Programming',
            'MATHF111': 'Mathematics I',
            'CSF211': 'Data Structures and Algorithms',
            'CSF212': 'Database Systems',
            'CSF215': 'Digital Design',
            'EEEF215': 'Digital Design',
            'CSF241': 'Microprocessors Programming and Interfacing',
          },
          units: const {
            'CSF111': 4,
            'CSF213': 4,
            'CSF211': 4,
            'PHYF111': 4,
            'BITSF225': 2,
            'CSF212': 5,
          },
          needs: const {
            'CSF211': [
              ['CS F111'],
            ],
            'CSF212': [
              ['CS F211', 'CS F213'],
              ['CS F111'],
            ],
            'CSF241': [
              ['CS F215', 'EEE F215'],
            ],
          },
          current: const {'CSF211', 'CSF241'},
          report: const BottleneckReport(
            bottlenecks: [
              CourseBottleneck(
                code: 'CSF211',
                parity: OfferingParity.sem2Only,
                gatesDownstream: 2,
              ),
            ],
            criticalPath: ['CSF211', 'CSF212', 'CSF241'],
          ),
        );
      }

      inspect('degree', (t, pump, cap, tap) async {
        await pump(Scaffold(body: audit()));
        await cap('summary');
        await tap(find.byType(ChoiceChip).at(1));
        await cap('failed');
        await tap(find.byType(ChoiceChip).at(2));
        await cap('pending');
      });
    });
    group('mocked devices', () {
      tearDown(() => CGPACalculatorScreen.controllerForTest = null);

      inspect('creditMismatch', (t, pump, cap, tap) async {
        final cgpa = MockCGPAService();
        when(() => cgpa.listProfiles()).thenAnswer((_) async => const []);
        when(() => cgpa.prefetch()).thenAnswer((_) async {});
        when(() => cgpa.loadAllCGPAData()).thenAnswer(
          (_) async => CGPAData(
            semesters: {
              '1-1': _semester('1-1', ['A']),
            },
          ),
        );
        CGPACalculatorScreen.controllerForTest =
            () => createTestController(cgpaService: cgpa);
        final timetables = MockTimetableService();
        when(() => timetables.getAllTimetables()).thenAnswer(
          (_) async => [
            makeTimetable(
              name: 'Mixed plan',
              courses: [
                makeCourse(
                  courseCode: 'TEST F001',
                  totalCredits: 0,
                  totalCreditHours: 10,
                ),
                makeCourse(
                  courseCode: 'MATH F112',
                  courseTitle: 'Mathematics II',
                ),
              ],
            ),
          ],
        );
        await pump(CGPACalculatorScreen(timetableService: timetables));
        await tap(find.text('Import'));
        await tap(find.text('A timetable'));
        await tap(find.byType(AppDropdown<Timetable>));
        await tap(find.textContaining('Mixed plan').last);
        await tap(find.text('Import 2'));
        expect(find.text('1 added · 1 skipped'), findsOneWidget);
        await cap('skipped');
      });
      inspect('cgpa', (t, pump, cap, tap) async {
        final cgpa = MockCGPAService();
        var online = false;
        when(() => cgpa.listProfiles()).thenAnswer(
          (_) async => const [(id: 'extra', name: 'Alternate record')],
        );
        when(() => cgpa.loadAllCGPAData(profileId: 'extra')).thenAnswer(
          (_) async => CGPAData(
            semesters: {
              '1-1': _semester('1-1', ['B']),
            },
          ),
        );
        when(() => cgpa.prefetch()).thenAnswer((_) async {});
        when(() => cgpa.loadAllCGPAData()).thenAnswer((_) async {
          if (!online) throw Exception('offline');
          return CGPAData(
            semesters: {
              '1-1': _semester('1-1', ['A']),
              '2-1': _semester('2-1', ['B']),
              '2-2': _semester('2-2', ['B'], units: 1.5),
              '3-1': _semester('3-1', [null]),
            },
          );
        });
        final control = createTestController(cgpaService: cgpa);
        CGPACalculatorScreen.controllerForTest = () => control;

        await pump(const CGPACalculatorScreen());
        await cap('offline');
        online = true;
        await tap(find.text('Try again'));
        await cap('ungraded');
        await tap(find.byTooltip('Switch record'));
        await cap('profiles');
        await tap(find.text('Copy my record, to try things'));
        await cap('copy');
        await tap(find.text('Cancel'));
        await tap(
          phone ? find.text('Analysis') : find.byTooltip('See it by semester'),
        );
        await tap(find.text('Units by semester'));
        await cap('units');
        await tap(find.byTooltip('Close'));
        await tap(
          phone ? find.text('Analysis') : find.byTooltip('See it by semester'),
        );
        await cap('analysis');
        await tap(find.text('SGPA by semester'));
        await cap('sgpa');
        await tap(find.byTooltip('Close'));
        if (phone) await tap(find.byTooltip('Switch semester'));
        await cap('switch');
        await tap(find.text('Add semester'));
        await cap('add');
        await tap(find.text('Cancel'));
        if (phone) await tap(find.byTooltip('Switch semester'));
        await tap(
          phone ? find.text('Remove 3-1') : find.byTooltip('Remove 3-1'),
        );
        await cap('removal');
        await tap(find.text('Cancel'));
        await tap(find.text('Import'));
        await cap('import');
        await tap(find.text('Compulsory courses'));
        await cap('compulsory');
        await tap(find.text('Cancel'));
        await tap(find.byTooltip('Switch record'));
        await tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'Alternate record'),
        );
        await tap(find.byTooltip('Switch record'));
        await tap(find.text('Delete this profile'));
        await cap('delete');
        await tap(find.text('Cancel'));
        control.updateGrade('1-1', 0, 'A');
        await t.pumpAndSettle();
        await tap(find.byTooltip('Switch record'));
        await tap(
          find.widgetWithText(CheckedPopupMenuItem<String>, 'My record'),
        );
        await cap('unsaved');
        await tap(find.text('Stay'));
      });
    });
    group('mocked devices', () {
      tearDown(() {
        CourseCatalogScreen.poolsForTest = null;
        CourseCatalogScreen.historyForTest = null;
        CourseCatalogScreen.offeringCodesForTest = null;
        CourseCatalogScreen.recordForTest = null;
        CoursesMasterService().clear();
      });

      inspect('catalog', (t, pump, cap, tap) async {
        final read = Completer<CourseHistory>();
        CourseCatalogScreen.historyForTest = read.future;
        CoursesMasterService().seedForTest(_courses.values.toList());
        CourseCatalogScreen.recordForTest = AcademicRecord.empty;
        Future.delayed(
          const Duration(milliseconds: 120),
          () => read.completeError(Exception('offline')),
        );
        await pump(const CourseCatalogScreen());
        await cap('offline');
        CourseCatalogScreen.historyForTest = CourseHistory.empty;
        await tap(find.text('Retry'));
        await cap('unknown');
        await t.enterText(find.byType(TextField).first, 'xxEMPTY');
        await t.pump(const Duration(milliseconds: 350));
        await cap('empty');
        await tap(find.text('Reset filters'));
        await cap('reset');
      });
    });

    inspect('scenario', (t, pump, cap, tap) async {
      CoursesMasterService().seedForTest(_courses.values.toList());
      addTearDown(() => CoursesMasterService().clear());
      await pump(
        SemesterScenarioScreen(
          original: [
            ['CS F211', 'CS F213', 'MATH F211'],
            ['CS F372'],
            [],
            [],
          ],
          plan: const SemesterPlan('semesters', 'Main', 4052),
          label: (i) => 'Semester ${i + 1}',
          courses: _courses,
          actual: AcademicRecord.empty,
          audit: null,
          requirements: const [],
          forecast: null,
          minors: Future.value([]),
          balance: false,
        ),
      );
      await cap('start');
      await t.scrollUntilVisible(
        find.text('Try a repeat'),
        150,
        scrollable: find.byType(Scrollable).first,
      );
      await tap(find.text('Try a repeat'));
      await cap('repeat');
      await tap(find.byTooltip('Close'));
      await tap(find.byTooltip('Edit CS F211'));
      await cap('edit');
      await tap(find.text('Expected grade'));
      await cap('grade');
      await tap(find.text('E'));
      await cap('failed');
      await tap(find.byTooltip('Add to Semester 1'));
      await cap('picker');
      if (phone) {
        t.view.viewInsets = const FakeViewPadding(bottom: 590);
        addTearDown(t.view.resetViewInsets);
        await cap('keyboard');
      }
      if (find.byType(TextField).evaluate().isNotEmpty) {
        await t.enterText(find.byType(TextField).first, 'xxnone');
        await cap('empty');
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        await t.enterText(find.byType(TextField).first, 'CS F214');
        await t.pumpAndSettle();
        await tap(find.text('CS F214').last);
        await cap('dirty');
        await tap(find.text('Save as new'));
        await cap('save');
        await tap(find.text('Cancel'));
        await tap(find.text('Reset'));
        await cap('reset');
        await tap(find.text('Undo reset'));
        await cap('undo');
      }
    });

    inspect('plan', (t, pump, cap, tap) async {
      final events = <String>[];
      final terms = [
        ['CS F211', 'CS F213', 'MATH F211', 'CS F214'],
        ['CS F372', 'CS F301', 'BITS F464'],
        ['TEST F001', 'TEST F002', 'OLD F111'],
        <String>[],
      ];
      await pump(
        Scaffold(
          body: SemesterPlanBoard(
            terms: terms,
            label:
                (i) => const SemesterPlan(
                  'semesters',
                  'Main',
                  4052,
                ).label(i, 2024),
            links: PlanLinks([
              CoursePrerequisites(
                courseCode: 'CS F372',
                hasPrerequisites: true,
                groups: [
                  PrerequisiteGroup([
                    Prerequisite(courseCode: 'CS F211', type: 'pre'),
                  ]),
                ],
              ),
            ], terms.expand((t) => t)),
            estimates: const {'CSF211': 'Likely · ran in 3 of 4 Sem 1 terms'},
            planName: 'Main plan',
            onChoosePlan: () => events.add('switch plan'),
            onPlanCore: (slot) => events.add(slot.options.first),
            courses: _courses,
            offered: const {'CSF211': 'Sem 1, 2026–27'},
            warnings: const {
              'CS F372': ['Check before · CS F342'],
            },
            outstanding: const [
              CdcSlot(['CS F211']),
              CdcSlot(['CS F342']),
              CdcSlot(['CS F301']),
            ],
            syncStatus: const Text('Hyderabad · Synced'),
            tools: [
              (label: 'What if?', icon: Icons.science_outlined, run: () {}),
              (
                label: 'Degree Audit',
                icon: Icons.fact_check_outlined,
                run: () {},
              ),
              (
                label: 'Minors',
                icon: Icons.workspace_premium_outlined,
                run: () {},
              ),
            ],
            onAddCourse: (i) => events.add('add $i'),
            onMove: (from, code, to) => events.add('$code $from $to'),
            onBuild: (i) => events.add('build $i'),
            onOpenCourse: (code) => events.add(code),
            onAddSemester: () => events.add('add term'),
            onRemoveSemester: () => events.add('remove term'),
          ),
        ),
      );
      await cap('initial');
      await tap(find.byTooltip('Move or remove CS F211'));
      await cap('menu');
      await tap(find.text('Highlight dependencies'));
      await cap('links');
      await t.drag(find.byType(Scrollable).first, const Offset(0, 1400));
      await t.pumpAndSettle();
      await tap(find.textContaining('remaining cores planned'));
      await cap('remaining');
    });
    inspect('destination', (t, pump, cap, tap) async {
      await pump(
        Scaffold(
          body: Builder(
            builder:
                (context) => TextButton(
                  onPressed:
                      () => pickDestination(
                        context,
                        const SemesterPlan('semesters', 'Main', 4052),
                        List.generate(
                          8,
                          (i) => ['CS F211', 'CS F213', 'CS F214'],
                        ),
                        const CdcSlot(['CS F215', 'ECE F215', 'EEE F215']),
                        suggested: 2,
                        preview: (c, i) => ['16 / 25 units', 'Needs CS F111'],
                      ),
                  child: const Text('Add'),
                ),
          ),
        ),
      );
      await tap(find.text('Add'));
      await cap('choice');
      await tap(find.text('ECE F215'));
      await cap('options');
    });
    inspect('elective', (t, pump, cap, tap) async {
      final courses = twoCourseNoClash();
      final link = makeLink(availableCourses: courses);
      await pump(
        Scaffold(
          body: ElectiveCourseList(
            courses: courses,
            catalog: courses,
            selectionLink: link.link,
          ),
        ),
      );
      await tap(find.text('CS F111'));
      await cap('expanded');
      await tap(find.text('Add'));
      await cap('added');
      await tap(find.text('Remove'));
      await cap('removed');
    });
    inspect('palette', (t, pump, cap, tap) async {
      await pump(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => TextButton(
                  onPressed:
                      () => CommandPalette.show(
                        ctx,
                        onNavigate: (_) {},
                        currentScreen: null,
                        activePlan: DemoData.timetable,
                        onToggleTheme: () {},
                      ),
                  child: const Text('Open'),
                ),
          ),
        ),
      );
      await tap(find.text('Open'));
      await t.enterText(find.byType(TextField).first, 'cgpa');
      await cap('cgpa');
      await t.enterText(find.byType(TextField).first, 'CS F');
      await cap('course');
    });
    group('course data', () {
      late Directory tempDir;

      setUpAll(() async {
        await loadPreviewFont();
        tempDir = await Directory.systemTemp.createTemp('course_guide_batch');
        PathProviderPlatform.instance = FakePathProvider(tempDir.path);
        CoursesMasterService().seedForTest([
          for (final (code, title, units, hours) in [
            ('MATH U101', 'Multivariable Calculus', 0.0, 10.0),
            ('CS U111', 'Computational Thinking and Programming', 0.0, 12.0),
            ('MATH F111', 'Mathematics I', 3.0, 0.0),
            ('BIO F110', 'Biology Laboratory', 1.0, 0.0),
            ('CS F213', 'Object Oriented Programming', 4.0, 0.0),
          ])
            CourseMasterEntry(
              courseCode: code,
              title: title,
              credits: units,
              creditHours: hours,
              type: 'Normal',
            ),
        ]);
      });

      tearDown(() => studentBatchForTest = null);
      tearDownAll(() async {
        CoursesMasterService().resetForTest();
        BranchStructureService()
          ..clearCache()
          ..firestoreForTest = null;
        await tempDir.delete(recursive: true);
      });

      inspect('batch', (t, pump, cap, tap) async {
        studentBatchForTest = 2022;
        final db = FakeFirebaseFirestore();
        final branches = db
            .collection('reference')
            .doc('branches')
            .collection('data');
        await t.runAsync(() async {
          await branches.doc('_metadata').set({
            'branches': ['A7', 'B3'],
            'lastUpdated': '2026-12-18T00:00:00Z',
          });
          await branches.doc('A7').set({
            'branch_code': 'A7',
            'cdcs': {
              '1-1': ['MATH U101', 'CS U111'],
              '2-1': ['CS F213'],
            },
            'by_batch': {
              '2024': {
                '1-1': ['MATH F111', 'BIO F110'],
              },
              '2026': {'2-1': <String>[]},
            },
          });
          BranchStructureService()
            ..clearCache()
            ..firestoreForTest = db;
          // The disk cache is real I/O, which never completes in fake async.
          await BranchStructureService().getAvailableBranches();
        });

        await pump(const CourseGuideScreen());
        await tap(find.byType(AppDropdown<String>));
        await cap('branch');
        await tap(find.textContaining('Computer Science').last);
        await tap(find.text('Year 1 · Semester 1'));
        await cap('early');
        await tap(find.text('Change'));
        await tap(find.byType(AppDropdown<int>));
        await cap('selector');
        await tap(find.textContaining('2026 onwards').last);
        await cap('revised');
        await tap(find.text('Change'));
        await tap(find.textContaining('I have a second branch'));
        await tap(find.byType(AppDropdown<String>).last);
        await cap('second');
      });
    });
    group('course data', () {
      late Directory tempDir;

      setUp(() {
        CourseScreen.signedInForTest = true;
        CourseScreen.offeredForTest = const [];
      });
      tearDown(() {
        CourseScreen.signedInForTest = null;
        CourseScreen.offeredForTest = null;
      });

      setUpAll(() async {
        await loadPreviewFont();
        tempDir = await Directory.systemTemp.createTemp('prereq_sources_test');
        PathProviderPlatform.instance = FakePathProvider(tempDir.path);
        CoursesMasterService().seedForTest([
          for (final (code, title) in [
            ('CE F243', 'Soil Mechanics'),
            ('CE F311', 'Design of Concrete Structures'),
            ('CE F313', 'Foundation Engineering'),
            ('CE F320', 'Design of Reinforced Concrete Structures'),
            ('CE F343', 'Design of Steel Structures'),
            ('CE F420', 'Introduction to Bridge Engineering'),
          ])
            CourseMasterEntry(
              courseCode: code,
              title: title,
              credits: 3,
              type: 'Normal',
            ),
        ]);
      });
      tearDownAll(() async {
        CoursesMasterService().resetForTest();
        PrerequisitesRepository()
          ..resetInMemoryCache()
          ..firestoreForTest = null;
        await tempDir.delete(recursive: true);
      });

      Map<String, dynamic> group(List<(String, String)> options) => {
        'options': [
          for (final (code, type) in options)
            {'course_code': code, 'type': type},
        ],
      };

      // The awkward pair: AND against OR, with options of different types.
      final differing = {
        'course_code': 'CE F420',
        'has_prerequisites': true,
        'groups': [
          group([('CE F311', 'co/pre')]),
          group([('CE F343', 'pre')]),
        ],
        'erp_groups': [
          group([('CE F311', 'co/pre'), ('CE F320', 'pre')]),
        ],
      };
      final agreeing = {
        'course_code': 'CE F313',
        'has_prerequisites': true,
        'groups': [
          group([('CE F243', 'pre')]),
        ],
      };

      final nested = {
        'course_code': 'CE F343',
        'has_prerequisites': true,
        'groups': [
          group([('CE F243', 'pre')]),
        ],
      };

      inspect('needs', (t, pump, cap, tap) async {
        final db = FakeFirebaseFirestore();
        final courses = db
            .collection('reference')
            .doc('prerequisites')
            .collection('courses');
        await t.runAsync(() async {
          await courses.doc('CE_F420').set(differing);
          await courses.doc('CE_F313').set(agreeing);
          await courses.doc('CE_F343').set(nested);
          PrerequisitesRepository()
            ..resetInMemoryCache()
            ..firestoreForTest = db;
          // Warm the in-memory cache here: the disk tier is real I/O, which
          // never completes inside the fake-async test zone.
          await PrerequisitesRepository().getAllCourses();
        });

        await pump(const CourseScreen(code: 'CE F420'));
        if (phone) await tap(find.text('Prerequisites'));
        await cap('sources');
        await Scrollable.ensureVisible(
          t.element(find.text('Needs 1')),
          alignment: .5,
        );
        await cap('before');
        await tap(find.text('Needs 1'));
        await cap('nested');
        await tap(find.text('CE F243'));
        if (phone) await tap(find.text('Prerequisites'));
        await cap('linked');
        await t.pageBack();
        await cap('back');
      });
    });
    group('performance', () {
      setUp(
        () => SharedPreferences.setMockInitialValues({'cgpa_target_main': 8.4}),
      );

      CourseEntry e(String code, String title, String grade) => CourseEntry(
        courseCode: code,
        courseTitle: title,
        credits: 4,
        courseType: CourseType.normal,
        grade: grade,
      );

      // Latest grades: C, B, B-, A-, A over 20 units = CG 8.00.
      final data = CGPAData(
        semesters: {
          '1-1': SemesterData(
            semesterName: '1-1',
            courses: [
              e('CS F111', 'Computer Programming', 'E'),
              e('MATH F111', 'Mathematics I', 'C'),
              e('PHY F111', 'Mechanics, Oscillations and Waves', 'B-'),
            ],
          ),
          '1-2': SemesterData(
            semesterName: '1-2',
            courses: [
              e('BIO F111', 'General Biology', 'A-'),
              e('EEE F111', 'Electrical Sciences', 'A'),
            ],
          ),
          '2-1': SemesterData(
            semesterName: '2-1',
            courses: [
              e('CS F111', 'Computer Programming', 'D'),
              e('MATH F111', 'Mathematics I', 'B'),
            ],
          ),
          '3-1': SemesterData(
            semesterName: '3-1',
            courses: [e('CS F111', 'Computer Programming', 'C')],
          ),
        },
      );

      inspect('retakes', (t, pump, cap, tap) async {
        await pump(
          CgpaTargetScreen(cgpaData: data, initialTab: CgpaTargetTab.retakes),
        );
        await tap(find.byType(AppDropdown<String>));
        await cap('select');
        await tap(find.text('A-').last);
        await t.ensureVisible(find.textContaining('no more retakes allowed'));
        await cap('limit');
        await t.ensureVisible(find.textContaining('found · fewest'));
        await cap('result');
      });
    });
    group('performance', () {
      setUp(
        () => SharedPreferences.setMockInitialValues({'cgpa_target_main': 8.0}),
      );

      SemesterData sem(
        String name,
        List<String> grades, {
        double credits = 4,
      }) => SemesterData(
        semesterName: name,
        courses: [
          for (final (i, g) in grades.indexed)
            CourseEntry(
              courseCode: '$name-$i',
              courseTitle: 'Course $i',
              credits: credits,
              courseType: CourseType.normal,
              grade: g,
            ),
        ],
      );

      final data = CGPAData(
        semesters: {
          '1-1': sem('1-1', ['B', 'B-', 'C', 'A-', 'B']),
          '1-2': sem('1-2', ['A-', 'B', 'B', 'A', 'B-']),
          '2-1': sem('2-1', ['C', 'C-', 'D', 'B-', 'C']),
          '2-2': sem('2-2', ['B', 'B', 'A-', 'B-', 'C']),
          'ST 1': sem('ST 1', ['A'], credits: 3),
          '3-1': sem('3-1', ['A-', 'A', 'B', 'A-', 'A']),
          '3-2': sem('3-2', ['A', 'A', 'A-', 'B', 'A']),
          'ST 2': sem('ST 2', ['B-'], credits: 3),
          '4-1': sem('4-1', ['A-', 'B', 'A', 'A-']),
        },
      );

      inspect('trends', (t, pump, cap, tap) async {
        await pump(CgpaTrajectoryScreen(cgpaData: data));
        await cap('initial');
        final plot = t.getRect(
          find
              .descendant(
                of: find.byType(CgpaTrajectoryChart),
                matching: find.byType(CustomPaint),
              )
              .last,
        );
        final slot = (plot.width - 24) / 9;
        await t.tapAt(Offset(plot.left + 24 + slot * 2.5, plot.center.dy));
        await t.pumpAndSettle();
        expect(find.textContaining('2-1  SGPA 5.60'), findsOneWidget);
        expect(find.text('Target 8.00'), findsOneWidget);
        await tap(find.byTooltip('Next semester'));
        await t.pumpAndSettle();
        expect(find.textContaining('2-2  SGPA'), findsOneWidget);
        final icon = find.byIcon(Icons.chevron_left).first;
        Focus.of(t.element(icon)).requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await t.pumpAndSettle();
        expect(find.textContaining('2-1  SGPA 5.60'), findsOneWidget);

        await cap('keyboard');
      });
    });

    inspect('pool', (t, pump, cap, tap) async {
      CoursesMasterService().seedForTest([
        CourseMasterEntry(
          courseCode: 'CS F211',
          title: 'Data Structures',
          credits: 4,
          type: 'Normal',
        ),
        CourseMasterEntry(
          courseCode: 'CS F320',
          title: 'Data Science',
          credits: 3,
          type: 'Normal',
        ),
      ]);
      CourseCatalogScreen.historyForTest = CourseHistory.empty;
      CourseCatalogScreen.recordForTest = AcademicRecord.empty;
      var answer = Completer<ElectivePools>();
      CourseCatalogScreen.poolsForTest = (_) => answer.future;

      addTearDown(() {
        CourseCatalogScreen.poolsForTest = null;
        CourseCatalogScreen.historyForTest = null;
        CourseCatalogScreen.recordForTest = null;
        CoursesMasterService().clear();
      });
      await pump(const CourseCatalogScreen(initialBranch: 'A7'));
      final del = find.widgetWithText(ChoiceChip, 'DEL');
      await t.ensureVisible(del);
      await t.tap(del);
      await t.pump(const Duration(milliseconds: 500));
      await capturePreview(
        t,
        '../../build/interaction-audit/academic/pool_${mode}_loading',
      );
      answer.completeError(Exception('offline'));
      await cap('failed');
      answer =
          Completer()..complete(
            const ElectivePools(
              cdcs: {'CS F211'},
              dels: {'CS F320'},
              huels: {},
            ),
          );
      await tap(find.text('Retry').last);
      await cap('recovered');
    });
  }
}

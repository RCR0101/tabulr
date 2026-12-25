import 'package:firebase_core/firebase_core.dart';
// Comes with firebase_core; only its test mocks are used.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/mixins/timetable_editor_mixin.dart';
import 'package:timetable_maker/screens/home_screen.dart';

import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';

import '../helpers/mock_services.dart';
import '../helpers/test_data.dart';

void main() {
  // Some services take FirebaseFirestore.instance as they are created.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthService().authForTest = _Auth();
    // Keeps the tour from opening over the page.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  });

  tearDown(() => AuthService().authForTest = null);

  testWidgets('collapsing the course browser preserves unsaved selections', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final course = makeCourse();
    final timetableService = MockTimetableService();
    when(
      () => timetableService.generateTimetableSlots(any(), any()),
    ).thenReturn([]);
    when(
      () => timetableService.getIncompleteSelectionWarnings(any(), any()),
    ).thenReturn([]);
    final timetable = makeTimetable(
      courses: [
        course,
        makeCourse(courseCode: 'AN F311', sections: const []),
        makeCourse(
          courseCode: 'CS F266',
          courseTitle: 'STUDY PROJECT',
          sections: const [],
        ),
      ],
      selectedSections: [
        makeSelectedSection(
          courseCode: course.courseCode,
          sectionId: course.sections.first.sectionId,
          section: course.sections.first,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          timetable: timetable,
          timetableService: timetableService,
        ),
      ),
    );
    await tester.pump();

    expect(find.byTooltip('Collapse course browser'), findsOneWidget);
    expect(timetable.selectedSections, hasLength(1));

    // Before any search: not running this term is hidden, a project isn't.
    final editor =
        tester.state(find.byType(HomeScreen)) as TimetableEditorMixin;
    expect(editor.coursesInBasis.map((c) => c.courseCode), [
      course.courseCode,
      'CS F266',
    ]);

    await tester.tap(find.byTooltip('Collapse course browser'));
    await tester.pump(const Duration(milliseconds: 300));

    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Expand courses panel'), findsOneWidget);
    expect(timetable.selectedSections, hasLength(1));
  });
}

class _Auth extends Mock implements FirebaseAuth {}

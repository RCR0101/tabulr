// Standalone Flutter diagnostics use mock storage outside the default test tree.
// ignore_for_file: invalid_use_of_visible_for_testing_member

import 'dart:async';
import 'dart:io';
import 'package:timetable_maker/services/data/shared_links.dart';
import 'package:timetable_maker/screens/faq_screen.dart';
import 'package:timetable_maker/models/faq_content.dart';
import 'package:timetable_maker/services/ui/page_leave_warning_service.dart';
import 'package:timetable_maker/widgets/app_shell.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/workspace_frame.dart';
import 'package:timetable_maker/widgets/common/app_loading_overlay.dart';
import 'package:timetable_maker/models/cdc_slot.dart';
import 'package:timetable_maker/models/timetable_reconciliation.dart';
import 'package:timetable_maker/services/core/plan_journal.dart';
import 'package:timetable_maker/services/core/semester_plan.dart';
import 'package:timetable_maker/widgets/registration_practice.dart';
import 'package:timetable_maker/widgets/semester_destination.dart';
import 'package:timetable_maker/widgets/shared_links.dart';
import 'package:timetable_maker/widgets/theme_selector_widget.dart';
import 'package:timetable_maker/widgets/timetable_changes_dialog.dart';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
// Comes with firebase_core; only its test mocks are used.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/core/registration.dart';
import 'package:timetable_maker/screens/registration_screen.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/data/registration_access.dart';
import 'package:timetable_maker/services/data/section_availability.dart';
import 'package:timetable_maker/services/data/data_freshness_service.dart';
import 'package:timetable_maker/services/data/student_plan_sync.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';

import '../../test/helpers/fake_path_provider.dart';
import '../../test/helpers/test_data.dart';
import '../../test/helpers/preview_harness.dart';

import 'core_test.dart' show Audit, devices;
import 'package:timetable_maker/widgets/plan_sync_status.dart';
import 'package:timetable_maker/screens/profile_screen.dart';
import 'package:timetable_maker/services/data/profile_service.dart';
import 'package:timetable_maker/constants/app_constants.dart';

class _Member extends Mock implements User {}

class _Record extends Mock implements PlanRecord {}

class _Auth extends Mock implements FirebaseAuth {}

// The timetable library's Connect AI button listens to AdminService.
class _CoreWithStorage extends MockFirebaseApp {
  @override
  Future<List<CoreInitializeResponse>> initializeCore() async {
    final apps = await super.initializeCore();
    apps.single.options.storageBucket = 'demo-test.appspot.com';
    return apps;
  }
}

void main() {
  final service = TimetableService();
  late FakeFirebaseFirestore db;

  // Some services take FirebaseFirestore.instance as they are created.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadPreviewFont();
    TestFirebaseCoreHostApi.setUp(_CoreWithStorage());
    await Firebase.initializeApp();
  });
  setUp(() async {
    final root = installFakePathProvider('interaction_review');
    addTearDown(() => Directory(root).deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    ToastService.presenter =
        ({required message, required type, actionLabel, onAction, onNever}) {};
    db = FakeFirebaseFirestore();
    for (final c in Campus.values) {
      await CampusService.metadataDocRef(
        db,
        c.code,
      ).set({'version': 'v1', 'lastUpdated': '2026-01-01T00:00:00Z'});
      await CampusService.timetableRef(db, c.code).doc('CS_F211').set({
        'course_title': 'DSA',
        'sections': [makeSection().toJson()],
      });
    }
    CourseDataService()
      ..firestoreForTest = db
      ..isAdminForTest = false
      ..clearCache();
    CoursesMasterService().firestoreForTest = db;
    AuthService().authForTest = _Auth();
    await CampusService.setCampus(Campus.hyderabad);
    service.invalidateCache();
    // Keeps the tour from opening over the page.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
  });
  tearDown(() {
    ToastService.presenter = null;
    CourseDataService()
      ..firestoreForTest = null
      ..isAdminForTest = null;
    CoursesMasterService().firestoreForTest = null;
    AuthService().authForTest = null;
  });

  for (final (device, size, scale) in devices) {
    for (final mode in ['load', 'repair', 'missing', 'no_fit', 'closed']) {
      testWidgets('$mode $device', (t) async {
        final a = Audit(t, device, size, scale, folder: 'registration');
        await AuthService().signInAsGuest();
        DataFreshnessService.firestoreForTest = db;
        addTearDown(() => DataFreshnessService.firestoreForTest = null);
        final courses = [
          for (final (i, code) in ['CS F211', 'BIOT F422', 'MATH F212'].indexed)
            makeCourse(
              courseCode: code,
              courseTitle:
                  [
                    'Data Structures and Algorithms',
                    'Nanobiotechnology',
                    'Optimisation and Advanced Numerical Methods',
                  ][i],
              sections: [
                makeSection(hours: [i + 1]),
                if (mode != 'no_fit')
                  for (final n in [2, 3, 4])
                    makeSection(
                      sectionId: 'L$n',
                      hours: [n + 3],
                      instructor: 'Prof. Srinivasan Venkataraman Subramanian',
                    ),
              ],
            ),
        ];
        final week = makeTimetable(
          id: mode,
          courses: mode == 'load' ? [] : courses,
          selectedSections: [
            for (final c in courses)
              makeSelectedSection(
                courseCode: c.courseCode,
                section: c.sections.first,
              ),
          ],
        );
        final session = Registration(week);
        if (mode == 'missing') {
          await session.store.put(session.key, [
            '+CS F211 L1',
            '+EEE F351 L2',
            '-MATH F212 L1',
          ]);
        }
        if (mode == 'closed') {
          await session.store.put(session.key, [
            '+CS F211 L1',
            '+BIOT F422 L1',
            '+MATH F212 L1',
          ]);
        }
        final controller = TimetableEditorController(
          service: service,
          onUnsavedChanged: (_) {},
          onCourseAdded: (_) {},
          onError: fail,
        )..currentTimetable = week;
        addTearDown(controller.dispose);
        final access =
            RegistrationAccess()
              ..setAccount('uid', 'f20231234@hyderabad.bits-pilani.ac.in')
              ..apply({
                'availability_hyderabad_enabled': mode == 'repair',
                'current_term': week.term ?? '2026-2027_sem2',
              });
        addTearDown(access.dispose);
        final now = DateTime.now().millisecondsSinceEpoch;
        await a.open(
          RegistrationScreen(
            editor: controller,
            availabilityFactory:
                (tt) => SectionAvailability(
                  campus: tt.campus.code,
                  term: tt.term,
                  plan: tt.id,
                  access: access,
                  versions: Stream.value('v1'),
                  call:
                      (args) async => {
                        'version': 'v1',
                        'now': now,
                        'until': now + 900000,
                        'rows': {
                          'CS F211 L1': {'at': now - 60000, 'status': 'Closed'},
                          'BIOT F422 L1': {
                            'at': now - 901000,
                            'status': 'Open',
                            'seats': 8,
                            'capacity': 150,
                          },
                          'MATH F212 L1': {
                            'at': now - 90000,
                            'status': 'Wait List',
                          },
                        },
                      },
                ),
          ),
        );
        if (mode != 'load') await t.pumpAndSettle();
        await a.shot(mode);
        if (mode == 'load') {
          List<double> positions() => [
            for (int i = 0; i < 3; i++)
              t.getCenter(find.text('Selected').at(i)).dy,
          ];
          final before = positions();
          controller.addCourses(courses);
          await a.settle();
          expect(positions(), before);
          await a.shot('loaded');
        } else if (mode == 'repair') {
          await a.press('Auto · 15 min');
          await a.shot('refresh');
          await a.tap(find.byType(CheckedPopupMenuItem<String>));
          await a.press('What if full?');
          await a.shot('rehearse');
          await a.press('End rehearsal');
          await a.press('Mark full');
          await a.shot('alternatives');
          await t.ensureVisible(find.text('Use this week').first);
          await a.settle();
          await a.shot('apply');
        } else if (mode == 'no_fit') {
          await a.press('Find backup');
          await a.shot('find_backup');
          expect(find.text('Course code or name'), findsOneWidget);
          await a.tap(find.byTooltip('Close').last);
          if (device != 'desktop') {
            await t.drag(find.byType(ListView).first, const Offset(0, 1000));
            await a.settle();
          }
          await a.press('Backups');
          await a.shot('backup');
          await a.tap(find.text('Add a course'));
          await a.shot('backup_find');
          await a.tap(find.byTooltip('Close').last);
          await a.settle();
          await a.tap(find.byTooltip('Close').last);
          await a.settle();
          await a.press('Full');
          await a.shot('failure');
        } else if (mode == 'missing') {
          await a.press('Review');
          await a.shot('review');
          await a.press('Close');
          await a.press('Unlock');
          await a.shot('unlocked');
        } else {
          await a.press('Remaining (0)');
          await a.shot('complete');
          if (device != 'desktop') {
            await a.tap(find.byTooltip('Registration options'));
            await a.shot('menu');
            await a.press('Reset registration');
          } else {
            await a.tap(find.byTooltip('Reset registration'));
          }
          await a.shot('reset');
          await a.press('Cancel');
        }
        await t.pumpWidget(const SizedBox());
        await a.settle();
      });
    }
    testWidgets('semester destination $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'detail');
      await AuthService().signInAsGuest();
      final store = StudentStore.current();
      final plan = SemesterPlan(
        'semesters.14',
        'Data science minor with summer school and exchange',
        4053,
      );
      await store.put(SemesterPlan.index, [plan.encoded]);
      await a.open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => Column(
                  children: [
                    TextButton(
                      onPressed:
                          () => chooseSemesterPlan(ctx, store, plan, [[]]),
                      child: const Text('Plans'),
                    ),
                    TextButton(
                      onPressed:
                          () => planFromAudit(
                            ctx,
                            const CdcSlot(['CS F211', 'CS F212']),
                          ),
                      child: const Text('Destination'),
                    ),
                  ],
                ),
          ),
        ),
      );
      await a.press('Destination');
      await a.shot('destination');
      await a.press(plan.name);
      await a.press('CS F211');
      await a.shot('term');
      await a.tap(find.byTooltip('Close'));
      for (final (label, tag) in [
        ('Change first semester', 'start'),
        ('Duplicate current plan', 'copy'),
        ('Delete current plan', 'delete'),
      ]) {
        await a.press('Plans');
        if (tag == 'start') await a.shot('plans');
        await a.press(label);
        await a.shot(tag);
        if (tag == 'start') {
          await a.tap(find.byTooltip('Close'));
        } else {
          await a.press('Cancel');
        }
      }
    });
    testWidgets('notice and practice $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'detail');
      await AuthService().signInAsGuest();
      final courses = [
        makeCourse(
          sections: [
            makeSection(),
            makeSection(sectionId: 'L2', hours: [5]),
          ],
        ),
      ];
      final notices = TimetableReconciliation([
        for (int i = 0; i < 6; i++)
          SectionChange(
            courseCode: 'BIOT F${421 + i}',
            courseTitle:
                'Seminar on Advanced Bioengineering and Applied Data Science',
            sectionId: 'L1',
            oldSection: makeSection(),
            newSection: i == 5 ? makeSection(hours: [6]) : null,
            changedFields: i == 5 ? ['Timing'] : [],
            courseDropped: i < 4,
          ),
      ]);
      await a.open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => Column(
                  children: [
                    TextButton(
                      onPressed:
                          () => TimetableChangesNotice.notify(ctx, notices),
                      child: const Text('Changes'),
                    ),
                    TextButton(
                      onPressed:
                          () => practiseRegistration(
                            ctx,
                            Registration(makeTimetable(courses: courses)),
                          ),
                      child: const Text('Practise'),
                    ),
                    TextButton(
                      onPressed: () => ThemeSelectorDialog.show(ctx),
                      child: const Text('Themes'),
                    ),
                  ],
                ),
          ),
        ),
      );
      await a.press('Changes');
      await a.shot('changes');
      await a.press('Got it');
      await a.press('Themes');
      await a.shot('themes');
      await a.tap(find.byTooltip('Close'));
      await a.press('Practise');
      await a.shot('practice');
      await a.press('Full');
      await a.shot('full');
    });
    testWidgets('shared links retry $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'detail');
      final auth = _Auth();
      final user = _Member();
      when(() => user.uid).thenReturn('uid');
      // Fail owner lookup within SharedLink.load before it can start a query.
      when(() => user.email).thenThrow(StateError('Owner lookup failed'));
      when(() => auth.currentUser).thenReturn(user);
      final changes = StreamController<User?>.broadcast();
      addTearDown(changes.close);
      when(() => auth.authStateChanges()).thenAnswer((_) => changes.stream);
      AuthService().authForTest = auth;
      await a.open(
        Scaffold(
          body: Builder(
            builder:
                (ctx) => TextButton(
                  onPressed:
                      () => showSharedLinks(
                        ctx,
                        [],
                        load: (plans) => SharedLink.load(plans, database: db),
                      ),
                  child: const Text('Links'),
                ),
          ),
        ),
      );
      await a.press('Links');
      await a.shot('links');
      await a.press('Refresh');
      expect(find.textContaining('Could not check'), findsOneWidget);
      when(() => user.email).thenReturn('test@hyderabad.bits-pilani.ac.in');
      await db
          .collection(FirestoreCollections.sharedTimetables)
          .doc('example-123')
          .set({'ownerId': 'uid', 'name': 'Second semester', 'campus': 'Goa'});
      await a.press('Refresh');
      await a.shot('links_ready');
      await a.tap(find.byTooltip('Revoke link'));
      await a.shot('links_revoke');
      await a.press('Cancel');
      expect(find.byTooltip('Revoke link'), findsOneWidget);
      when(() => auth.currentUser).thenReturn(null);
      changes.add(null);
      await a.settle();
      expect(find.textContaining('Account changed'), findsOneWidget);
      expect(find.byTooltip('Revoke link'), findsNothing);
      await a.shot('links_changed');
    });
    testWidgets('unsaved exit and rules $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'detail');
      final auth = _Auth();
      final user = _Member();
      when(() => user.uid).thenReturn('uid');
      when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
      when(() => auth.currentUser).thenReturn(user);
      when(() => auth.authStateChanges()).thenAnswer((_) => Stream.value(user));
      AuthService().authForTest = auth;
      ProfileService().firestoreForTest = db;
      addTearDown(() => ProfileService().firestoreForTest = null);
      await a.open(const AppShell(initialScreen: DrawerScreen.faq));
      await a.settle();
      PageLeaveWarningService().setUnsaved('audit', true);
      addTearDown(() => PageLeaveWarningService().clear('audit'));
      await a.tap(find.byTooltip('Account'));
      await a.press('Sign out');
      await a.shot('unsaved');
      await a.press('Cancel');
      expect(PageLeaveWarningService().hasUnsavedChanges, isTrue);
    });
    if (device != 'desktop') {
      testWidgets('academic rules topics $device', (t) async {
        final a = Audit(t, device, size, scale, folder: 'detail');
        await a.open(const FaqScreen());
        await a.press('All topics');
        await a.shot('topics');
        await a.tap(find.text(faqCategories.first.title).last);
        await a.shot('topic_selected');
        await a.tap(find.text(faqCategories.first.title).first);
        await a.tap(find.text('All topics').last);
        expect(find.text('All topics'), findsOneWidget);
      });
    }
    testWidgets('install instructions and loading $device', (t) async {
      final a = Audit(t, device, size, scale, folder: 'detail');
      late BuildContext ctx;
      await a.open(
        Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      if (!ctx.mounted) fail('Detached host');
      final nav = Navigator.of(ctx);
      WorkspaceFrame.showAppleInstall(ctx);
      await a.settle();
      await a.shot('apple_install');
      await a.tap(find.byTooltip('Close'));
      if (!ctx.mounted) fail('Detached host');
      AppLoadingOverlay.show(ctx, message: 'Preparing your timetable…');
      await a.settle();
      await a.shot('loading');
      await nav.maybePop();
      await a.settle();
      expect(find.text('Preparing your timetable…'), findsOneWidget);
      nav.pop();
      await a.settle();
    });
    testWidgets('profile $device', (t) async {
      final a = Audit(t, device, size, scale);
      final auth = _Auth();
      final user = _Member();
      when(() => user.uid).thenReturn('uid');
      when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
      when(() => auth.currentUser).thenReturn(user);
      AuthService().authForTest = auth;
      final profile = ProfileService()..invalidateCache();
      addTearDown(() {
        profile.firestoreForTest = null;
        profile.invalidateCache();
      });
      profile.firestoreForTest = FakeFirebaseFirestore(
        securityRules:
            'service cloud.firestore {\n  match /databases/{database}/documents {\n  }\n}',
      );
      await a.open(const ProfileScreen());
      await a.shot('profile_error');
      profile.firestoreForTest = db;
      await db
          .collection(FirestoreCollections.users)
          .doc('xH')
          .collection(FirestoreCollections.profile)
          .doc(FirestoreCollections.data)
          .set({'studentId': '2023A7PS0100H'});
      await a.press('Try again');
      await a.shot('profile_recovered');
      await t.ensureVisible(find.text('None'));
      await t.tapAt(t.getCenter(find.text('None')));
      await a.settle();
      await a.shot('profile_dual');
      Navigator.of(t.element(find.byType(ProfileScreen))).pop();
      await a.settle();
      await t.ensureVisible(find.text('2024 and earlier'));
      await t.tapAt(t.getCenter(find.text('2024 and earlier')));
      await a.settle();
      expect(find.text('2025'), findsWidgets);
      await a.shot('profile_batch');
    });
    testWidgets('sync $device', (t) async {
      final a = Audit(t, device, size, scale);
      final record = _Record();
      final status = ValueNotifier(PlanSyncState.checking);
      when(() => record.state).thenReturn(status);
      await a.open(
        Scaffold(
          body: Center(child: PlanSyncStatus(record, label: 'Progress')),
        ),
      );
      for (final s in PlanSyncState.values) {
        status.value = s;
        await a.settle();
        if (s == PlanSyncState.failed || s == PlanSyncState.offline) {
          await a.shot('sync_${s.name}');
        }
      }
    });
  }
}

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:timetable_maker/utils/course_filters.dart';
import 'package:timetable_maker/widgets/course_list_widget.dart';
import 'package:timetable_maker/widgets/command_palette.dart';
import 'package:timetable_maker/widgets/quick_replace_view.dart';
import 'package:timetable_maker/widgets/search_filter_widget.dart';
import 'package:timetable_maker/widgets/tutorial_service.dart';
import 'package:timetable_maker/widgets/timetable/timetable_agenda.dart';
import 'package:timetable_maker/widgets/timetable/timetable_grid.dart';
import 'package:timetable_maker/services/core/timetable_repair_service.dart';
import 'package:timetable_maker/services/data/courses_master_service.dart';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// Comes with firebase_core; only its test mocks are used.
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/screens/generator_screen.dart';
import 'package:timetable_maker/screens/home_screen.dart';
import 'package:timetable_maker/services/core/clash_detector.dart';
import 'package:timetable_maker/services/core/timetable_editor_controller.dart';
import 'package:timetable_maker/services/core/timetable_service.dart';
import 'package:timetable_maker/services/data/course_data_service.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/services/data/server_reads.dart';
import 'package:timetable_maker/services/data/user_settings_service.dart';
import 'package:timetable_maker/services/ui/toast_service.dart';

import '../helpers/day_tab.dart';
import '../helpers/test_data.dart';

/// What editing and saving a timetable does, whatever the page around it.
void main() {
  late List<({String message, ToastType type, VoidCallback? action})> toasts;

  setUpAll(() async {
    registerFallbackValue(makeTimetable());
    // Some services take FirebaseFirestore.instance as they are created.
    TestWidgetsFlutterBinding.ensureInitialized();
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
  });
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AuthService().authForTest = _Auth();
    // Keeps the tour from opening over the page.
    await UserSettingsService().markTutorialCompleted('onboarding_skipped');
    toasts = [];
    ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) =>
        toasts.add((message: message, type: type, action: onAction));
  });
  tearDown(() {
    ToastService.presenter = null;
    AuthService().authForTest = null;
  });

  // A and B share a class hour, A and C an exam slot. BIG takes 23 units.
  final exam = makeExam(date: DateTime(2026, 3, 10), timeSlot: TimeSlot.MS1);
  List<Course> courses() => [
    makeCourse(courseCode: 'A F111', midSemExam: exam, sections: [
      makeSection(days: [DayOfWeek.M], hours: [1]),
      makeSection(sectionId: 'L2', days: [DayOfWeek.M], hours: [2]),
    ]),
    makeCourse(courseCode: 'B F111', sections: [makeSection(days: [DayOfWeek.M], hours: [1])]),
    makeCourse(courseCode: 'C F111', midSemExam: exam, sections: [makeSection(days: [DayOfWeek.T], hours: [4])]),
    makeCourse(courseCode: 'BIG F111', lectureCredits: 23, practicalCredits: 0, sections: [makeSection(days: [DayOfWeek.F], hours: [6])]),
  ];

  Future<({HomeScreenState editor, Timetable tt, _Service service, List<bool> dirty})> open(
    WidgetTester tester,
  ) async {
    final tt = makeTimetable(courses: courses(), selectedSections: []);
    final service = _Service();
    final dirty = <bool>[];
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(timetable: tt, timetableService: service, onUnsavedChangesChanged: dirty.add),
    ));
    final editor = tester.state<HomeScreenState>(find.byType(HomeScreen));
    return (editor: editor, tt: tt, service: service, dirty: dirty);
  }

  List<String> on(Timetable tt) => [for (final s in tt.selectedSections) '${s.courseCode} ${s.sectionId}'];

  group('pressing a clash', () {
    // On Friday afternoon, away from what a week opens on. A phone opens on
    // today, so on a Friday the clash is on Thursday.
    Timetable clashing({ExamSchedule? sameExam}) {
      final day = DateTime.now().weekday == DateTime.friday ? DayOfWeek.Th : DayOfWeek.F;
      final offered = [
        makeCourse(courseCode: 'A F111', midSemExam: sameExam, sections: [
          makeSection(days: [DayOfWeek.M], hours: [1]),
        ]),
        makeCourse(courseCode: 'B F111', midSemExam: sameExam, sections: [
          makeSection(days: sameExam == null ? [day] : [DayOfWeek.W], hours: [9]),
        ]),
        makeCourse(courseCode: 'C F111', sections: [
          makeSection(days: sameExam == null ? [day] : [DayOfWeek.T], hours: [9]),
        ]),
      ];
      final picks = [
        for (final c in offered)
          makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
      ];
      return makeTimetable(
        courses: offered,
        selectedSections: picks,
      ).copyWith(clashWarnings: ClashDetector.detectClashes(picks, offered));
    }

    Future<void> show(WidgetTester tester, Timetable tt, Size size) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: HomeScreen(timetable: tt, timetableService: _Service()),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('This timetable has 1'));
      await tester.pumpAndSettle();
    }

    Finder tile(String code) => find.bySemanticsLabel(RegExp('$code L1, .*'));

    for (final (name, size) in [
      ('a phone turns to its day', const Size(390, 780)),
      ('a phone on its side', const Size(740, 360)),
      // Any taller and the whole week is already on screen.
      ('a very short window scrolls to it', const Size(1280, 480)),
    ]) {
      testWidgets(name, (tester) async {
        await show(tester, clashing(), size);
        expect(tile('B F111').hitTestable(), findsNothing);
        await tester.tap(find.textContaining('B F111 L1 and C F111 L1 clash'));
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(tile('B F111').hitTestable(), findsOneWidget);
        expect(tile('C F111').hitTestable(), findsOneWidget);
        await tester.pump(const Duration(seconds: 3));
      });
    }

    testWidgets('an exam clash opens the exams', (tester) async {
      await show(tester, clashing(sameExam: exam), const Size(390, 780));
      await tester.tap(find.textContaining('Midsem clash on'));
      await tester.pumpAndSettle();
      expect(find.text('Midsems'), findsOneWidget);
      expect(find.text('Same time'), findsOneWidget);
    });
  });

  testWidgets('sharing saves first, and stops if that fails', (tester) async {
    final auth = _Auth();
    final user = _User();
    when(() => user.uid).thenReturn('u');
    when(() => user.email).thenReturn('x@hyderabad.bits-pilani.ac.in');
    when(() => auth.currentUser).thenReturn(user);
    AuthService().authForTest = auth;
    final (:editor, :tt, :service, dirty: _) = await open(tester);
    editor.addSection('A F111', 'L1');
    await tester.pumpAndSettle();
    for (final works in [false, true]) {
      await tester.tap(find.byKey(TutorialKeys.shareButton));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Full timetable'));
      await tester.pumpAndSettle();
      final before = service.saved.length;
      await tester.tap(find.text('Share full week'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(service.saved.length, before + 1);
      expect(service.saved.last.shareId, isNull, reason: 'the edits go first, then the link');
      works ? service.finish(TimetableSaveOutcome.synced) : service.fail();
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      if (!works) {
        Navigator.of(editor.context).pop(); // the message about the failed save
        await tester.pumpAndSettle();
      }
    }
    expect(service.saved.last.shareId, isNotNull);
    expect(service.saved.length, 3, reason: 'a save that failed made no link');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1));
    ConnectionWatch.resetForTest(); // no server here, so it keeps asking
  });

  group('keys', () {
    final tile = find.descendant(of: find.byType(TimetableGrid), matching: find.text('A F111'));

    // One class each on Monday, Tuesday and Friday.
    Future<({HomeScreenState editor, Timetable tt})> week(WidgetTester tester) async {
      final offered = [
        courses().first,
        makeCourse(courseCode: 'D F111', sections: [makeSection(days: [DayOfWeek.T], hours: [4])]),
        makeCourse(courseCode: 'E F111', sections: [makeSection(days: [DayOfWeek.F], hours: [6])]),
      ];
      final tt = makeTimetable(courses: offered, selectedSections: [
        for (final c in offered) makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
      ]);
      // Small enough that opening the details makes the week scroll sideways.
      tester.view.physicalSize = const Size(1100, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt, timetableService: _Service())));
      await tester.pumpAndSettle();
      return (editor: tester.state<HomeScreenState>(find.byType(HomeScreen)), tt: tt);
    }

    Future<void> press(WidgetTester tester, LogicalKeyboardKey key, [int times = 1]) async {
      for (var i = 0; i < times; i++) {
        await tester.sendKeyEvent(key);
        await tester.pumpAndSettle();
      }
    }

    /// Onto Monday, whatever day the test runs on.
    Future<void> monday(WidgetTester tester) => press(tester, LogicalKeyboardKey.arrowLeft, 6);

    testWidgets('arrows walk the week, and act on the class they reach', (tester) async {
      final (:editor, :tt) = await week(tester);
      double ring(String code) => ((tester.widget<AnimatedContainer>(find.ancestor(
              of: find.descendant(of: find.byType(TimetableGrid), matching: find.text(code)),
              matching: find.byType(AnimatedContainer)).first).decoration! as BoxDecoration)
          .border! as Border).top.width;
      await monday(tester);
      expect(ring('A F111'), greaterThan(2));
      expect(ring('D F111'), 1);
      await press(tester, LogicalKeyboardKey.enter);
      expect(find.byTooltip('Close details'), findsOneWidget);
      expect(find.text('Other sections'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.text('Other sections').hitTestable(), findsNothing);

      await press(tester, LogicalKeyboardKey.keyO);
      expect(find.textContaining('Other sections of A F111'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.textContaining('Other sections of A F111'), findsNothing);

      final before = on(tt);
      await press(tester, LogicalKeyboardKey.arrowRight);
      await press(tester, LogicalKeyboardKey.delete);
      expect(on(tt), hasLength(before.length - 1));
      expect(on(tt), contains('A F111 L1'), reason: 'the arrow had moved off Monday');
      await press(tester, LogicalKeyboardKey.delete);
      expect(on(tt), hasLength(before.length - 2), reason: 'the next class was ready');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await press(tester, LogicalKeyboardKey.keyZ, 2);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      expect(on(tt).toSet(), before.toSet());
      await tester.pump(const Duration(seconds: 10));
      expect(editor.mounted, isTrue);
    });

    testWidgets('a class keeps its screen reader element when its details open', (tester) async {
      final handle = tester.ensureSemantics();
      await week(tester);
      await monday(tester);
      final label = find.bySemanticsLabel(RegExp('^A F111 L1, '));
      // It, and everything beside it on the week.
      List<List<int>> path() {
        final ids = <List<int>>[];
        var node = tester.getSemantics(label);
        for (var i = 0; i < 3; i++) {
          node = node.parent!;
          final beside = <int>[];
          node.visitChildren((n) {
            beside.add(n.id);
            return true;
          });
          ids.add(beside);
        }
        return ids;
      }

      final before = path();
      await press(tester, LogicalKeyboardKey.enter);
      final after = path();
      for (var i = 0; i < before.length; i++) {
        expect(after[i], containsAll(before[i]), reason: 'Chrome drops the focus when an element is replaced');
      }
      handle.dispose();
    });

    testWidgets('a click, then Delete', (tester) async {
      final (editor: _, :tt) = await week(tester);
      await tester.tap(tile, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close details'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.delete);
      expect(on(tt), isNot(contains('A F111 L1')));
      expect(find.text('Other sections').hitTestable(), findsNothing, reason: 'its details went too');
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('typing is only ever typing', (tester) async {
      final (editor: _, :tt) = await week(tester);
      final before = on(tt);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      await tester.pumpAndSettle();
      final typing = FocusManager.instance.primaryFocus!.context!
          .findAncestorWidgetOfExactType<EditableText>();
      expect(typing, isNotNull, reason: 'the search box has the keys now');
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      for (final key in [LogicalKeyboardKey.delete, LogicalKeyboardKey.backspace, LogicalKeyboardKey.keyO, LogicalKeyboardKey.digit1]) {
        await press(tester, key);
      }
      expect(find.text('Keyboard shortcuts'), findsNothing);
      expect(find.byType(TimetableGrid), findsOneWidget);
      expect(on(tt), before);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('numbers change the view, and ? lists the keys', (tester) async {
      await week(tester);
      final settings = UserSettingsService();
      await tester.runAsync(settings.initializeSettings);
      await press(tester, LogicalKeyboardKey.digit3);
      expect(find.byType(TimetableAgenda), findsOneWidget);
      await press(tester, LogicalKeyboardKey.digit2);
      expect(find.byType(TimetableGrid), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      await tester.pumpAndSettle();
      expect(find.text('Keyboard shortcuts'), findsOneWidget);
      expect(find.text('Agenda view'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.text('Keyboard shortcuts'), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('right-click offers what can be done with a class', (tester) async {
      final (editor: _, :tt) = await week(tester);
      Future<void> menu() async {
        await tester.tap(tile, buttons: kSecondaryButton, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        expect(find.text('Course page'), findsOneWidget);
      }

      await menu();
      await tester.tap(find.text('Other sections'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Other sections of A F111'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      await menu();
      await tester.tap(find.text('Details'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Close details'), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      await menu();
      await tester.tap(find.text('Remove section').last);
      await tester.pumpAndSettle();
      expect(on(tt), isNot(contains('A F111 L1')));
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('a class is unselected by pressing it again, or closing its details', (tester) async {
      await week(tester);
      double ring() => ((tester.widget<AnimatedContainer>(find.ancestor(of: tile, matching: find.byType(AnimatedContainer)).first)
          .decoration! as BoxDecoration).border! as Border).top.width;
      Future<void> click(Finder what) async {
        await tester.tap(what, kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
      }

      final plain = ring();
      await click(tile);
      expect(ring(), greaterThan(plain));
      await click(tile);
      expect(ring(), plain);
      expect(find.byTooltip('Close details').hitTestable(), findsNothing);

      await click(tile);
      await click(find.byTooltip('Close details'));
      expect(ring(), plain);
    });

    testWidgets('open details follow a class to its new section', (tester) async {
      final (editor: _, :tt) = await week(tester);
      await tester.tap(tile, kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('L2  ·  '));
      await tester.pumpAndSettle();
      expect(on(tt), contains('A F111 L2'));
      expect(find.byTooltip('Close details'), findsOneWidget);
      expect(find.textContaining('L1  ·  M '), findsOneWidget, reason: 'the other section is now L1');
      await tester.pump(const Duration(seconds: 10));
    });
  });

  group('on a phone', () {
    Future<Timetable> phone(WidgetTester tester, {List<String> picks = const ['A F111']}) async {
      final offered = courses();
      final tt = makeTimetable(courses: offered, selectedSections: [
        for (final c in offered)
          if (picks.contains(c.courseCode))
            makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
      ]);
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt, timetableService: _Service())));
      await tester.pumpAndSettle();
      await tester.tap(dayTab(DayOfWeek.M));
      await tester.pumpAndSettle();
      return tt;
    }

    testWidgets('a class lists its other sections, and switches to one at once', (tester) async {
      final tt = await phone(tester);
      await tester.tap(find.bySemanticsLabel(RegExp('A F111 L1, ')));
      await tester.pumpAndSettle();
      expect(find.text('Other sections'), findsOneWidget);
      expect(find.textContaining('Fits'), findsOneWidget);
      await tester.tap(find.textContaining('L2  ·  '));
      await tester.pumpAndSettle();
      expect(on(tt), ['A F111 L2'], reason: 'at once: nothing else has to move');
      tester.state<HomeScreenState>(find.byType(HomeScreen)).undo();
      await tester.pumpAndSettle();
      expect(on(tt), ['A F111 L1']);
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets('a section that clashes says with what', (tester) async {
      final offered = courses();
      final tt = makeTimetable(courses: offered, selectedSections: [
        makeSelectedSection(courseCode: 'A F111', sectionId: 'L2', section: offered[0].sections[1]),
        makeSelectedSection(courseCode: 'B F111', section: offered[1].sections.first),
      ]);
      tester.view.physicalSize = const Size(390, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt, timetableService: _Service())));
      await tester.pumpAndSettle();
      await tester.tap(dayTab(DayOfWeek.M));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp('A F111 L2, ')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Clashes with B F111'), findsOneWidget);
    });

    testWidgets('free time opens what fits, in a gap, after class and on an empty day', (tester) async {
      await phone(tester);
      await tester.tap(find.text('Free after 9AM'));
      await tester.pumpAndSettle();
      expect(find.text('Monday'), findsOneWidget);
      expect(find.byTooltip('Prefer this hour free'), findsOneWidget);
      await tester.tap(find.byTooltip('Close').last);
      await tester.pumpAndSettle();
      await tester.tap(dayTab(DayOfWeek.S));
      await tester.pumpAndSettle();
      expect(find.text('No classes on Saturday'), findsOneWidget);
      await tester.tap(find.text('10AM'));
      await tester.pumpAndSettle();
      expect(find.text('Saturday'), findsOneWidget);
      expect(find.byTooltip('Prefer this hour free'), findsOneWidget);
    });

    testWidgets('removing a class says so, and Undo brings it back', (tester) async {
      final tt = await phone(tester);
      toasts.clear();
      await tester.tap(find.byTooltip('Remove A F111 L1'));
      await tester.pumpAndSettle();
      expect(on(tt), isEmpty);
      expect(toasts.last.message, 'Removed A F111 L1');
      toasts.last.action!();
      await tester.pumpAndSettle();
      expect(on(tt), ['A F111 L1']);

      // Undo in an old message must not take back something newer.
      await tester.tap(find.byTooltip('Remove A F111 L1'));
      await tester.pumpAndSettle();
      final old = toasts.last.action!;
      final editor = tester.state<HomeScreenState>(find.byType(HomeScreen));
      editor.addSection('B F111', 'L1');
      await tester.pumpAndSettle();
      old();
      await tester.pumpAndSettle();
      expect(on(tt), ['B F111 L1']);
    });

    testWidgets('day, week and agenda are in words, and one menu has the rest', (tester) async {
      await phone(tester);
      for (final view in ['Week', 'Agenda', 'Day']) {
        expect(find.text(view).hitTestable(), findsOneWidget);
      }
      expect(find.byIcon(Icons.more_horiz_rounded), findsOneWidget);
      await tester.tap(find.byTooltip('Editor menu'));
      await tester.pumpAndSettle();
      expect(find.text('0 overrides active'), findsOneWidget);
      await tester.tap(find.text('Rules'));
      await tester.pumpAndSettle();
      for (final entry in [
        'Add compulsory courses', 'Timetable stats', 'Week preferences', 'Versions & changes',
        'Share timetable', 'Export image', 'Export calendar', 'Export .tt file', 'Import .tt file',
        'Units', 'Credit hours', 'Allow section clashes', 'Allow exam clashes',
        'Allow going over the unit limit', 'About this editor', 'Clear timetable',
      ]) {
        expect(find.text(entry), findsOneWidget, reason: entry);
      }
      final editor = tester.state<HomeScreenState>(find.byType(HomeScreen));
      expect(editor.allowSectionClash, isFalse);
      await tester.ensureVisible(find.text('Allow section clashes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow section clashes'));
      await tester.pumpAndSettle();
      expect(editor.allowSectionClash, isTrue);
      await tester.ensureVisible(find.text('Timetable stats'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Timetable stats'));
      await tester.pumpAndSettle();
      expect(find.textContaining('in class'), findsOneWidget);
    });
  });

  testWidgets('a phone on its side shows four classes at once', (tester) async {
    final offered = [
      for (final (i, code) in ['A F111', 'B F111', 'C F111', 'D F111'].indexed)
        makeCourse(courseCode: code, sections: [
          makeSection(days: DayOfWeek.values, hours: [2 + i]),
        ]),
    ];
    final tt = makeTimetable(courses: offered, selectedSections: [
      for (final c in offered)
        makeSelectedSection(courseCode: c.courseCode, section: c.sections.first),
    ]);
    tester.view.physicalSize = const Size(780, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: HomeScreen(timetable: tt, timetableService: _Service()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final dock = tester.getTopLeft(find.text('Courses')).dy;
    final whole = [
      for (final c in offered)
        if (tester.getRect(find.bySemanticsLabel(RegExp('${c.courseCode} L1, '))) case final r
            when r.top > 0 && r.bottom < dock)
          c.courseCode,
    ];
    expect(whole, ['A F111', 'B F111', 'C F111', 'D F111']);
    // Everything that was there still is.
    for (final (day, n) in [('Mon', 1), ('Fri', 5), ('Sat', 6)]) {
      expect(find.text(DateTime.now().weekday == n ? 'Today' : day), findsOneWidget);
    }
    expect(find.text('Register').hitTestable(), findsOneWidget);
    expect(find.byTooltip('Undo').hitTestable(), findsOneWidget);
  });

  testWidgets('DBMS P1 full previews the same three repairs as MCP and undoes both moves together', (tester) async {
    final docs = jsonDecode(File('workers/tabulr-mcp/test/fixtures/hyderabad-mini.json').readAsStringSync())['courses'] as Map;
    const picks = {'CS F212': ['L1', 'P1'], 'CS F213': ['L1', 'P3'], 'CS F214': ['L1', 'T2']};
    final offered = [for (final key in picks.keys) Course.fromJson(docs[key], courseCode: key)];
    final tt = makeTimetable(courses: offered, selectedSections: [
      for (final c in offered)
        for (final id in picks[c.courseCode]!)
          makeSelectedSection(courseCode: c.courseCode, sectionId: id, section: c.sections.firstWhere((s) => s.sectionId == id)),
    ]);
    final original = on(tt);
    expect(TimetableRepairService.planSectionRepair(
      currentSections: tt.selectedSections,
      availableCourses: offered,
      courseCode: 'CS F212',
      unavailableSectionIds: {'P1'},
      preferences: const TimetableRepairPreferences(lockedCourseCodes: {'CS F213'}),
    ), isEmpty);
    tester.view.physicalSize = const Size(1440, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    CoursesMasterService().seedForTest([]);
    await tester.pumpWidget(MaterialApp(home: HomeScreen(timetable: tt, timetableService: _Service())));
    final editor = tester.state<HomeScreenState>(find.byType(HomeScreen));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    await tester.enterText(find.descendant(of: find.byType(CommandPalette), matching: find.byType(TextField)), 'dbms p1 full');
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(QuickReplaceView), findsOneWidget);
    for (final id in ['P1', 'P2', 'P5']) {
      expect(find.textContaining('Also moves CS F213 P3 to $id'), findsOneWidget);
    }
    expect(on(tt), original);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(CommandPalette), findsOneWidget);
    expect(find.text('dbms p1 full'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(on(tt), original);
    await tester.tap(find.text('What should stay the same?'));
    await tester.pumpAndSettle();
    final lock = find.widgetWithText(FilterChip, 'CS F213');
    await tester.tap(lock);
    await tester.pumpAndSettle();
    expect(find.text('Use this week'), findsNothing);
    await tester.tap(find.text('Unlock CS F213 and review'));
    await tester.pumpAndSettle();
    expect(on(tt), original);
    await tester.tap(find.text('Before'));
    await tester.pumpAndSettle();
    expect(find.text('Use this week'), findsNothing);
    await tester.tap(find.text('After'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use this week'));
    await tester.pumpAndSettle();
    expect(on(tt), containsAll(['CS F212 P2', 'CS F213 P1']));
    editor.undo();
    expect(on(tt), original);
    await tester.pump();
  });

  for (final size in const [Size(1440, 900), Size(1280, 600), Size(1100, 500), Size(390, 844), Size(844, 390), Size(360, 380)]) {
    testWidgets('the course filters open without overflowing at $size', (tester) async {
      final e = await open(tester);
      // Offered both ways, so the units / credit hours notice takes its space too.
      e.tt.availableCourses.add(makeCourse(courseCode: 'H F111', totalCreditHours: 90));
      tester.view.physicalSize = size;
      (e.editor.context as Element).markNeedsBuild();
      await tester.pumpAndSettle();
      if (find.byType(SearchFilterWidget).evaluate().isEmpty) {
        await tester.tap(find.text('Courses').last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.textContaining('My Plan'));
      await tester.tap(find.textContaining('My Plan'));
      await tester.pumpAndSettle();
      final toggle = find.descendant(of: find.byType(SearchFilterWidget), matching: find.textContaining('ilters')).first;
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final done = find.textContaining(RegExp(r'^Show \d+ courses?$'));
      expect(done.hitTestable(), findsOneWidget, reason: 'the way back is always in view');
      expect(tester.getSize(find.byType(SingleChildScrollView).last).height, greaterThan(60));
      await tester.tap(done);
      await tester.pumpAndSettle();
      expect(tester.widget<CourseListWidget>(find.byType(CourseListWidget).hitTestable()).showOnlySelected, isFalse,
          reason: 'the courses found, not My Plan');
    });
  }

  testWidgets('a search or a filter does not draw the week again', (tester) async {
    await open(tester);
    await tester.pump(const Duration(seconds: 12)); // its own loads have ended
    await tester.pumpAndSettle();
    final week = tester.widget(find.byType(TimetableGrid));
    await tester.tap(find.text('Filters'));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byType(TimetableGrid)), same(week), reason: 'opening them');
    final list = tester.widget(find.byType(CourseListWidget, skipOffstage: false));
    await tester.tap(find.text('No 8 AM'));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byType(TimetableGrid)), same(week), reason: 'a filter');
    expect(tester.widget(find.byType(CourseListWidget, skipOffstage: false)), same(list), reason: 'it is covered');
    await tester.tap(find.textContaining(RegExp(r'^(Show \d+ courses?|No courses match)$')));
    await tester.pumpAndSettle();
    expect(tester.widget(find.byType(TimetableGrid)), same(week));
  });

  testWidgets('Fits my week follows the week as it changes', (tester) async {
    final e = await open(tester);
    List<String> shown() => [for (final c in e.editor.coursesInBasis) c.courseCode];
    final all = shown();
    e.editor.onSearchChanged('', const CourseFilters(fitsWeek: true));
    await tester.pump();
    expect(shown(), all, reason: 'an empty week has room for everything');
    e.editor.addSection('A F111', 'L1');
    await tester.pump();
    expect(shown(), contains('A F111'), reason: 'what is on it stays listed');
    expect(shown().length, lessThan(all.length));
    e.editor.undo();
    await tester.pump();
    expect(shown(), all);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('adding, switching and removing a section, undone and redone in single steps', (tester) async {
    final e = await open(tester);
    var changes = 0;
    e.editor.selectionLink!.revision.addListener(() => changes++);

    e.editor.addSection('A F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(e.dirty, [true]);

    e.editor.addSection('A F111', 'L2');
    expect(on(e.tt), ['A F111 L2']);
    expect(e.editor.undoRedoService.undoDescription, 'Switch A F111 L1 to L2');

    e.editor.undo();
    expect(on(e.tt), ['A F111 L1']);
    e.editor.redo();
    expect(on(e.tt), ['A F111 L2']);

    e.editor.removeSection('A F111', 'L2');
    expect(on(e.tt), isEmpty);
    e.editor.undo();
    expect(on(e.tt), ['A F111 L2']);
    expect(changes, 6);
    await tester.pump();
  });

  testWidgets('an earlier alphabetical course cannot take a colour already on the grid', (tester) async {
    final e = await open(tester);
    e.tt.availableCourses.addAll([
      makeCourse(courseCode: 'PHY F110'),
      makeCourse(courseCode: 'BIO F111', sections: [makeSection(hours: [3])]),
    ]);
    e.editor.addSection('PHY F110', 'L1');
    await tester.pumpAndSettle();
    final original = e.tt.selectedSections.single.swatch;
    expect(original, isNotNull);
    e.editor.addSection('BIO F111', 'L1');
    await tester.pumpAndSettle();
    expect(e.tt.selectedSections.first.swatch, original);
    expect(e.tt.selectedSections.last.swatch!.slot, isNot(original!.slot));
    expect(e.tt.selectedSections, hasLength(2));
  });

  testWidgets('a refused switch keeps the clash warnings already there', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L2');
    e.editor.addSection('C F111', 'L1');
    toasts.last.action!(); // Override
    e.editor.addSection('B F111', 'L1');
    expect(e.tt.clashWarnings, hasLength(1));
    final before = on(e.tt);
    e.editor.addSection('A F111', 'L1'); // meets B F111
    expect(on(e.tt), before);
    expect(e.tt.clashWarnings, hasLength(1));
  });

  testWidgets('exam clashes are found once a late course list arrives', (tester) async {
    final e = await open(tester);
    final listed = courses();
    e.tt.availableCourses.clear();
    e.tt.selectedSections.addAll([
      makeSelectedSection(courseCode: 'A F111', section: listed.first.sections.first),
      makeSelectedSection(courseCode: 'C F111', section: listed[2].sections.first),
    ]);
    expect(e.editor.editor.allowExamClash, isFalse);
    e.editor.editor.addCourses(listed);
    expect(e.editor.editor.allowExamClash, isTrue);
  });

  testWidgets('a class clash is refused, and leaves nothing to undo', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('B F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.single.type, ToastType.error);
    expect(toasts.single.action, isNull);
    e.editor.undo();
    expect(on(e.tt), isEmpty);
    expect(e.editor.undoRedoService.canUndo, isFalse);

    // Allowed once the student says so, with a warning.
    e.editor.redo();
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, true), isTrue);
    e.editor.addSection('B F111', 'L1');
    expect(on(e.tt), ['A F111 L1', 'B F111 L1']);
    expect(toasts.last.type, ToastType.warning);
    // It can't be switched off with the clash still there.
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, false), isFalse);
    expect(e.editor.allowSectionClash, isTrue);
    e.editor.removeSection('B F111', 'L1');
    expect(e.editor.setBypassAllowed(TimetableBypass.sectionClash, false), isTrue);
    expect(e.editor.allowSectionClash, isFalse);
    await tester.pump();
  });

  testWidgets('an exam clash offers an override', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('C F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    toasts.single.action!();
    expect(on(e.tt), ['A F111 L1', 'C F111 L1']);
    expect(e.editor.undoRedoService.undoDescription, 'Add C F111 L1 (exam clash overridden)');
    expect(e.editor.allowExamClash, isTrue);
    await tester.pump();
  });

  testWidgets('a refused switch puts the old section back', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L2');
    e.editor.addSection('B F111', 'L1');
    e.editor.addSection('A F111', 'L1');
    expect(on(e.tt), unorderedEquals(['A F111 L2', 'B F111 L1']));
    await tester.pump();
  });

  testWidgets('the credit limit holds for adding and for swapping', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('BIG F111', 'L1');
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.single.message, contains('exceed the 25 units limit'));

    final big = makeSelectedSection(courseCode: 'BIG F111', section: courses().last.sections.single);
    expect(e.editor.sectionShuffle([...e.tt.selectedSections, big]), isFalse);
    expect(e.editor.sectionShuffle([big]), isTrue);
    expect(on(e.tt), ['BIG F111 L1']);
    e.editor.undo();
    expect(on(e.tt), ['A F111 L1']);

    e.editor.setBypassAllowed(TimetableBypass.creditLimit, true);
    e.editor.addSection('BIG F111', 'L1');
    expect(on(e.tt), ['A F111 L1', 'BIG F111 L1']);
    await tester.pump();
  });

  testWidgets('clearing can be undone from its message', (tester) async {
    final e = await open(tester);
    VoidCallback? undo;
    ToastService.presenter = ({required message, required type, actionLabel, onAction, onNever}) => undo = onAction;
    addTearDown(() => ToastService.presenter = null);
    e.editor.addSection('A F111', 'L1');
    e.editor.clearTimetable();
    expect(on(e.tt), isEmpty);
    undo!();
    expect(on(e.tt), ['A F111 L1']);
    await tester.pump();
  });

  for (final (name, size, register, change) in [
    ('phone', const Size(390, 844), 'Register', 'Build'),
    ('tablet', const Size(820, 1180), 'Register', 'Build'),
    ('small laptop', const Size(1280, 800), 'Registration', 'Add / Replace'),
    ('wide screen', const Size(1920, 1080), 'Registration', 'Add / Replace'),
  ]) {
    testWidgets('every timetable action is still within reach on a $name', (tester) async {
      final e = await open(tester);
      tester.view.physicalSize = size;
      e.editor.addSection('A F111', 'L1');
      await tester.pumpAndSettle();

      expect(find.text(register), findsOneWidget);
      expect(find.text(change), findsOneWidget);
      await tester.tap(find.byTooltip('Editor menu'));
      await tester.pumpAndSettle();
      expect(find.text('Week preferences'), findsOneWidget);
      expect(find.text('Versions & changes'), findsOneWidget);
      // Clear is out in the open on a computer, and by the courses on a phone.
      final desktop = size.width >= 1200;
      if (desktop) {
        expect(find.text('Clear timetable'), findsNothing);
        await tester.tapAt(const Offset(2, 400));
        await tester.pumpAndSettle();
        if (find.text('Clear').evaluate().isEmpty) {
          await tester.tap(find.byTooltip('Timetable actions'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Clear timetable'));
        } else {
          await tester.ensureVisible(find.text('Clear')); // the test font is wide
          await tester.tap(find.text('Clear'));
        }
      } else {
        await tester.ensureVisible(find.text('Clear timetable'));
        await tester.tap(find.text('Clear timetable'));
      }
      await tester.pumpAndSettle();
      expect(on(e.tt), isEmpty);
      expect(find.text('Clear'), findsNothing, reason: 'nothing left to clear');
    });
  }

  testWidgets('an hour kept free warns in the course browser, and the course can still be added', (tester) async {
    final e = await open(tester);
    await tester.pumpAndSettle();
    const warning = 'Every lecture section clashes with your week preferences. You can still add it.';
    expect(find.text(warning), findsNothing);

    final picker = e.editor.weekTools.currentState!.slot(DayOfWeek.T, 4);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Prefer this hour free'));
    await tester.pumpAndSettle();
    await picker;
    expect(find.text(warning), findsOneWidget, reason: 'only C F111 meets then');
    expect(find.text("Can't take"), findsNothing);

    await tester.tap(find.text('C F111'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Clashes with your week preferences (T '), findsOneWidget);
    final add = find.widgetWithText(TextButton, 'Add');
    await tester.ensureVisible(add);
    await tester.pumpAndSettle();
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(on(e.tt), ['C F111 L1']);
    expect(find.text(warning), findsNothing, reason: 'the choice is made');
  });

  testWidgets('the title speaks up only when a save went wrong', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    await tester.pump();
    expect(find.textContaining('Unsaved'), findsNothing);
    final save = e.editor.saveTimetable();
    e.service.finish(TimetableSaveOutcome.savedLocallyAfterCloudFailure);
    await save;
    await tester.pump();
    expect(find.text('Sync pending'), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a save clears the unsaved mark, unless something changed meanwhile', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final first = e.editor.saveTimetable();
    expect(e.editor.isSaving, isTrue);
    expect(await e.editor.saveTimetable(), isFalse, reason: 'one save at a time');
    e.service.finish(TimetableSaveOutcome.synced);
    expect(await first, isTrue);
    expect(e.editor.hasUnsavedChanges, isFalse);
    expect(e.dirty.last, isFalse);

    e.editor.removeSection('A F111', 'L1');
    final second = e.editor.saveTimetable();
    e.editor.undo();
    e.service.finish(TimetableSaveOutcome.synced);
    expect(await second, isFalse);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(e.dirty.last, isTrue);
    expect(e.editor.isSaving, isFalse);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a save that only reached this device stays unsaved, and says so', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final save = e.editor.saveTimetable();
    e.service.finish(TimetableSaveOutcome.savedLocallyAfterCloudFailure);
    expect(await save, isTrue, reason: 'the work is kept, so leaving is safe');
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(toasts.last.message, contains('Saved on this device'));
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a clash override pressed after leaving does nothing', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    e.editor.addSection('C F111', 'L1');
    await tester.pumpWidget(const SizedBox());
    toasts.single.action!();
    expect(on(e.tt), ['A F111 L1']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('compulsory courses report what did not fit', (tester) async {
    final e = await open(tester);
    SelectedSection pick(String code) => makeSelectedSection(courseCode: code);
    e.editor.editor.addCompulsory([pick('A F111'), pick('B F111')]);
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.last.type, ToastType.warning);
    expect(toasts.last.message, startsWith("Added 1 compulsory course. Couldn't add B F111: "));
    e.editor.undo();
    expect(on(e.tt), isEmpty);

    // Nothing added leaves nothing to undo.
    e.editor.addSection('B F111', 'L1');
    e.editor.editor.addCompulsory([pick('A F111'), pick('B F111')]);
    expect(on(e.tt), ['B F111 L1']);
    expect(e.editor.undoRedoService.undoDescription, 'Add B F111 L1');
    await tester.pump();
  });

  testWidgets('compulsory courses counted in hours set an empty timetable to hours', (tester) async {
    final e = await open(tester);
    e.tt.availableCourses.add(Course(
      courseCode: 'H F111', courseTitle: 'H', lectureCredits: 0, practicalCredits: 0, totalCredits: 0,
      sections: [makeSection(days: [DayOfWeek.S])],
      variants: const [CourseVariant(comCode: 7, credits: 0, creditHours: 12)],
    ));
    final hours = [makeSelectedSection(courseCode: 'H F111')];
    e.editor.editor.addCompulsory(hours);
    expect((e.editor.creditBasis, e.tt.selectedSections.single.comCode), (CreditBasis.hours, 7));
    e.editor.undo();
    expect(e.editor.creditBasis, CreditBasis.units);

    e.editor.addSection('A F111', 'L1');
    e.editor.editor.addCompulsory(hours);
    expect(on(e.tt), ['A F111 L1']);
    expect(toasts.last.message, contains('H F111 is not offered in units'));
    await tester.pump();
  });

  testWidgets('a generated timetable keeps projects, and one toast says how it was saved', (tester) async {
    final e = await open(tester);
    final db = FakeFirebaseFirestore();
    CourseDataService().firestoreForTest = db;
    addTearDown(() => CourseDataService().firestoreForTest = null);
    e.tt.availableCourses.add(makeCourse(courseCode: 'P F266', sections: const []));
    e.editor.addSection('P F266', Section.unlistedId);
    e.editor.addSection('B F111', 'L1');

    Future<void> apply(TimetableSaveOutcome outcome) async {
      toasts.clear();
      final done = e.editor.openGenerator();
      await tester.pump();
      tester.state<NavigatorState>(find.byType(Navigator).first).pop(GeneratorSelection(
        sections: [makeSelectedSection(courseCode: 'A F111')],
        mode: GeneratorApplyMode.applyToCurrent,
        suggestedName: '',
      ));
      await tester.pump(const Duration(seconds: 1));
      e.service.finish(outcome);
      await done;
    }

    await apply(TimetableSaveOutcome.savedLocallyAfterCloudFailure);
    expect(on(e.tt), ['A F111 L1', 'P F266 NA']);
    expect(toasts.single.message, contains('will sync'));
    await apply(TimetableSaveOutcome.synced);
    expect(toasts.single.message, 'Timetable applied');
    await tester.pumpAndSettle(const Duration(seconds: 5));
    // The generator was closed while it still waited for course names.
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('Ctrl+Z in a text box is left to the text box', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    await tester.pumpAndSettle();
    Future<void> undoKeys() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pump();
    }

    await tester.enterText(find.byType(TextField).first, 'biology');
    await undoKeys();
    expect(on(e.tt), ['A F111 L1']);
    Focus.of(tester.element(find.byType(Scaffold).first)).requestFocus();
    await tester.pump();
    await undoKeys();
    expect(on(e.tt), isEmpty);
  });

  testWidgets('a failed save keeps the changes and can be tried again', (tester) async {
    final e = await open(tester);
    e.editor.addSection('A F111', 'L1');
    final save = e.editor.saveTimetable();
    e.service.fail();
    expect(await save, isFalse);
    expect(e.editor.isSaving, isFalse);
    expect(e.editor.hasUnsavedChanges, isTrue);
    expect(on(e.tt), ['A F111 L1']);
    await tester.pumpAndSettle();
  });
}

/// The real rules for adding and removing, with a save the test finishes.
class _Service extends Mock implements TimetableService {
  Completer<TimetableSaveOutcome>? _save;
  final saved = <Timetable>[];

  void finish(TimetableSaveOutcome outcome) => _save!.complete(outcome);
  void fail() => _save!.completeError(StateError('disk full'));

  @override
  Future<TimetableSaveOutcome> saveTimetable(Timetable timetable) {
    saved.add(timetable);
    return (_save = Completer()).future;
  }

  @override
  AddSectionCheck addSectionWithoutSaving(
    String courseCode,
    String sectionId,
    Timetable timetable, {
    bool allowExamClash = false,
    bool allowSectionClash = false,
  }) => TimetableService().addSectionWithoutSaving(
    courseCode,
    sectionId,
    timetable,
    allowExamClash: allowExamClash,
    allowSectionClash: allowSectionClash,
  );

  @override
  void removeSectionWithoutSaving(String courseCode, String sectionId, Timetable timetable) =>
      TimetableService().removeSectionWithoutSaving(courseCode, sectionId, timetable);

  @override
  List<TimetableSlot> generateTimetableSlots(List<SelectedSection> selected, List<Course> courses, {Campus? campus}) =>
      TimetableService().generateTimetableSlots(selected, courses);

  @override
  List<String> getIncompleteSelectionWarnings(List<SelectedSection> selected, List<Course> courses) =>
      TimetableService().getIncompleteSelectionWarnings(selected, courses);
}

class _Auth extends Mock implements FirebaseAuth {}
class _User extends Mock implements User {}

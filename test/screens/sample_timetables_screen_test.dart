import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/constants/app_constants.dart';
import 'package:timetable_maker/models/campus.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/screens/sample_timetables_screen.dart';
import 'package:timetable_maker/services/core/sample_timetable_service.dart';
import 'package:timetable_maker/services/core/timetable_generator.dart';
import 'package:timetable_maker/services/core/timetable_ranker.dart';
import 'package:timetable_maker/services/data/auth_service.dart';
import 'package:timetable_maker/widgets/auto_load_cdc_dialog.dart';

import '../helpers/test_data.dart';

void main() {
  test('offers the half of the year the timetable covers', () {
    const packages = [
      {'1-1': ['A F111', 'A F112'], '1-2': ['B F111', 'B F112|C F112'], '3-2': ['B F311'], '4-2': <String>[]},
      {'1-1': ['A F113'], '1-2': ['B F113']},
    ];
    List<String> on(Set<String> offered) =>
        SampleTimetableService.runningSemesters(packages, offered);
    // One course repeated from the other half doesn't tip it.
    expect(on({'B F111', 'C F112', 'B F311', 'A F113'}), ['1-2', '3-2']);
    expect(on({'A F111', 'A F112', 'B F113'}), ['1-1']);
    expect(on({}), SemesterConstants.yearsOneToFour);
  });

  test('term breaks a tie but campus offerings take priority at rollover', () {
    const packages = [
      {'1-1': ['CS F111'], '1-2': ['CS F112']},
    ];
    expect(SampleTimetableService.runningSemesters(packages, {}, term: '2026-2027_sem1'),
        ['1-1', '2-1', '3-1', '4-1']);
    expect(SampleTimetableService.runningSemesters(packages, {'CS F111', 'CS F112'},
        term: '2026-2027_sem2'), ['1-2', '2-2', '3-2', '4-2']);
    expect(SampleTimetableService.runningSemesters(packages, {'CS F112'},
        term: '2026-2027_sem1'), ['1-2']);
  });

  test('semester matching recognises the code printed on the Goa timetable', () {
    expect(SampleTimetableService.runningSemesters([
      {'1-1': ['BITS U103'], '1-2': ['CS U112']},
    ], {'ME U103'}), ['1-1']);
  });

  testWidgets('a previous pick from the opposite term cannot be submitted', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(
      child: AutoLoadCDCSelector(
        initialValue: AutoLoadCDCResult(primaryBranch: 'A7', semester: '2-2'),
        semesters: const ['1-1', '2-1'],
        onSelected: (_) => fail('invalid semester submitted'),
      ),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Select semester'), findsWidgets);
    expect(find.text('Semester 2-2'), findsNothing);
  });

  testWidgets('starts with CDC selection inline instead of opening a dialog', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: SampleTimetablesScreen(courseLoader: () async => const []),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Start with your compulsory courses'), findsOneWidget);
    expect(find.byType(AutoLoadCDCSelector), findsOneWidget);
    expect(find.byType(AutoLoadCDCDialog), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Generate samples'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a filled-in profile goes straight to its samples', (tester) async {
    AutoLoadCDCResult? built;
    await tester.pumpWidget(MaterialApp(home: SampleTimetablesScreen(
      courseLoader: () async => const [],
      profilePick: (_) async => AutoLoadCDCResult(primaryBranch: 'A7', semester: '2-2'),
      sampleBuilder: (pick, _) async {
        built = pick;
        return const SampleTimetables(codes: ['CS F111'], samples: []);
      },
    )));
    await tester.pumpAndSettle();
    expect(built?.semester, '2-2');
    expect(find.text('Generate samples'), findsNothing);
    expect(find.text('Change'), findsOneWidget);
  });

  testWidgets('courses that did not load can be asked for again', (tester) async {
    var down = true;
    await tester.pumpWidget(
      MaterialApp(
        home: SampleTimetablesScreen(
          courseLoader: () async => down ? throw Exception('down') : const [],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Generate samples'), findsNothing);
    down = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Generate samples'), findsOneWidget);
  });

  testWidgets('Change opens a prefilled CDC dialog after generation', (
    tester,
  ) async {
    final pick = AutoLoadCDCResult(primaryBranch: 'A7', semester: '1-1');
    await tester.pumpWidget(
      MaterialApp(
        home: SampleTimetablesScreen(
          initialPick: pick,
          courseLoader: () async => const [],
          sampleBuilder:
              (_, __) async =>
                  const SampleTimetables(codes: ['CS F111'], samples: []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Change'), findsOneWidget);
    expect(find.byType(AutoLoadCDCDialog), findsNothing);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();

    expect(find.byType(AutoLoadCDCDialog), findsOneWidget);
    expect(find.text('A7 - Computer Science'), findsOneWidget);
    expect(find.text('Semester 1-1'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only current timetables from this campus can be overwritten', (tester) async {
    final here = makeTimetable(id: 'a', name: 'Here');
    final away = makeTimetable(id: 'b', name: 'Away', campus: Campus.goa);
    SharedPreferences.setMockInitialValues({
      StorageKeys.userTimetablesList: ['a', 'b'],
      for (final t in [here, away]) 'timetable_${t.id}': jsonEncode(t.toJson()),
    });
    AuthService().authForTest = _Auth();
    addTearDown(() => AuthService().authForTest = null);
    final course = makeCourse();
    await tester.pumpWidget(
      MaterialApp(
        home: SampleTimetablesScreen(
          initialPick: AutoLoadCDCResult(primaryBranch: 'A7', semester: '1-1'),
          courseLoader: () async => [course],
          sampleBuilder:
              (_, courses) async => SampleTimetables(
                codes: const ['CS F111'],
                samples: TimetableRanker.rank(
                  await TimetableGenerator.generateTimetables(
                    courses,
                    TimetableConstraints(mandatoryCourses: const ['CS F111']),
                  ),
                  TimetableConstraints(mandatoryCourses: const ['CS F111']),
                  courses,
                ).ranked,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Use this').first);
    await tester.tap(find.text('Use this').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Overwrite…'));
    await tester.pumpAndSettle();
    expect(find.text('Here'), findsOneWidget);
    expect(find.text('Away'), findsNothing);
  });
}

class _Auth extends Mock implements FirebaseAuth {}

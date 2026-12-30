import 'dart:ui';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/server_reads.dart';
import '../helpers/registration_flow.dart';
import '../helpers/planning_profile.dart';
import '../../tool/frame_budget.dart';

void main() {
  testWidgets('offline registration session on a phone', (t) async {
    t.view.physicalSize = const Size(780, 1688);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final recorded = <String>[];
    Future<void> measure(String name, Future<void> Function() action) async {
      recorded.add(name);
      await action();
    }

    await registrationFlow(t, measure);
    expect(await planningProfile(t, measure), hasLength(5));
    // The offline elective lookup starts a recovery probe in this fake clock.
    ConnectionWatch.resetForTest();
    expect(recorded, unorderedEquals(frameScenarios));
  });
}

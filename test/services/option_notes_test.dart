import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/timetable_constraints.dart';
import 'package:timetable_maker/services/core/option_notes.dart';

import '../helpers/test_data.dart';
import 'package:timetable_maker/models/week_fact.dart';

ConstraintSelectedSection _pick(String code, String id, List<int> hours, [List<DayOfWeek> days = const [DayOfWeek.M]]) =>
    ConstraintSelectedSection(
      courseCode: code,
      sectionId: id,
      section: makeSection(sectionId: id, days: days, hours: hours),
    );

GeneratedTimetable _option(List<ConstraintSelectedSection> sections, {List<String> cons = const []}) =>
    GeneratedTimetable(id: 'x', sections: sections, pros: const [], cons: cons, hoursPerDay: const {}, totalCredits: 3);

void main() {
  test('names what each option does best, and nothing they all share', () {
    final notes = describeOptions([
      _option([_pick('A F1', 'L1', [2]), _pick('B F1', 'L1', [5])]), // 9 AM, two gap hours
      _option([_pick('A F1', 'L2', [3]), _pick('B F1', 'L2', [4])]), // 10 AM, none
    ]);
    expect(notes[0].best, isEmpty);
    expect(notes[1].best, {WeekFact.start, WeekFact.finish, WeekFact.gaps});
  });

  test('best at something most options are best at is not worth saying', () {
    final notes = describeOptions([
      for (final hour in [3, 3, 3, 2]) _option([_pick('A F1', 'L$hour', [hour])]),
    ]);
    expect(notes.first.best, isNot(contains(WeekFact.start)));
    expect(notes.last.best, {WeekFact.finish});
  });

  test('compares with the option it could be mistaken for', () {
    final a = _pick('A F1', 'L1', [2]);
    final notes = describeOptions([
      _option([a, _pick('B F1', 'L1', [5]), _pick('C F1', 'L1', [7])]),
      _option([a, _pick('B F1', 'L2', [6]), _pick('C F1', 'L2', [8])]),
      // One section off the first, but the very same hours as the second.
      _option([_pick('A F1', 'L9', [2]), _pick('B F1', 'L3', [6]), _pick('C F1', 'L2', [8])]),
    ]);
    expect(notes[0].likeOption, isNull);
    expect((notes[1].likeOption, notes[1].sameHours), (0, false));
    expect((notes[2].likeOption, notes[2].sameHours), (1, true));
    expect([for (final c in notes[2].changed) (c.now.sectionId, c.was?.sectionId)], [('L9', 'L1'), ('L3', 'L2')]);
  });

  test('options that meet at the same hours are one week', () {
    final options = [
      _option([_pick('A F1', 'L1', [2]), _pick('B F1', 'L1', [5])]),
      _option([_pick('A F1', 'L1', [3]), _pick('B F1', 'L1', [5])]), // another hour
      _option([_pick('A F1', 'L2', [2]), _pick('B F1', 'L1', [5])]), // the first, another section
      _option([_pick('A F1', 'L1', [5]), _pick('B F1', 'L1', [2])]), // the first with its courses swapped
    ];
    expect(sameWeeks(options), [[0, 2], [1], [3]]);
  });

  test('a drawback every option has is said once', () {
    final options = [
      _option([_pick('A F1', 'L1', [2])], cons: ['Back-to-back compre days', 'Long gaps']),
      _option([_pick('A F1', 'L2', [3])], cons: ['Back-to-back compre days']),
    ];
    expect(sharedCons(options), {'Back-to-back compre days'});
    expect(describeOptions(options).map((n) => n.cons), [['Long gaps'], isEmpty]);
    expect(sharedCons([options.first]), isEmpty, reason: 'one option has nothing to share with');
  });
}

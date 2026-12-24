import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/branch_constants.dart';

/// Every screen labels a branch the same way.
void main() {
  test('pairs the code with its name', () {
    expect(branchLabel('A7'), 'A7 · Computer Science');
    expect(branchLabel('A1'), 'A1 · Chemical');
  });

  test('falls back to the code alone when the branch is unknown', () {
    // Better a bare code than an empty dropdown row.
    expect(branchLabel('ZZ'), 'ZZ');
  });

  test('every known branch produces a label containing both halves', () {
    for (final entry in branchCodeToName.entries) {
      final label = branchLabel(entry.key);
      expect(label, contains(entry.key));
      expect(label, contains(entry.value));
    }
  });
}

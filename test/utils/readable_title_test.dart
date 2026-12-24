import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/name_utils.dart';

void main() {
  test('booklet titles read like names', () {
    for (final (raw, shown) in [
      ('DESIGN & ANAL OF ALGO', 'Design & Analysis of Algorithms'),
      ('MATHEMATICS II', 'Mathematics II'),
      ('ADV RECOMBINANT DNA TECH', 'Advanced Recombinant DNA Tech'),
      ('BUSS ANAL. & VALUATION', 'Business Analysis & Valuation'),
      ('MCDM IN ENGG & MGMT', 'MCDM in Engineering & Management'),
      ('THE ART OF FILM', 'The Art of Film'),
      ('Already Mixed DBMS', 'Already Mixed DBMS'),
      ('CS F211', 'CS F211'),
      ('', ''),
    ]) {
      expect(readableTitle(raw), shown);
    }
  });

  test('search takes either wording', () {
    for (final typed in ['intro to', 'introduction to func', 'anal', 'Analysis']) {
      expect(titleMatches('Introduction to Functional Analysis', typed), isTrue);
    }
    expect(titleMatches('Heat Transfer', 'engg'), isFalse);
  });
}

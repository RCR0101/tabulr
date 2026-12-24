import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/course_history.dart';

void main() {
  // Real pairs from the three campuses' course lists.
  bool same(String a, String ta, String b, String tb) =>
      CrossListing.same(a, b, (c) => c == a ? ta : tb);

  test('one course under several codes', () {
    expect(same('CS F215', 'DIGITAL DESIGN', 'EEE F215', 'DIGITAL DESIGN'), true);
    expect(same('EEE F212', 'ELECTROMAGNETIC THEORY', 'PHY F212', 'ELECTROMAGNETIC THEO I'), true);
    expect(same('CS F213', 'OBJECT ORIENTED PROG', 'MAC F212', 'OBJECT ORIENTED PROGRAMMING'), true);
    expect(same('EEE F266', 'STUDY PROJECT EEE', 'INSTR F266', 'STUDY PROJECT INSTR'), true);
    expect(same('ECON F354', 'DERIVATIVES AND RISK MANAGEMENT', 'FIN F311', 'DERIVATIVES & RISK MGMT'), false,
        reason: 'Shortened past recognising: counted twice rather than guessed');
  });

  test('a shared number is not enough', () {
    expect(same('CS F212', 'DATABASE SYSTEMS', 'PHY F212', 'ELECTROMAGNETIC THEO I'), false);
    expect(same('ECE F214', 'ELECTRONIC DEVICES', 'PHY F214', 'ELEC MAGNET & OPTICS LAB'), false);
    expect(same('CHEM U110', 'CHEMISTRY LABORATORY', 'PHY U110', 'PHYSICS LABORATORY'), false);
    expect(same('MATH F215', 'ALGEBRA I', 'MATH F315', 'ALGEBRA II'), false);
  });

  test('labels', () {
    expect(CrossListing.label(['CS F241', 'EEE F241']), 'CS, EEE F241');
    expect(CrossListing.label(['CS F213', 'MAC F212']), 'CS F213, MAC F212');
    expect(CrossListing.label(['CS F213']), 'CS F213');
  });
}

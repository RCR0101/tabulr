import '../../constants/app_constants.dart';
import '../data/courses_master_service.dart';

class SemesterLoad {
  final double units, hours;
  final int unknown;
  const SemesterLoad(this.units, this.hours, this.unknown);
  factory SemesterLoad.of(Iterable<CourseMasterEntry?> entries) {
    double units = 0, hours = 0;
    int unknown = 0;
    for (final c in entries) {
      if (c == null || c.effectiveCredits <= 0) {
        unknown++;
      } else if (c.isInCreditHours) {
        hours += c.creditHours;
      } else {
        units += c.credits;
      }
    }
    return SemesterLoad(units, hours, unknown);
  }
  bool get mixed => units > 0 && hours > 0;
  bool get over =>
      units > AppLimits.semesterCreditCap ||
      hours > AppLimits.semesterCreditHourCap;
  String get label => [
    if (units > 0) '${_value(units)} units',
    if (hours > 0) '${_value(hours)} h',
    if (unknown > 0) '$unknown unknown',
    if (units == 0 && hours == 0 && unknown == 0) 'Empty',
  ].join(' · ');
  static String _value(double n) => n.toStringAsFixed(n == n.round() ? 0 : 1);
}

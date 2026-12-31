import 'dart:math' as math;

import '../../models/elective_pool.dart';
import '../../models/elective_requirements.dart';
import 'degree_auditor.dart';

/// A pool can have both a unit and a course minimum. Both must be met.
class ElectiveProgress {
  const ElectiveProgress._(
    this.units,
    this.courses,
    this.unitTarget,
    this.courseTarget,
  );

  factory ElectiveProgress(
    ElectivePool pool,
    DegreeAudit audit,
    ElectiveRequirement? req,
  ) => switch (pool) {
    ElectivePool.discipline => ElectiveProgress._(
      audit.delUnitsCleared,
      audit.clearedDels,
      req?.totalDelUnitsMin,
      req?.delCoursesMin,
    ),
    ElectivePool.humanities => ElectiveProgress._(
      audit.huelUnitsCleared,
      audit.clearedHuels,
      req?.huelUnitsMin,
      req?.huelCoursesMin,
    ),
    ElectivePool.open => ElectiveProgress._(
      audit.opelUnitsCleared,
      audit.clearedOpels,
      req?.opelUnitsMin,
      req?.opelCoursesMin,
    ),
  };

  final double units;
  final int courses;
  final int? unitTarget, courseTarget;

  bool get hasTarget => unitTarget != null;
  bool get optional => unitTarget == 0 && (courseTarget ?? 0) == 0;
  int get coursesLeft => math.max(0, (courseTarget ?? 0) - courses);
  double get unitsLeft => math.max(0, (unitTarget ?? 0) - units);
  bool get met => hasTarget && !optional && coursesLeft == 0 && unitsLeft == 0;

  double? get fraction {
    if (!hasTarget || optional) return null;
    final byUnits = unitTarget! > 0 ? units / unitTarget! : 1.0;
    final byCount = (courseTarget ?? 0) > 0 ? courses / courseTarget! : 1.0;
    return math.min(byUnits, byCount).clamp(0.0, 1.0);
  }
}

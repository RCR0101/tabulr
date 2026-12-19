// GENERATED from scripts/bulletin-electives-2025-26.json by scripts/extract-bulletin-electives.py.
// Source: BITS Bulletin 2025-26, Part IV (PDF pages 211-313).
import '../utils/branch_constants.dart' as branch_constants;

/// Minimum elective requirements for a degree programme (Bulletin 2025-26).
class ElectiveRequirement {
  const ElectiveRequirement({
    required this.huelUnitsMin,
    required this.huelCoursesMin,
    required this.delUnitsMin,
    this.delCoursesMin,
    this.secondDelUnitsMin,
    required this.opelUnitsMin,
    this.opelCoursesMin,
    this.isDual = false,
  });

  final int huelUnitsMin;
  final int huelCoursesMin;
  final int delUnitsMin;
  final int? delCoursesMin;
  final int? secondDelUnitsMin;
  final int opelUnitsMin;
  final int? opelCoursesMin;
  final bool isDual;

  int get totalDelUnitsMin => delUnitsMin + (secondDelUnitsMin ?? 0);

  String get delTargetLabel =>
      isDual && secondDelUnitsMin != null
          ? 'min $delUnitsMin+$secondDelUnitsMin U'
          : delCoursesMin != null
              ? 'min $delUnitsMin U ($delCoursesMin courses)'
              : 'min $delUnitsMin U';

  String get huelTargetLabel => 'min $huelUnitsMin U ($huelCoursesMin courses)';

  String get opelTargetLabel =>
      isDual
          ? '0 extra (covered by dual DELs)'
          : opelCoursesMin != null
              ? 'min $opelUnitsMin U ($opelCoursesMin courses)'
              : 'min $opelUnitsMin U';
}

const Map<String, ElectiveRequirement> _singleRequirements = {
  'A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'A1_EES': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A4_AERO': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A5': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'AUE': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'B1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'B2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'B3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, delCoursesMin: 6, opelUnitsMin: 15, opelCoursesMin: 5),
  'B4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'B5': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'B5_SPACE': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'B7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
  'BIOT': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'BIOT_AMB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'GS_CM': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 21, delCoursesMin: 7, opelUnitsMin: 15, opelCoursesMin: 5),
  'GS_DS': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, delCoursesMin: 5, opelUnitsMin: 15, opelCoursesMin: 5),
  'RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, delCoursesMin: 4, opelUnitsMin: 15, opelCoursesMin: 5),
};

const Map<String, ElectiveRequirement> _dualRequirements = {
  'B1_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B1_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 9, opelUnitsMin: 0, isDual: true),
  'B1_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B1_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 6, opelUnitsMin: 0, isDual: true),
  'B2_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B2_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B2_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B2_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 9, opelUnitsMin: 0, isDual: true),
  'B2_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B2_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 12, secondDelUnitsMin: 6, opelUnitsMin: 0, isDual: true),
  'B3_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 24, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B3_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 21, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B3_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 9, opelUnitsMin: 0, isDual: true),
  'B4_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B4_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 18, opelUnitsMin: 0, isDual: true),
  'B4_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B4_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 24, opelUnitsMin: 0, isDual: true),
  'B4_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B4_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 6, opelUnitsMin: 0, isDual: true),
  'B5_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B5_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B5_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 18, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B5_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B5_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B5_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 6, opelUnitsMin: 0, isDual: true),
  'B7_A1': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 15, opelUnitsMin: 0, isDual: true),
  'B7_A2': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_A3': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_A4': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_A7': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_A8': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_AA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_AB': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_AC': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_AD': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_AJ': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 12, opelUnitsMin: 0, isDual: true),
  'B7_RIA': ElectiveRequirement(huelUnitsMin: 8, huelCoursesMin: 3, delUnitsMin: 15, secondDelUnitsMin: 6, opelUnitsMin: 0, isDual: true),
};

/// Looks up Bulletin 2025-26 elective requirements for a single or dual degree.
/// Order-independent for dual degrees. Returns null for unknown branches or
/// the 2026+ curriculum (whose elective targets differ from 2025-26).
ElectiveRequirement? electiveRequirementFor({
  required String primaryBranch,
  String? secondaryBranch,
  int? batch,
}) {
  if (batch != null && batch >= 2026) return null;
  final pair = branch_constants.dualDegreePair(primaryBranch, secondaryBranch);
  if (pair != null) {
    return _dualRequirements['${pair.msc}_${pair.be}'];
  }
  return _singleRequirements[primaryBranch];
}

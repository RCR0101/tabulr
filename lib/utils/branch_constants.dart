/// BITS-RMIT students are A3 or AA in ERP, but their first-year courses differ,
/// so the programme has codes of its own.
const Map<String, String> branchCodeToName = {
  'A1': 'Chemical',
  'A2': 'Civil',
  'A3': 'Electrical and Electronics',
  'A3RMIT': 'Electrical and Electronics (BITS-RMIT)',
  'A4': 'Mechanical',
  'A5': 'Pharma',
  'A7': 'Computer Science',
  'A8': 'Electronics and Instrumentation',
  'AA': 'Electronics and Communication',
  'AARMIT': 'Electronics and Communication (BITS-RMIT)',
  'AB': 'Manufacturing',
  'AC': 'Electronics and Computer',
  'AD': 'Math and Computing',
  'AJ': 'Environmental and Sustainability Engineering',
  'AL': 'Pharmaceutical Engineering',
  'B1': 'MSc Biology',
  'B2': 'MSc Chemistry',
  'B3': 'MSc Economics',
  'B4': 'MSc Mathematics',
  'B5': 'MSc Physics',
  'B7': 'Semiconductors and Nanoscience',
};

bool isMscBranch(String branchCode) =>
    branchCode.startsWith('B');

bool isBeBranch(String branchCode) =>
    branchCode.startsWith('A');

/// The MSc and BE halves of a dual degree in either order, or null when the
/// pair isn't one. The roles matter: BE courses shift two years later.
({String msc, String be})? dualDegreePair(
  String primaryBranch,
  String? secondaryBranch,
) {
  if (secondaryBranch == null || secondaryBranch == primaryBranch) return null;
  if (isMscBranch(primaryBranch) && isBeBranch(secondaryBranch)) {
    return (msc: primaryBranch, be: secondaryBranch);
  }
  if (isMscBranch(secondaryBranch) && isBeBranch(primaryBranch)) {
    return (msc: secondaryBranch, be: primaryBranch);
  }
  return null;
}

/// Display label for a branch, `"A7 — Computer Science"`, or just the code when
/// it is unknown.
String branchLabel(String code) {
  final name = branchCodeToName[code];
  return name == null || name.isEmpty ? code : '$code · $name';
}

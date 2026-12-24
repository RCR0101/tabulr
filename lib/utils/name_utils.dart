/// Capitalises each word. Instructor names are stored upper-cased as their key,
/// so use this for display only.
String titleCaseName(String name) => name
    .split(RegExp(r'\s+'))
    .where((word) => word.isNotEmpty)
    .map((word) => word[0].toUpperCase() + word.substring(1).toLowerCase())
    .join(' ');

/// One person's name as different lists write it: "Dr. Chittaranjan Hota" and
/// "HOTA CHITTARANJAN" match.
String personKey(String name) {
  final words =
      name
          .toLowerCase()
          .replaceAll(RegExp(r'\b(dr|prof|mr|ms|mrs)\b\.?'), ' ')
          .split(RegExp(r'[^a-z]+'))
          .where((w) => w.isNotEmpty)
          .toList()
        ..sort();
  return words.join(' ');
}

const _smallWords = {
  'and', 'of', 'the', 'in', 'to', 'for', 'on', 'with', 'by', 'its', 'from', //
  'at', 'or', 'an', 'as', 'using', 'through',
};

const _shortForms = {
  'ADV': 'Advanced',
  'ALGO': 'Algorithms',
  'ANAL': 'Analysis',
  'BUSS': 'Business',
  'DES': 'Design',
  'ENGG': 'Engineering',
  'INTRO': 'Introduction',
  'MGMT': 'Management',
  'MGT': 'Management',
  'SECUR': 'Security',
};

final _keepCapitals = RegExp(
  r'^(?:[A-Z]|I{2,3}|IV|VI{0,3}|IX|AI|ML|IC|EM|RF|IPR|DNA|RNA|DSP|GIS|VLSI|'
  r'MEMS|FPGA|MCDM|CMOS|CAD|CAM|CFD|IOT|HVDC|EHV|NLP|GPU|SQL|ERP|MIS|BITS)$',
);

/// A course with no name is listed by its code.
final _courseCode = RegExp(r'^[A-Z]+ [A-Z]\d+[A-Z]?$');

/// The booklet's "DESIGN & ANAL OF ALGO" as "Design & Analysis of Algorithms".
/// A title already in mixed case is left alone.
String readableTitle(String title) {
  if (title != title.toUpperCase() || _courseCode.hasMatch(title)) return title;
  var first = true;
  return title.replaceAllMapped(RegExp(r"([A-Z][A-Z']*)(\.?)"), (m) {
    final word = m[1]!;
    final start = first;
    first = false;
    if (_shortForms[word] case final full?) return full;
    if (!start && _smallWords.contains(word.toLowerCase())) {
      return word.toLowerCase() + m[2]!;
    }
    if (_keepCapitals.hasMatch(word)) return m[0]!;
    return word[0] + word.substring(1).toLowerCase() + m[2]!;
  });
}

/// Finds a title by either wording: "intro to ml" or "introduction to ml".
bool titleMatches(String title, String query) {
  final t = title.toLowerCase();
  return t.contains(query.toLowerCase()) ||
      t.contains(readableTitle(query.toUpperCase()).toLowerCase());
}

final _placeholder = RegExp(
  r'^(to be (announced|decided)|t\.?\s*b\.?\s*[ad])\b',
  caseSensitive: false,
);

/// "TO BE ANNOUNCED BY MECH.." and "TBA" stand in for a name in the booklet.
bool isPlaceholderName(String name) => _placeholder.hasMatch(name.trim());

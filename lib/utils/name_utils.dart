/// A name as people write it, for display only: "ABHIJITH VJ" as "Abhijith VJ".
/// One already in mixed case only has its initials put right.
String titleCaseName(String name) {
  final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean != clean.toUpperCase() && clean != clean.toLowerCase()) {
    // "Cj Kiran" is C J Kiran.
    return clean.replaceAllMapped(
      RegExp(r'\b[A-Z][b-df-hj-np-tv-xz]\b'),
      (m) => _honorifics.contains(m[0]!.toUpperCase()) ? m[0]! : m[0]!.toUpperCase(),
    );
  }
  return clean.replaceAllMapped(RegExp('[A-Za-z]+'), (m) {
    final word = m[0]!.toUpperCase();
    // Initials run together, and the (RS) tag.
    if (word.length < 4 &&
        !word.contains(RegExp('[AEIOUY]')) &&
        !_honorifics.contains(word)) {
      return word;
    }
    return word[0] + word.substring(1).toLowerCase();
  });
}

const _honorifics = {'DR', 'MR', 'MS', 'MRS'};

/// A section's instructors, each as in [titleCaseName] and named once.
String readableNames(String field) => {
  for (final name in field.split(','))
    if (name.trim().isNotEmpty) titleCaseName(name).toLowerCase(): titleCaseName(name),
}.values.join(', ');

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

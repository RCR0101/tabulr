/// When this term's data should have been uploaded by: July for odd semesters,
/// December for even ones.
DateTime currentTermStart(DateTime now) {
  if (now.month == 12) return DateTime(now.year, 12);
  if (now.month >= 7) return DateTime(now.year, 7);
  return DateTime(now.year - 1, 12);
}

/// Calendar year the coming exams fall in, the admin upload's "exam year".
/// A December upload is for the even semester, whose exams are next year.
/// Mirrors `default_exam_year` in functions-python/main.py.
int defaultExamYear(DateTime now) => now.month == 12 ? now.year + 1 : now.year;

enum Freshness { current, stale, missing }

Freshness freshnessOf(DateTime? updated, DateTime now) {
  if (updated == null) return Freshness.missing;
  return updated.isBefore(currentTermStart(now)) ? Freshness.stale : Freshness.current;
}

/// Upload markers are written as ISO strings by Python, as `Date`s by Node
/// (Timestamps once read back) and as epoch-ms strings in `version`.
DateTime? parseUploadStamp(Object? value) {
  if (value == null) return null;
  if (value is DateTime) return value;
  if (value is String) return DateTime.tryParse(value);
  try {
    return (value as dynamic).toDate() as DateTime;
  } catch (_) {
    return null;
  }
}

/// Where an admin goes to deal with something: a page, or a part of the
/// dashboard. The dashboard decides how to open each.
enum AdminPage {
  timetable,
  calendar,
  seating,
  professors,
  chambers,
  prerequisites,
  semesterDates,
  archive,
  aiAccess,
  courses,
  curriculum,
  bugs,
  drives,
}

/// One dataset's last upload, per campus (or once, under `null`, when it is
/// shared by all three).
class FreshnessRow {
  const FreshnessRow(this.label, this.stamps, {this.howTo, this.page});

  final String label;
  final Map<String?, DateTime?> stamps;

  /// Where to refresh it, so whoever inherits the admin screen knows.
  final String? howTo;
  final AdminPage? page;
}

import 'package:flutter/material.dart';
import '../../models/course.dart';
import '../../services/data/student_batch.dart';
import '../../utils/course_code.dart';

typedef SemesterDraft = ({int number, List<String> codes, Map<String, List<String>> warnings});
typedef SemesterChoice = ({CreditBasis basis, Set<String> codes});
typedef SemesterRow = ({String code, Course? course, String? reason});

List<SemesterRow> reviewSemester(List<String> codes, List<Course> catalogue, CreditBasis basis) {
  final offerings = <String, List<Course>>{};
  for (final c in catalogue) {
    (offerings[normalizeCourseCode(c.courseCode)] ??= []).add(c);
  }
  final seen = <String>{};
  return codes.map((code) {
    final key = normalizeCourseCode(code);
    final matches = offerings[key] ?? [];
    final c = matches.length == 1 ? matches.single : null;
    final reason = !seen.add(key) ? 'Already counted' :
        matches.isEmpty ? 'Missing from this term’s catalogue' :
        c == null ? 'Multiple matching courses. Check the code.' :
        c.isUnscheduled ? 'No scheduled classes' :
        !c.offersBasis(basis) ? 'Unavailable in ${basis.label}' : null;
    return (code: code, course: c, reason: reason);
  }).toList();
}

class SemesterReview extends StatefulWidget {
  const SemesterReview({super.key, required this.draft, required this.catalogue,
    required this.campus, required this.start});
  final SemesterDraft draft;
  final List<Course> catalogue;
  final String campus;
  final ValueChanged<SemesterChoice> start;
  @override
  State<SemesterReview> createState() => _SemesterReviewState();
}

class _SemesterReviewState extends State<SemesterReview> {
  late final choices = {
    for (final b in CreditBasis.values) b: reviewSemester(widget.draft.codes, widget.catalogue, b),
  };
  int count(CreditBasis b) => choices[b]!.where((r) => r.reason == null).length;
  late CreditBasis basis = switch (count(CreditBasis.hours) - count(CreditBasis.units)) {
    > 0 => CreditBasis.hours,
    < 0 => CreditBasis.units,
    _ => studentBasis(widget.catalogue),
  };

  @override
  Widget build(BuildContext context) {
    final rows = choices[basis]!;
    final included = {for (final r in rows) if (r.reason == null) r.course!.courseCode};
    final theme = Theme.of(context);
    return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 650),
      child: ListView(padding: const EdgeInsets.all(20), children: [
        Text('Semester ${widget.draft.number} · ${widget.campus}', style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        const Text('Try this plan against the current timetable. Included courses start as mandatory. '
            'Check prerequisites before registering. Your semester plan stays unchanged.'),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final b in CreditBasis.values) ChoiceChip(
            selected: basis == b, onSelected: (_) => setState(() => basis = b),
            label: Text('${b.label} · ${count(b)} of ${rows.length}')),
        ]),
        for (final row in rows) ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(row.reason == null ? Icons.check_circle_outline : Icons.remove_circle_outline,
            color: row.reason == null ? theme.colorScheme.primary : theme.colorScheme.error),
          title: Text(row.code),
          subtitle: Text([
            if (row.course != null) row.course!.courseTitle,
            if (row.reason != null) 'Excluded · ${row.reason}',
            ...?widget.draft.warnings[row.code],
          ].join('\n')),
        ),
        const SizedBox(height: 12),
        FilledButton(onPressed: included.isEmpty ? null :
            () => widget.start((basis: basis, codes: included)),
            child: Text('Continue with ${included.length} ${included.length == 1 ? "course" : "courses"}')),
      ]),
    ));
  }
}

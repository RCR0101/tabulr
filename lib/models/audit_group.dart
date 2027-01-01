/// The Degree Audit's filters.
enum AuditGroup {
  retake('Retake'),
  todo('To do'),
  cleared('Cleared'),

  /// An elective that needn't be taken again, or an earlier try at a course.
  notPassed('Not passed');

  const AuditGroup(this.label);
  final String label;
}

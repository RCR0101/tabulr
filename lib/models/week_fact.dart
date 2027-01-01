/// What a week is compared on, in the order every option lists them.
enum WeekFact {
  freeDays('most'),
  start('latest'),
  finish('earliest'),
  gaps('fewest');

  const WeekFact(this.best);

  /// What an option no other beats on this is called.
  final String best;
}

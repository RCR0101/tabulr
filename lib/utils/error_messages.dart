String getUserFriendlyError(String rawError) {
  final lower = rawError.toLowerCase();

  if (lower.contains('network') || lower.contains('socketexception') || lower.contains('connection')) {
    return 'Couldn\'t connect. Check your internet connection and try again.';
  }
  if (lower.contains('permission') || lower.contains('unauthorized') || lower.contains('403')) {
    return "You can't do that with this account. Try signing in again.";
  }
  if (lower.contains('not found') || lower.contains('404')) {
    return 'That could not be found. It may have been moved or deleted.';
  }
  if (lower.contains('timeout') || lower.contains('timed out')) {
    return 'That took too long. Try again in a moment.';
  }
  if (lower.contains('changed on another device')) {
    return 'This timetable was changed on another device or tab. Your version is safe '
        'in Versions & changes. Open the timetable again to get the newer one.';
  }
  if (lower.contains('quota') || lower.contains('rate limit') || lower.contains('429')) {
    return 'Too many tries at once. Wait a moment and try again.';
  }
  if (lower.contains('persistence layer') ||
      lower.contains('exclusive access') ||
      lower.contains('b815')) {
    return 'Another Tabulr tab is in the way. Close your other Tabulr tabs, then try again.';
  }
  if (lower.contains('internal assertion') ||
      lower.contains('firebase') ||
      lower.contains('firestore')) {
    return "Couldn't reach Tabulr's servers. Try again in a moment.";
  }
  if (lower.contains('parse') || lower.contains('format')) {
    return "Something didn't load properly. Refresh the page and try again.";
  }
  if (lower.contains('storage') || lower.contains('disk') || lower.contains('space')) {
    return 'Your device is out of space. Free some up and try again.';
  }
  if (lower.contains('sign in') || lower.contains('login') || lower.contains('auth')) {
    return "Couldn't sign you in. Please try again.";
  }
  if (lower.contains('saving') || lower.contains('save')) {
    return "Couldn't save your changes. Check your connection and try again.";
  }
  if (lower.contains('loading') || lower.contains('load') || lower.contains('fetch')) {
    return 'Couldn\'t load that. Check your connection and try again.';
  }

  return 'Something went wrong. Please try again, and use Report a Problem if it keeps happening.';
}

import 'dart:async';

/// Why a file in an Acad Drives download failed, in plain words, from its HTTP
/// [status] or the [error] thrown. [daily] means the day's limit is used up.
String downloadFailureReason({
  int? status,
  Object? error,
  bool insecure = false,
  bool daily = false,
}) {
  if (insecure) return "Skipped: the link isn't a secure (https) one.";
  if (status != null) {
    return switch (status) {
      401 || 403 => 'Access denied: the file is private or no longer shared.',
      404 || 410 => 'Not found: it was probably moved or deleted from the drive.',
      429 when daily => "Today's download limit is used up. It resets at 05:30 IST.",
      429 => 'Too many downloads at once. Wait a minute and try again.',
      >= 500 => 'The file host had a problem (error $status). Try again later.',
      _ => 'The file host refused it (error $status).',
    };
  }
  if (error is TimeoutException) return 'Timed out: the file took too long to arrive.';
  if (error != null) {
    // In a browser a failed fetch carries no detail: it is either the network
    // or the host refusing downloads from other sites.
    return "Couldn't reach it: check your connection, or open it directly "
        "(some hosts block downloads from inside Tabulr).";
  }
  return "No download link: this file isn't in Tabulr's copy of the drive yet.";
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../constants/app_constants.dart';
import '../../utils/e2e_backend.dart';
import '../ui/secure_logger.dart';

/// Reads that ride out a short connection drop. Plain `get()` gives up on the
/// first failure, and for a query it answers "nothing" instead of failing.
extension ServerQuery<T> on Query<T> {
  Future<QuerySnapshot<T>> read() async {
    final found = await retryRead(() async {
      final snap = await get();
      if (snap.docs.isEmpty && snap.metadata.isFromCache) {
        throw const Unreachable();
      }
      if (snap.metadata.isFromCache) OfflineAnswers.last = DateTime.now();
      return snap;
    });
    if (kE2e) await e2eLate(found.docs.firstOrNull?.reference.parent.path);
    return found;
  }

  /// [snapshots], which answers "nothing" too while the server is out of reach.
  /// Metadata changes are asked for, or "nothing" once it is back goes untold.
  Stream<QuerySnapshot<T>> live() => snapshots(includeMetadataChanges: true).map((snap) {
    if (snap.docs.isEmpty && snap.metadata.isFromCache) throw const Unreachable();
    return snap;
  });
}

extension ServerDocument<T> on DocumentReference<T> {
  Future<DocumentSnapshot<T>> read() async {
    final found = await retryRead(() async {
      final snap = await get();
      if (snap.metadata.isFromCache) OfflineAnswers.last = DateTime.now();
      return snap;
    });
    if (kE2e) await e2eLate(path);
    return found;
  }
}

/// When a read last fell back to the copy Firestore keeps in the browser.
abstract final class OfflineAnswers {
  static DateTime? last;
}

class Unreachable implements Exception {
  const Unreachable();

  @override
  String toString() => 'Exception: Could not reach the server';
}

/// Every row that can be read. One that can't is logged and left out, as it
/// would otherwise take the whole list down for everyone.
List<R> readEach<T, R>(String area, Iterable<T> rows, R Function(T) read) {
  final out = <R>[];
  for (final row in rows) {
    try {
      out.add(read(row));
    } catch (e) {
      SecureLogger.error(area, 'Left out an entry that could not be read', e);
    }
  }
  return out;
}

bool isConnectionFailure(Object e) =>
    e is Unreachable ||
    e is TimeoutException ||
    (e is FirebaseException && e.code == 'unavailable');

@visibleForTesting
Future<T> retryRead<T>(
  Future<T> Function() attempt, {
  List<Duration> waits = const [Duration(seconds: 1), Duration(seconds: 3)],
}) async {
  // After the waits below, the error's own stack no longer says who asked.
  final caller = StackTrace.current;
  for (var i = 0; ; i++) {
    try {
      return await attempt().timeout(AppDurations.startupReadTimeout);
    } catch (e) {
      if (!isConnectionFailure(e)) rethrow;
      // Known to be down already: every page waiting through its own retries
      // only keeps the saved copy from showing.
      if (i == waits.length || ConnectionWatch.isLost) {
        ConnectionWatch.lost();
        Error.throwWithStackTrace(e, caller);
      }
      await Future<void>.delayed(waits[i]);
    }
  }
}

/// After a read has given up, waits for the connection to return and says so,
/// so the pages that failed can load again without the student reloading.
abstract final class ConnectionWatch {
  static final ValueNotifier<int> recovered = ValueNotifier(0);
  static Timer? _probe;

  static bool get isLost => _probe != null;

  static void lost() {
    // Firestore is absent in widget tests.
    if (_probe != null) return;
    _probe = Timer(const Duration(seconds: 4), () async {
      try {
        await FirebaseFirestore.instance
            .collection(FirestoreCollections.reference)
            .doc('app_config')
            .get(const GetOptions(source: Source.server))
            .timeout(AppDurations.startupReadTimeout);
        _probe = null;
        recovered.value++;
      } catch (e) {
        _probe = null;
        lost();
      }
    });
  }

  @visibleForTesting
  static void resetForTest() {
    _probe?.cancel();
    _probe = null;
  }
}

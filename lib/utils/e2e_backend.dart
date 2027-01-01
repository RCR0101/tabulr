import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../constants/app_constants.dart';

/// Only the browser compatibility build (e2e/README.md) sets this. It swaps
/// real Firebase for the local emulators, so tests never touch live data.
const bool kE2e = bool.fromEnvironment('E2E');

const String e2eProjectId = 'demo-tabulr';

/// Points Firebase at the emulators and signs in as `?e2e_user=<email>`.
Future<void> connectE2eBackend() async {
  const host = '127.0.0.1';
  _late = Uri.base.queryParameters['e2e_late'];
  // As web/index.html does for Safari.
  FirebaseFirestore.instance.settings =
      const Settings(webExperimentalForceLongPolling: true);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8181);
  // Nothing listens here: a callable fails instead of reaching production.
  FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
      .useFunctionsEmulator(host, 5999);
  await FirebaseAuth.instance.useAuthEmulator(host, 9199);
  if (Uri.base.queryParameters.containsKey('e2e_crash')) {
    Timer(const Duration(seconds: 1), _crashOnPurpose);
  }
  final email = Uri.base.queryParameters['e2e_user'];
  if (email == null) return;
  // The Auth emulator takes an unsigned Google token.
  await FirebaseAuth.instance.signInWithCredential(
    GoogleAuthProvider.credential(
      idToken: jsonEncode({
        'sub': email,
        'email': email,
        'email_verified': true,
        'name': 'Test Student',
      }),
    ),
  );
}

/// Read once: the app changes its own address.
String? _late;

/// Holds back what was read from a path containing `?e2e_late=`, so a test can
/// see what a page does when one thing arrives after the rest. Nothing in the
/// real build.
Future<void> e2eLate(String? path) async {
  if (!kE2e || path == null) return;
  // The test reads these to know what there is to hold back.
  // ignore: avoid_print
  print('READ $path');
  if (_late case final late? when path.contains(late)) {
    await Future<void>.delayed(const Duration(seconds: 6));
  }
}

/// Lets a test follow a crash from here to the report (e2e/compat/crash.spec.ts).
@pragma('vm:never-inline')
@pragma('wasm:never-inline')
@pragma('dart2js:never-inline')
void _crashOnPurpose() => throw StateError('crash on purpose');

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
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8181);
  // Nothing listens here: a callable fails instead of reaching production.
  FirebaseFunctions.instanceFor(region: FirebaseConfig.functionsRegion)
      .useFunctionsEmulator(host, 5999);
  await FirebaseAuth.instance.useAuthEmulator(host, 9199);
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

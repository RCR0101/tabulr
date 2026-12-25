import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/painting.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import '../../constants/app_constants.dart';
import 'local_cache_service.dart';
import 'user_settings_service.dart';
import '../ui/secure_logger.dart';
import '../ui/remote_log_sink.dart';

enum AuthSignInResult { signedIn, cancelled, redirecting }

/// Web redirect sign-in only works when the auth handler is same-origin with
/// the page; see [AuthService.signInWithGoogle].
@visibleForTesting
bool webAuthUsesRedirect(String? authDomain, String host) =>
    authDomain != null &&
    authDomain.trim().toLowerCase() == host.trim().toLowerCase();

class AuthFlowException implements Exception {
  const AuthFlowException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AuthService {
  static final AuthService _instance = AuthService._internal();
  factory AuthService() => _instance;
  AuthService._internal();

  /// Resolved on use: `FirebaseAuth.instance` throws before Firebase is up.
  FirebaseAuth get _firebaseAuth => authForTest ?? FirebaseAuth.instance;

  @visibleForTesting
  FirebaseAuth? authForTest;
  late final GoogleSignIn _googleSignIn;

  // Session-only guest mode tracker (not persisted)
  bool _isCurrentlyGuest = false;

  // Stream controller for auth state changes including guest mode
  final StreamController<bool> _authStateController =
      StreamController<bool>.broadcast();
  final StreamController<void> _authErrorController =
      StreamController<void>.broadcast();
  AuthFlowException? _pendingAuthError;

  // Feeds the current app-user id to the remote log sink; subscribed once in
  // initialize() so login/logout keep shipped logs attributable.
  StreamSubscription<User?>? _authSub;
  Future<void>? _initialization;

  User? get currentUser => _firebaseAuth.currentUser;
  bool get isAuthenticated => _firebaseAuth.currentUser != null;
  bool get isGuest => _isCurrentlyGuest && !isAuthenticated;
  bool get hasChosenAuthMethod => isAuthenticated || _isCurrentlyGuest;

  Stream<User?> get authStateChanges => _firebaseAuth.authStateChanges();
  Stream<bool> get authMethodChosenStream => _authStateController.stream;
  Stream<void> get authErrorEvents => _authErrorController.stream;

  AuthFlowException? takePendingAuthError() {
    final error = _pendingAuthError;
    _pendingAuthError = null;
    return error;
  }

  // Initialization is shared by startup and AuthWrapper. Running it twice can
  // process a redirect twice or create duplicate auth-state subscriptions.
  Future<void> initialize() async {
    final initialization = _initialization ??= _initialize();
    try {
      await initialization;
    } catch (_) {
      if (identical(_initialization, initialization)) _initialization = null;
      rethrow;
    }
  }

  Future<void> _initialize() async {
    try {
      // Persist auth across browser sessions on web.
      if (kIsWeb) {
        await _firebaseAuth.setPersistence(Persistence.LOCAL);
      }

      // FirebaseAuth owns the web redirect. google_sign_in is only needed by
      // the native credential flow.
      if (!kIsWeb) {
        _googleSignIn = GoogleSignIn();
      }

      if (kIsWeb) {
        try {
          final redirectResult = await _firebaseAuth.getRedirectResult();
          if (redirectResult.user != null) {
            SecureLogger.authEvent('Google Sign-In redirect successful');
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(StorageKeys.isAuthenticated, true);
            await prefs.remove(StorageKeys.isGuest);
          } else {
            SecureLogger.debug('AUTH', 'No redirect result found');
          }
        } catch (e) {
          final error = _friendlyAuthError(e);
          _pendingAuthError = error;
          _authErrorController.add(null);
          SecureLogger.warning('AUTH', 'Redirect sign-in failed', {
            'message': error.message,
          });
        }
      }

      // Sync prefs if Firebase already has a user (e.g. restored from persistence)
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.isGuest);

      if (currentUser != null) {
        SecureLogger.info('AUTH', 'Current user found during initialization');
        await prefs.setBool(StorageKeys.isAuthenticated, true);
      } else {
        SecureLogger.debug(
          'AUTH',
          'No current user found during initialization',
        );
        // Don't clear is_authenticated here: on web the session is restored
        // after startup, so currentUser can be null for a moment.
      }

      // Stamps shipped logs with the app's user id, never the Firebase UID.
      RemoteLogSink().setUserId(userDocId);
      await _authSub?.cancel();
      _authSub = authStateChanges.listen((user) {
        RemoteLogSink().setUserId(docIdFor(user));
      });
    } catch (e) {
      SecureLogger.error('AUTH', 'Failed to initialize AuthService', e);
      rethrow;
    }
  }

  AuthFlowException _friendlyAuthError(Object error) {
    if (error is AuthFlowException) return error;
    if (error is FirebaseAuthException) {
      return switch (error.code) {
        'network-request-failed' => const AuthFlowException(
          'Network error. Check your connection and try again.',
        ),
        'unauthorized-domain' => const AuthFlowException(
          "Sign-in isn't set up for this web address. Open tabulr.net and try again.",
        ),
        'too-many-requests' => const AuthFlowException(
          'Too many sign-in attempts. Wait a moment and try again.',
        ),
        _ => AuthFlowException(
          error.message ?? 'Google sign-in failed. Please try again.',
        ),
      };
    }
    final text = error.toString().toLowerCase();
    if (text.contains('network')) {
      return const AuthFlowException(
        'Network error. Check your connection and try again.',
      );
    }
    return const AuthFlowException('Google sign-in failed. Please try again.');
  }

  Future<AuthSignInResult> signInWithGoogle() async {
    try {
      await initialize();
      if (kIsWeb) {
        final GoogleAuthProvider googleProvider = GoogleAuthProvider();
        googleProvider.addScope('email');
        googleProvider.addScope('profile');
        googleProvider.setCustomParameters({'prompt': 'select_account'});

        // Redirect sign-in only works when the auth domain is this page's host,
        // so use a popup elsewhere. Run local wasm with
        // --no-cross-origin-isolation or the popup breaks too.
        if (!webAuthUsesRedirect(
          _firebaseAuth.app.options.authDomain,
          Uri.base.host,
        )) {
          SecureLogger.info('AUTH', 'Starting Google Sign-In popup');
          final credential = await _firebaseAuth.signInWithPopup(
            googleProvider,
          );
          if (credential.user == null) return AuthSignInResult.cancelled;
          final prefs = await SharedPreferences.getInstance();
          await prefs.setBool(StorageKeys.isAuthenticated, true);
          await prefs.remove(StorageKeys.isGuest);
          return AuthSignInResult.signedIn;
        }

        // Redirect returns to this route and is completed by
        // getRedirectResult() during initialize().
        SecureLogger.info('AUTH', 'Starting Google Sign-In redirect');
        await _firebaseAuth.signInWithRedirect(googleProvider);
        return AuthSignInResult.redirecting;
      } else {
        // Mobile authentication
        final GoogleSignInAccount? googleUser = await _googleSignIn.signIn();
        if (googleUser == null) {
          return AuthSignInResult.cancelled;
        }

        final GoogleSignInAuthentication googleAuth =
            await googleUser.authentication;
        final credential = GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        );

        final userCredential = await _firebaseAuth.signInWithCredential(
          credential,
        );

        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(StorageKeys.isAuthenticated, true);
        await prefs.remove(StorageKeys.isGuest);

        return userCredential.user == null
            ? AuthSignInResult.cancelled
            : AuthSignInResult.signedIn;
      }
    } catch (e) {
      if (e is FirebaseAuthException &&
          (e.code == 'popup-closed-by-user' ||
              e.code == 'cancelled-popup-request')) {
        return AuthSignInResult.cancelled;
      }
      SecureLogger.error('AUTH', 'Failed to sign in with Google', e);
      throw _friendlyAuthError(e);
    }
  }

  Future<void> signInAsGuest() async {
    try {
      // Set session-only guest mode (not persisted across app restarts)
      _isCurrentlyGuest = true;

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.isAuthenticated);
      await prefs.remove(StorageKeys.isGuest);

      // Notify listeners that auth method has been chosen
      _authStateController.add(true);

      SecureLogger.authEvent('Guest mode activated');
    } catch (e) {
      _isCurrentlyGuest = false;
      SecureLogger.error('AUTH', 'Failed to set guest mode', e);
      rethrow;
    }
  }

  /// Clears what the interface remembers about the account. Set in main.dart,
  /// so this service doesn't depend on widgets.
  static void Function()? onSignedOut;

  Future<void> signOut() async {
    _isCurrentlyGuest = false;

    // Google provider cleanup must not prevent the authoritative Firebase
    // session from being terminated.
    if (!kIsWeb) {
      try {
        await _googleSignIn.signOut();
      } catch (error) {
        SecureLogger.warning('AUTH', 'Google provider sign-out failed', {
          'error': error.toString(),
        });
      }
    }

    try {
      await _firebaseAuth.signOut();
    } catch (error) {
      SecureLogger.error('AUTH', 'Firebase sign-out failed', error);
      throw const AuthFlowException(
        'Could not sign out. Check your connection and try again.',
      );
    }

    await forgetAccount();
    // Notify auth method chosen listeners after clearing guest mode
    _authStateController.add(false);
    SecureLogger.authEvent('User signed out successfully');
  }

  /// Clears what this tab holds of the account that just signed out, here or in
  /// another tab.
  Future<void> forgetAccount() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.isAuthenticated);
      await prefs.remove(StorageKeys.isGuest);
      for (final key in prefs.getKeys().toList()) {
        if (key.startsWith(StorageKeys.cgpaDraftPrefix) ||
            key.startsWith(StorageKeys.cgpaTargetPrefix)) {
          await prefs.remove(key);
        }
      }
      // Seating plans and staff details that only signed-in accounts may read.
      await LocalCacheService().invalidateAll();

      // These singletons would otherwise carry over to the next account.
      onSignedOut?.call();
      await UserSettingsService().clearSettings();
    } catch (error) {
      // Firebase is already signed out. Cleanup can be retried on next launch,
      // so do not misreport the completed sign-out as a session failure.
      SecureLogger.error('AUTH', 'Post-sign-out cleanup failed', error);
    }
  }

  Future<bool> isGuestMode() async {
    return _isCurrentlyGuest;
  }

  String? get userEmail => currentUser?.email;
  String? get userName => currentUser?.displayName;
  String? get userPhotoUrl => currentUser?.photoURL;

  NetworkImage? _cachedPhotoImage;
  String? _cachedPhotoUrl;

  NetworkImage? get userPhotoImage {
    final url = userPhotoUrl;
    if (url == null) return null;
    if (_cachedPhotoUrl != url) {
      _cachedPhotoUrl = url;
      _cachedPhotoImage = NetworkImage(url);
    }
    return _cachedPhotoImage;
  }

  /// The users/{id} document for the signed-in account: the BITS id, or
  /// `ext_<firebase uid>`. Mirrors userDocId() in firestore.rules. Use
  /// [bitsDocId] for BITS-only features.
  String? get userDocId => docIdFor(currentUser);

  /// The BITS id, or null for a non-BITS account: shared, campus-wide
  /// features (announcements, reputation) key on it.
  String? get bitsDocId => deriveUserDocId(currentUser?.email);

  bool get isBitsAccount => bitsDocId != null;

  static String? docIdFor(User? user) {
    if (user == null) return null;
    return deriveUserDocId(user.email) ?? 'ext_${user.uid}';
  }

  static String? deriveUserDocId(String? email) {
    if (email == null || !email.contains('@')) return null;
    final atIdx = email.indexOf('@');
    final username = email.substring(0, atIdx);
    final domain = email.substring(atIdx + 1).toLowerCase();

    if (domain == 'hyderabad.bits-pilani.ac.in') return '${username}H';
    if (domain == 'pilani.bits-pilani.ac.in') return '${username}P';
    if (domain == 'goa.bits-pilani.ac.in') return '${username}G';
    if (domain == 'dubai.bits-pilani.ac.in') return '${username}D';
    return null;
  }

  Future<bool> isValidAuthState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final isAuthenticated =
          prefs.getBool(StorageKeys.isAuthenticated) ?? false;
      return isAuthenticated;
    } catch (e) {
      SecureLogger.error('AUTH', 'Failed to check auth state', e);
      return false;
    }
  }

  Future<void> clearAuthData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.isAuthenticated);
      await prefs.remove(StorageKeys.isGuest);
    } catch (e) {
      SecureLogger.error('AUTH', 'Failed to clear auth data', e);
    }
  }
}

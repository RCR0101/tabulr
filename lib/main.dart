import 'services/core/plan_journal.dart';
import 'services/data/student_plan_sync.dart';
import 'widgets/common/app_toast.dart';
import 'widgets/common/on_screen_focus.dart';
import 'widgets/timetable/course_colour_scope.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart'
    show PlatformDispatcher, kDebugMode, kIsWeb;
import 'utils/web_utils.dart' as web_utils;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'firebase_options.dart';
import 'screens/auth_screen.dart';
import 'screens/home_screen.dart';
import 'screens/maintenance_screen.dart';
import 'widgets/command_palette.dart';
import 'widgets/tutorial_service.dart';
import 'widgets/common/shimmer_loading.dart';
import 'widgets/app_shell.dart';
import 'services/data/auth_service.dart';
import 'services/data/firebase_bootstrap_options.dart';
import 'services/ui/theme_service.dart' as theme_service;
import 'services/data/campus_service.dart';
import 'services/data/courses_master_service.dart';
import 'services/data/profile_service.dart';
import 'services/data/server_reads.dart';
import 'services/ui/page_leave_warning_service.dart';
import 'services/data/config_service.dart';
import 'services/data/user_settings_service.dart';
import 'models/user_settings.dart' as user_settings;
import 'services/data/acad_drives_service.dart';
import 'services/data/course_data_service.dart';
import 'services/data/academic_calendar_service.dart';
import 'services/data/course_history_service.dart';
import 'services/data/exam_seating_service.dart';
import 'services/data/minor_service.dart';
import 'services/data/professor_service.dart';
import 'services/data/admin_service.dart';
import 'services/data/registration_access.dart';
import 'services/data/student_features.dart';
import 'services/ui/secure_logger.dart';
import 'services/ui/performance_monitor.dart';
import 'services/ui/remote_log_sink.dart';
import 'utils/app_routes.dart';
import 'utils/app_scroll_behavior.dart';
import 'utils/design_constants.dart';
import 'utils/e2e_backend.dart';

// On the web, errors in async code never reach PlatformDispatcher.onError. Only
// a zone around the whole app sees them.
void main() => runZonedGuarded(_start, (error, stack) {
      SecureLogger.crash(error, stack);
      // Still shown in the browser console, which the browser tests watch.
      Zone.root.handleUncaughtError(error, stack);
    });

Future<void> _start() async {
  // Download, compile and engine boot before any Dart runs, which
  // total_startup cannot see because it starts here.
  final bootToMain = web_utils.msSinceNavigationStart();
  final totalStopwatch = Stopwatch()..start();
  WidgetsFlutterBinding.ensureInitialized();

  // The logger Worker wants this key with every batch. Supplied at
  // build time via --dart-define=LOGGER_API_KEY=... so it stays out of source.
  const loggerApiKey = String.fromEnvironment('LOGGER_API_KEY');
  final loggerKey = loggerApiKey.isEmpty ? null : loggerApiKey;

  PerformanceMonitor().initialize(
    enabled: !kDebugMode && !kE2e,
    apiKey: loggerKey,
  );
  // Ship app and audit logs to the logger worker. Release-only and warning+, to
  // keep its writes low.
  RemoteLogSink().initialize(
    // The test build has no key, so nothing it sends is stored.
    enabled: !kDebugMode,
    minLevelIndex: 2,
    apiKey: loggerKey,
  );
  _logCrashes();
  if (kIsWeb) {
    SecureLogger.performance(
      'boot_to_main',
      Duration(milliseconds: bootToMain.round()),
    );
  }

  await SecureLogger.measureAsync(
    'firebase_init',
    () {
      final options = resolveFirebaseOptions(
        DefaultFirebaseOptions.currentPlatform,
        isWeb: kIsWeb,
      );
      return Firebase.initializeApp(
        options: kE2e ? options.copyWith(projectId: e2eProjectId) : options,
      );
    },
  );
  if (kE2e) await connectE2eBackend();

  // Web keeps Firestore's cache in memory (see web/index.html): a cache shared
  // between tabs breaks sign-in and crashes other tabs (assertion b815).
  if (!kIsWeb) {
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: 40 * 1024 * 1024,
    );
  }

  await SecureLogger.measureAsync(
    'local_init',
    () => Future.wait([
      CampusService.initializeCampus().catchError((e) {
        SecureLogger.error('STARTUP', 'Failed to initialize campus', e);
      }),
      theme_service.ThemeService().initialize().catchError((e) {
        SecureLogger.error('STARTUP', 'Failed to initialize theme', e);
      }),
    ]),
  );

  if (kIsWeb) {
    web_utils.usePathUrlStrategy();
    // Read once, here, while Uri.base is still the URL the user arrived on.
    if (Uri.base.path == '/free-slots') {
      AppRoutes.pendingAvailability = Uri.base.queryParameters['availability'];
    }
    AppRoutes.pendingShareCode = AppRoutes.shareCodeIn(Uri.base);
  }

  AuthService.onSignedOut = () {
    StudentPlanSync.signOut();
    TutorialService().reset();
    CommandPaletteActions.setSavedTimetables(const []);
    AcadDrivesService().forgetAccount();
    AcademicCalendarService().forgetAccount();
    CourseHistoryService().forgetAccount();
    ExamSeatingService().forgetAccount();
    ProfessorService().forgetAccount();
    MinorService().invalidateCache();
  };
  AuthService().initialize().catchError((e) {
    SecureLogger.error('STARTUP', 'Failed to initialize auth', e);
  });
  CoursesMasterService().loadForCampus().catchError((e) {
    SecureLogger.error('STARTUP', 'Failed to load courses', e);
  });
  final admin = AdminService();
  final access = RegistrationAccess.instance..waitForSettings();
  AuthService().authStateChanges.listen((user) => access.setAccount(user?.uid, user?.email));
  final features = StudentFeatures.instance;
  void updateRole() {
    access.setAdmin(admin.isAdmin);
    features.setAdmin(admin.isAdmin);
  }
  updateRole();
  admin.addListener(updateRole);
  // App-lifetime listener, shared by the dashboard, editors and open checks.
  ConfigService().studentSettings.listen((doc) {
    features.apply(doc.data(), fromCache: doc.metadata.isFromCache);
    access.apply(doc.data(), fromCache: doc.metadata.isFromCache);
  }, onError: (Object error) {
    features.unavailable();
    access.apply({'registration_off': access.registrationOff});
    SecureLogger.error('CONFIG', 'Student settings unavailable', error);
  });

  totalStopwatch.stop();
  SecureLogger.performance('total_startup', totalStopwatch.elapsed);

  runApp(const TimetableMakerApp());
  unawaited(AcadDrivesService().trimSavedFiles());
  // Nearly every visit needs the course list, and one without a saved copy waits
  // a second for it. Asked for now, it is there when a page wants it. That page
  // reports a failure.
  WidgetsBinding.instance.addPostFrameCallback(
    (_) => unawaited(CourseDataService().fetchCourses().then((_) {}, onError: (_) {})),
  );
}

/// Crashes in release builds only reach the browser console otherwise.
void _logCrashes() {
  final present = FlutterError.onError;
  FlutterError.onError = (details) {
    present?.call(details);
    // A profile picture that didn't load is not a crash.
    if (details.library == 'image resource service') return;
    SecureLogger.crash(details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    SecureLogger.crash(error, stack);
    return false;
  };
  // Left by web/index.html when the last visit died before Dart started.
  final failedBoot = web_utils.takeLocalStorageItem('boot_error');
  if (failedBoot != null) {
    SecureLogger.error('BOOT', 'An earlier start failed', null, null,
        {'boot_error': failedBoot});
  }
}

class TimetableMakerApp extends StatefulWidget {
  const TimetableMakerApp({super.key});

  @override
  State<TimetableMakerApp> createState() => _TimetableMakerAppState();
}

class _TimetableMakerAppState extends State<TimetableMakerApp> {
  /// Built once and handed to the router delegate, which outlives the theme
  /// rebuilds this widget goes through.
  final _focusOrder = OnScreenFocus();
  late final Widget _home = const MaintenanceGate(child: AuthWrapper());

  late final _accounts = AuthService().authStateChanges;
  String? _lastBootColors;

  void _persistBootColors(ThemeData effective) {
    if (!kIsWeb) return;
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
    final bg = hex(effective.scaffoldBackgroundColor);
    final fg = hex(effective.colorScheme.onSurface);
    final accent = hex(effective.colorScheme.primary);
    final combined = '$bg|$fg|$accent';
    if (combined == _lastBootColors) return;
    _lastBootColors = combined;
    web_utils.setThemeColor(bg);
    web_utils.setLocalStorageItem('tabulr_boot_bg', bg);
    web_utils.setLocalStorageItem('tabulr_boot_fg', fg);
    web_utils.setLocalStorageItem('tabulr_boot_accent', accent);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: theme_service.ThemeService(),
      builder: (context, child) {
        final themeService = theme_service.ThemeService();
        final light = themeService.getLightThemeData(themeService.currentTheme);
        final dark = themeService.getDarkThemeData(themeService.currentTheme);
        final isDark = switch (themeService.currentThemeMode) {
          ThemeMode.dark => true,
          ThemeMode.light => false,
          ThemeMode.system =>
            MediaQuery.platformBrightnessOf(context) == Brightness.dark,
        };
        _persistBootColors(isDark ? dark : light);
        // .router puts the web engine in multi-entry history, so Back works.
        // See [AppRouterDelegate].
        return MaterialApp.router(
          title: 'Tabulr',
          builder: (context, child) => StreamBuilder(
            stream: _accounts,
            builder: (_, _) => StreamBuilder(
              stream: CampusService.campusChangeStream,
              builder: (_, _) => CourseColourScope(
                store: StudentStore.current(),
                child: FocusTraversalGroup(policy: _focusOrder, child: child!),
              ),
            ),
          ),
          theme: light,
          darkTheme: dark,
          themeMode: themeService.currentThemeMode,
          themeAnimationDuration: AppDesign.motionStandard,
          themeAnimationCurve: AppDesign.curveStandard,
          routeInformationParser: const AppRouteInformationParser(),
          routerDelegate: AppRoutes.delegateFor(_home),
          scrollBehavior: const AppScrollBehavior(),
          debugShowCheckedModeBanner: false,
        );
      },
    );
  }
}

/// Shows the [MaintenanceScreen] while `reference/app_config.maintenance` is
/// true. firestore.rules enforces it separately on the server.
class MaintenanceGate extends StatefulWidget {
  final Widget child;
  const MaintenanceGate({super.key, required this.child});

  @override
  State<MaintenanceGate> createState() => _MaintenanceGateState();
}

class _MaintenanceGateState extends State<MaintenanceGate> {
  @override
  void initState() {
    super.initState();
    ConfigService()
        .loadSemesterDates()
        .then((_) {
          if (mounted) setState(() {});
        })
        .catchError((e) {
          SecureLogger.error('STARTUP', 'Failed to load app config', e);
        });
  }

  @override
  Widget build(BuildContext context) {
    final config = ConfigService();
    if (!config.isMaintenance) return widget.child;

    return MaintenanceScreen(
      message: config.maintenanceMessage,
      onRetry: () async {
        await config.reloadAppConfig();
        if (mounted) setState(() {});
        return !config.isMaintenance;
      },
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  final AuthService _authService = AuthService();
  late StreamSubscription<bool> _authMethodSubscription;
  StreamSubscription<dynamic>? _authSub;
  Timer? _authRestoreTimer;
  bool _authReady = false;

  /// Whose settings are loaded. Another account has its own theme and
  /// tutorials.
  String? _syncedUid;
  bool _wasPreviouslyAuthenticated = false;

  /// Changing it rebuilds every page, so ones that failed to load start over.
  int _epoch = 0;

  Future<void> _onRecovered() async {
    final epoch = _epoch;
    unawaited(StudentPlanSync.current()?.resume());
    if (PageLeaveWarningService().hasUnsavedChanges) return;
    await Future.wait([
      // It counts as loaded even when only the saved copy could be read.
      ConfigService().loadSemesterDates(force: true),
      CoursesMasterService().ready(),
      _syncThemeFromFirestore(),
      ProfileService().load(),
    ]);
    // A pop-up belongs to the page that opened it. With that page replaced, its
    // buttons do nothing.
    while (mounted && Navigator.of(context).canPop()) {
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    if (mounted && epoch == _epoch && !PageLeaveWarningService().hasUnsavedChanges) {
      setState(() => _epoch++);
    }
  }

  /// Here rather than in the signed-in app, or guests are never told anything.
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppToast.init(context);
  }

  @override
  void initState() {
    super.initState();
    ConnectionWatch.recovered.addListener(_onRecovered);
    _initAuth();
    _authMethodSubscription = _authService.authMethodChosenStream.listen((_) {
      if (mounted) setState(() {});
    });
  }

  /// The pages open over the shell are the last account's: its timetable, its
  /// profile. Without this they stay on screen for whoever is next.
  void _closePages() =>
      AppRoutes.navigatorKey.currentState?.popUntil((r) => r.isFirst);

  Future<void> _initAuth() async {
    final wasAuth = await _authService.isValidAuthState();
    if (!mounted) return;
    setState(() => _wasPreviouslyAuthenticated = wasAuth);

    _authSub = _authService.authStateChanges.listen((user) {
      if (user != null) {
        _authRestoreTimer?.cancel();
        _authReady = true;
        if (_syncedUid != user.uid) {
          if (_syncedUid != null) _closePages();
          _syncedUid = user.uid;
          unawaited(StudentPlanSync.current()?.resume());
          _syncThemeFromFirestore();
        }
        if (mounted) setState(() {});
      } else if (!_wasPreviouslyAuthenticated || _syncedUid != null) {
        // Another tab may have signed out, so this one still holds the account.
        StudentPlanSync.signOut();
        if (_syncedUid != null) {
          _closePages();
          unawaited(_authService.forgetAccount());
        }
        _wasPreviouslyAuthenticated = false;
        // Signing out drops the cached settings, so the next sign-in has to
        // reload them even when it is the same account coming back.
        _syncedUid = null;
        _authReady = true;
        if (mounted) setState(() {});
      } else {
        // Give web persistence a moment to restore, but don't wait for a second
        // null event: an expired session may only emit once.
        _wasPreviouslyAuthenticated = false;
        _authRestoreTimer?.cancel();
        _authRestoreTimer = Timer(const Duration(seconds: 1), () {
          if (!mounted || _authService.isAuthenticated) return;
          _syncedUid = null;
          _authReady = true;
          unawaited(_authService.clearAuthData());
          setState(() {});
        });
      }
    });
  }

  Future<void> _syncThemeFromFirestore() async {
    final userSettingsService = UserSettingsService();
    await userSettingsService.initializeSettings(force: true);
    final settings = userSettingsService.userSettings;
    // Defaults standing in for settings that didn't load must not replace the
    // theme. Guests keep theirs on the device.
    if (settings != null &&
        _authService.isAuthenticated &&
        userSettingsService.isReady) {
      final themeService = theme_service.ThemeService();
      await themeService.setTheme(settings.themeVariant, themes: settings.savedThemes);
      final flutterMode = switch (settings.themeMode) {
        user_settings.AppThemeMode.light => ThemeMode.light,
        user_settings.AppThemeMode.dark => ThemeMode.dark,
        user_settings.AppThemeMode.system => ThemeMode.system,
      };
      await themeService.setThemeMode(flutterMode);
    }
  }

  @override
  void dispose() {
    ConnectionWatch.recovered.removeListener(_onRecovered);
    _authRestoreTimer?.cancel();
    _authMethodSubscription.cancel();
    _authSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_authService.isAuthenticated) {
      return AppShell(key: ValueKey(_epoch));
    }

    if (_authService.isGuest) {
      return HomeScreen(key: ValueKey(_epoch));
    }

    if (!_authReady) {
      return const Scaffold(body: TimetableListSkeleton());
    }

    return const AuthScreen();
  }
}

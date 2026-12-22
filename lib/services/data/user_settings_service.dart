import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../../models/user_settings.dart';
import '../../models/timetable_display.dart';
import 'auth_service.dart';
import '../ui/theme_service.dart' as theme_service;
import '../ui/secure_logger.dart';
import '../../constants/app_constants.dart';

class UserSettingsService extends ChangeNotifier {
  static final UserSettingsService _instance = UserSettingsService._internal();
  factory UserSettingsService() => _instance;
  UserSettingsService._internal();

  final AuthService _authService = AuthService();

  /// Resolved per use, not in a field: this service is a singleton that widgets
  /// construct while building, and `FirebaseFirestore.instance` throws outright
  /// when no app is initialised — which took down every widget that touched it.
  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  UserSettings? _userSettings;
  bool _isLoading = false;
  bool _initialized = false;

  UserSettings? get userSettings => _userSettings;
  bool get isLoading => _isLoading;

  /// True once the settings in memory belong to whoever is signed in — not the
  /// guest defaults startup loads while auth is still restoring.
  ///
  /// Anything reading a "have they seen this?" flag has to wait for this.
  /// Treating "not loaded yet" as "not seen" replays the tutorial, and the
  /// completion it then writes saves those guest defaults over the real
  /// settings — so it replays again on the next launch, and the launch after.
  bool get isReady {
    final settings = _userSettings;
    if (settings == null) return false;
    final userId = _authService.userDocId;
    return userId == null || settings.userId == userId;
  }

  Future<void>? _initInflight;
  String? _initInflightFor;

  /// Single-flight per account. Every setter loads settings first when none
  /// are loaded, so two marks made before the first load (a tour skipped
  /// while settings were still loading) each started a load; the second load
  /// landed after the first mark and replaced it, and the save that followed
  /// wrote the settings without it.
  Future<void> initializeSettings({bool force = false}) {
    if (_initialized && !force) return Future.value();
    final who = _authService.userDocId;
    final inflight = _initInflight;
    if (inflight != null && _initInflightFor == who) return inflight;
    late final Future<void> load;
    load = _initializeSettings().whenComplete(() {
      if (identical(_initInflight, load)) _initInflight = null;
    });
    _initInflightFor = who;
    return _initInflight = load;
  }

  Future<void> _initializeSettings() async {
    _isLoading = true;
    notifyListeners();

    try {
      if (_authService.isAuthenticated) {
        // Load from Firestore
        await _loadFromFirestore();
      } else {
        // Load from local storage
        await _loadFromLocalStorage();
      }
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error initializing user settings', e);
      // Fall back to default settings
      _userSettings = UserSettings.defaultSettings('guest');
    }

    _isLoading = false;
    _initialized = true;
    notifyListeners();
  }

  Future<void> _loadFromFirestore() async {
    try {
      final userId = _authService.userDocId;
      if (userId == null) return;

      final doc = await _firestore
          .collection(FirestoreCollections.users).doc(userId).collection(FirestoreCollections.settings).doc(FirestoreCollections.preferences)
          .get();
      if (doc.exists && doc.data() != null) {
        // Stamped with the account that just loaded it: a document written
        // during the guest window carries userId 'guest', and [isReady] would
        // otherwise read it as somebody else's forever.
        _userSettings = UserSettings.fromJson(doc.data()!).copyWith(userId: userId);
      } else {
        _userSettings = UserSettings.defaultSettings(userId);
        await _saveToFirestore();
      }
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error loading settings from Firestore', e);
      // Stamped 'guest', not the account: these are stand-ins for settings that
      // could not be read, and [_saveToFirestore] must refuse to write them
      // over the real ones. [isReady] stays false, so the next change reloads.
      _userSettings = UserSettings.defaultSettings('guest');
    }
  }

  // Load settings from local storage
  Future<void> _loadFromLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settingsJson = prefs.getString(StorageKeys.userSettings);
      
      if (settingsJson != null) {
        final settingsMap = jsonDecode(settingsJson) as Map<String, dynamic>;
        _userSettings = UserSettings.fromJson(settingsMap);
      } else {
        // Create default settings
        _userSettings = UserSettings.defaultSettings('guest');
        await _saveToLocalStorage();
      }
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error loading settings from local storage', e);
      _userSettings = UserSettings.defaultSettings('guest');
    }
  }

  // Save settings to Firestore
  Future<void> _saveToFirestore() async {
    if (_userSettings == null) return;

    try {
      final userId = _authService.userDocId;
      if (userId == null) return;

      // Guest defaults loaded before auth restored are not this account's
      // settings. Writing them here is what silently erased the completed
      // tutorials, the theme and every other flag mid-session.
      if (_userSettings!.userId != userId) {
        SecureLogger.warning('USER_SETTINGS',
            'Refused to save settings loaded for another user');
        return;
      }

      await _firestore
          .collection(FirestoreCollections.users).doc(userId).collection(FirestoreCollections.settings).doc(FirestoreCollections.preferences)
          .set(_userSettings!.toJson());

    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error saving settings to Firestore', e);
      // Fall back to local storage
      await _saveToLocalStorage();
    }
  }

  // Save settings to local storage
  Future<void> _saveToLocalStorage() async {
    if (_userSettings == null) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final settingsJson = jsonEncode(_userSettings!.toJson());
      await prefs.setString(StorageKeys.userSettings, settingsJson);
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error saving settings to local storage', e);
    }
  }

  // Update theme mode
  Future<void> updateThemeMode(AppThemeMode themeMode) async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(themeMode: themeMode);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Update theme variant
  Future<void> updateThemeVariant(theme_service.AppTheme themeVariant) async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(themeVariant: themeVariant);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Update timetable list sort order
  Future<void> updateSortOrder(TimetableListSortOrder sortOrder) async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(sortOrder: sortOrder);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Update custom timetable order
  Future<void> updateCustomTimetableOrder(List<String> order) async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) return;

    _userSettings = _userSettings!.copyWith(
      customTimetableOrder: order,
      sortOrder: TimetableListSortOrder.custom,
    );
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Update dont show bottom disclaimer setting
  Future<void> updateDontShowBottomDisclaimer(bool dontShow) async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(dontShowBottomDisclaimer: dontShow);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Reset disclaimer setting (useful for testing)
  Future<void> resetDisclaimerSetting() async {
    await updateDontShowBottomDisclaimer(false);
  }

  // Update dont show top announcement setting
  Future<void> updateDontShowTopUpdated() async {
    // Ensure settings are initialized
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(dontShowTopUpdated: DateTime.now());
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Reset top announcement setting (useful for testing)
  Future<void> resetTopAnnouncementSetting() async {
    if (!isReady) {
      await initializeSettings(force: true);
    }
    
    if (_userSettings == null) {
      return;
    }

    _userSettings = _userSettings!.copyWith(dontShowTopUpdated: null);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  Future<void> markTutorialCompleted(String section) async {
    // Not just null: guest defaults would drop every flag already recorded
    // against the account when this saves.
    if (!isReady) {
      await initializeSettings(force: true);
    }
    if (_userSettings == null) return;

    final updated = {..._userSettings!.completedTutorials, section};
    _userSettings = _userSettings!.copyWith(completedTutorials: updated);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  bool isTutorialCompleted(String section) {
    return _userSettings?.completedTutorials.contains(section) ?? false;
  }

  Future<void> toggleAcadDriveBookmark(String fileId) async {
    if (!isReady) {
      await initializeSettings(force: true);
    }
    if (_userSettings == null) return;

    final bookmarks = {..._userSettings!.acadDriveBookmarks};
    if (bookmarks.contains(fileId)) {
      bookmarks.remove(fileId);
    } else {
      bookmarks.add(fileId);
    }
    _userSettings = _userSettings!.copyWith(acadDriveBookmarks: bookmarks);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  bool isAcadDriveBookmarked(String fileId) {
    return _userSettings?.acadDriveBookmarks.contains(fileId) ?? false;
  }

  Set<String> get acadDriveBookmarks => _userSettings?.acadDriveBookmarks ?? const {};

  Future<void> toggleStarredCourse(String courseCode) async {
    if (!isReady) {
      await initializeSettings(force: true);
    }
    if (_userSettings == null) return;

    final starred = {..._userSettings!.starredCourses};
    if (starred.contains(courseCode)) {
      starred.remove(courseCode);
    } else {
      starred.add(courseCode);
    }
    _userSettings = _userSettings!.copyWith(starredCourses: starred);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  bool isStarredCourse(String courseCode) {
    return _userSettings?.starredCourses.contains(courseCode) ?? false;
  }

  Set<String> get starredCourses => _userSettings?.starredCourses ?? const {};

  // Update timetable-specific settings
  Future<void> updateTimetableSettings(
    String timetableId,
    TimetableSize? size,
    TimetableLayout? layout, {
    TimetableLayout? phoneLayout,
  }) async {
    if (_userSettings == null) return;

    final currentSettings = _userSettings!.getTimetableSettings(timetableId);
    final newSettings = currentSettings.copyWith(
      size: size,
      layout: layout,
      phoneLayout: phoneLayout,
    );

    _userSettings = _userSettings!.updateTimetableSettings(timetableId, newSettings);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Remove timetable settings when timetable is deleted
  Future<void> removeTimetableSettings(String timetableId) async {
    if (_userSettings == null) return;

    _userSettings = _userSettings!.removeTimetableSettings(timetableId);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  // Get theme mode
  AppThemeMode get themeMode => _userSettings?.themeMode ?? AppThemeMode.system;

  // Get theme variant
  theme_service.AppTheme get themeVariant => _userSettings?.themeVariant ?? theme_service.AppTheme.githubDark;

  // Get sort order
  TimetableListSortOrder get sortOrder => _userSettings?.sortOrder ?? TimetableListSortOrder.dateModifiedDesc;

  // Get custom timetable order
  List<String> get customTimetableOrder => _userSettings?.customTimetableOrder ?? [];
  
  // Get dont show bottom disclaimer setting
  bool get dontShowBottomDisclaimer => _userSettings?.dontShowBottomDisclaimer ?? false;
  
  // Get dont show top announcement dismissal time
  DateTime? get dontShowTopUpdated => _userSettings?.dontShowTopUpdated;

  // Get timetable settings
  TimetableSettings getTimetableSettings(String timetableId) {
    return _userSettings?.getTimetableSettings(timetableId) ?? TimetableSettings.defaultSettings();
  }

  // Get timetable size for specific timetable
  /// Whether the credit-basis notice still needs showing on [timetableId].
  bool showsCreditBasisNotice(String timetableId) =>
      !getTimetableSettings(timetableId).creditBasisNoticeDismissed;

  Future<void> dismissCreditBasisNotice(String timetableId) async {
    if (_userSettings == null) return;
    final updated = getTimetableSettings(timetableId)
        .copyWith(creditBasisNoticeDismissed: true);
    _userSettings = _userSettings!.updateTimetableSettings(timetableId, updated);
    notifyListeners();
    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  TimetableSize getTimetableSize(String timetableId) {
    return getTimetableSettings(timetableId).size;
  }

  // Get timetable layout for specific timetable
  /// On a [phone] that is the day view, unless they picked another there or
  /// already read this timetable as a list.
  TimetableLayout getTimetableLayout(String timetableId, {bool phone = false}) {
    final settings = getTimetableSettings(timetableId);
    if (!phone) return settings.layout;
    return settings.phoneLayout ??
        (settings.layout == TimetableLayout.agenda
            ? TimetableLayout.agenda
            : TimetableLayout.day);
  }

  // Migrate from old preferences service if needed
  Future<void> migrateFromOldPreferences() async {
    // This can be implemented to migrate existing preferences
    // from the old PreferencesService to the new UserSettingsService
    // Migration from old preferences not implemented yet
  }

  // Clear all settings (useful for logout)
  Future<void> clearSettings() async {
    _userSettings = null;
    // Without this every later initializeSettings() returns early on the stale
    // flag and leaves _userSettings null — so the next account reads defaults
    // (no tutorials completed, default theme) instead of its own settings.
    _initialized = false;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.userSettings);
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error clearing local settings', e);
    }
    
    notifyListeners();
  }

  // Handle user authentication state changes
  Future<void> onAuthStateChanged(bool isAuthenticated, String? userId) async {
    if (isAuthenticated && userId != null) {
      // User logged in - migrate local settings to Firestore if they exist
      final localSettings = _userSettings;
      await _loadFromFirestore();
      
      // If we had local settings and no Firestore settings, migrate them
      if (localSettings != null && _userSettings?.userId == userId) {
        _userSettings = localSettings.copyWith(userId: userId);
        await _saveToFirestore();
      }
    } else {
      // User logged out - clear and load guest settings
      await clearSettings();
      await _loadFromLocalStorage();
    }
  }
}
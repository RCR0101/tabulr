import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import '../../models/user_settings.dart';
import '../../models/timetable_display.dart';
import 'auth_service.dart';
import '../ui/theme_service.dart' as theme_service;
import '../ui/secure_logger.dart';
import '../ui/toast_service.dart';
import '../../constants/app_constants.dart';
import 'server_reads.dart';

class UserSettingsService extends ChangeNotifier {
  static final UserSettingsService _instance = UserSettingsService._internal();
  factory UserSettingsService() => _instance;
  UserSettingsService._internal();

  final AuthService _authService = AuthService();

  /// Resolved on use: `FirebaseFirestore.instance` throws before Firebase is
  /// up.
  FirebaseFirestore get _firestore => firestoreForTest ?? FirebaseFirestore.instance;

  @visibleForTesting
  FirebaseFirestore? firestoreForTest;

  UserSettings? _userSettings;

  /// The settings as last read from or sent to the account, and the fields
  /// whose save failed since. Null until the account has a document.
  Map<String, dynamic>? _sent;
  final Set<String> _unsaved = {};

  bool _isLoading = false;
  bool _initialized = false;

  UserSettings? get userSettings => _userSettings;
  bool get isLoading => _isLoading;

  /// True once the settings in memory belong to whoever is signed in. Wait for
  /// this before reading any "have they seen this?" flag, or guest defaults get
  /// saved over the real settings.
  bool get isReady {
    final settings = _userSettings;
    if (settings == null) return false;
    final userId = _authService.userDocId;
    return userId == null || settings.userId == userId;
  }

  Future<void>? _initInflight;
  String? _initInflightFor;

  /// Single-flight per account: a second load would overwrite changes made
  /// after the first.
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
        await _loadFromFirestore();
      } else {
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
          .read();
      if (doc.exists && doc.data() != null) {
        // Stamped with this account: one saved during the guest window says
        // 'guest', and [isReady] would never accept it.
        final stored = UserSettings.fromJson(doc.data()!);
        _sent = stored.toJson();
        _unsaved.clear();
        _userSettings = stored.copyWith(userId: userId);
      } else {
        _sent = null;
        _userSettings = UserSettings.defaultSettings(userId);
        await _saveToFirestore();
      }
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error loading settings from Firestore', e);
      // Stamped 'guest' so [_saveToFirestore] won't write these over the real
      // settings.
      _userSettings = UserSettings.defaultSettings('guest');
    }
  }

  Future<void> _loadFromLocalStorage() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final settingsJson = prefs.getString(StorageKeys.userSettings);
      
      if (settingsJson != null) {
        final settingsMap = jsonDecode(settingsJson) as Map<String, dynamic>;
        _userSettings = UserSettings.fromJson(settingsMap);
      } else {
        _userSettings = UserSettings.defaultSettings('guest');
        await _saveToLocalStorage();
      }
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error loading settings from local storage', e);
      _userSettings = UserSettings.defaultSettings('guest');
    }
  }

  /// Writes only the fields that changed here: another device may have changed
  /// the rest since this one loaded them.
  Future<void> _saveToFirestore() async {
    if (_userSettings == null) return;

    final owner = _userSettings!.userId;
    final before = _sent;
    var changed = <String>{};
    try {
      final userId = _authService.userDocId;
      if (userId == null) return;

      // Guest defaults must not overwrite this account's settings.
      if (_userSettings!.userId != userId) {
        SecureLogger.warning('USER_SETTINGS',
            'Refused to save settings loaded for another user');
        return;
      }

      final json = _userSettings!.toJson();
      final ref = _firestore
          .collection(FirestoreCollections.users).doc(userId).collection(FirestoreCollections.settings).doc(FirestoreCollections.preferences);
      if (before != null) {
        changed = {
          ..._unsaved,
          for (final key in {...before.keys, ...json.keys})
            if (jsonEncode(before[key]) != jsonEncode(json[key])) key,
        };
      }
      // Before the write, so a change made while it runs is compared with this.
      _sent = json;
      _unsaved.clear();
      if (before != null && changed.isEmpty) return;
      await (before == null
              ? ref.set(json)
              : ref.update({
                  for (final key in changed)
                    key: json.containsKey(key) ? json[key] : FieldValue.delete(),
                }))
          .timeout(AppDurations.saveTimeout);

    } catch (e) {
      if (_userSettings?.userId != owner) {
        // Another account since: this failure says nothing about its settings.
      } else if (before == null ||
          (e is FirebaseException && e.code == 'not-found')) {
        _sent = null;
      } else {
        _unsaved.addAll(changed);
      }
      SecureLogger.error('USER_SETTINGS', 'Error saving settings to Firestore', e);
      // Fall back to local storage
      await _saveToLocalStorage();
    }
  }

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

  Future<void> updateThemeMode(AppThemeMode themeMode) async {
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

  Future<void> updateThemeVariant(theme_service.AppTheme themeVariant) async {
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

  Future<void> updateSortOrder(TimetableListSortOrder sortOrder) async {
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

  Future<void> updateCustomTimetableOrder(List<String> order) async {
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

  Future<void> updateDontShowBottomDisclaimer(bool dontShow) async {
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

  Future<void> resetDisclaimerSetting() async {
    await updateDontShowBottomDisclaimer(false);
  }

  Future<void> updateDontShowTopUpdated() async {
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

  Future<void> toggleAcadDriveBookmark(String fileId) => _change((s) {
    final bookmarks = {...s.acadDriveBookmarks};
    if (!bookmarks.remove(fileId)) bookmarks.add(fileId);
    return s.copyWith(acadDriveBookmarks: bookmarks);
  });

  bool isAcadDriveBookmarked(String fileId) {
    return _userSettings?.acadDriveBookmarks.contains(fileId) ?? false;
  }

  Set<String> get acadDriveBookmarks => _userSettings?.acadDriveBookmarks ?? const {};

  Future<void> toggleStarredCourse(String courseCode) => _change((s) {
    final starred = {...s.starredCourses};
    if (!starred.remove(courseCode)) starred.add(courseCode);
    return s.copyWith(starredCourses: starred);
  });

  bool isStarredCourse(String courseCode) {
    return _userSettings?.starredCourses.contains(courseCode) ?? false;
  }

  Set<String> get starredCourses => _userSettings?.starredCourses ?? const {};

  Set<String> get electiveShortlist =>
      _userSettings?.electiveShortlist ?? const {};

  Future<void> toggleShortlisted(String courseCode) => _change((s) {
    final list = {...s.electiveShortlist};
    if (!list.remove(courseCode)) list.add(courseCode);
    return s.copyWith(electiveShortlist: list);
  });

  Map<String, List<String>> get electiveBackups =>
      _userSettings?.electiveBackups ?? const {};

  /// What to take if [courseCode] fills up, first choice first. Empty clears.
  Future<void> setElectiveBackups(String courseCode, List<String> backups) =>
      _change((s) => s.copyWith(
        electiveBackups: {
          for (final MapEntry(:key, :value) in s.electiveBackups.entries)
            if (key != courseCode) key: value,
          if (backups.isNotEmpty) courseCode: backups,
        },
      ));

  Future<void> _change(UserSettings Function(UserSettings) change) async {
    if (!isReady) await initializeSettings(force: true);
    final settings = _userSettings;
    if (settings == null) return;
    // The account's settings didn't load, so this could not be saved.
    if (!isReady) {
      ToastService.showError("Couldn't save that. Check your connection and try again.");
      return;
    }
    _userSettings = change(settings);
    notifyListeners();
    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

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

  String get defaultTimetableId => _userSettings?.defaultTimetableId ?? '';

  /// Empty goes back to Tabulr picking.
  Future<void> setDefaultTimetable(String timetableId) async {
    if (!isReady) await initializeSettings(force: true);
    if (_userSettings == null) return;

    _userSettings = _userSettings!.copyWith(defaultTimetableId: timetableId);
    notifyListeners();

    if (_authService.isAuthenticated) {
      await _saveToFirestore();
    } else {
      await _saveToLocalStorage();
    }
  }

  AppThemeMode get themeMode => _userSettings?.themeMode ?? AppThemeMode.system;

  theme_service.AppTheme get themeVariant => _userSettings?.themeVariant ?? theme_service.AppTheme.githubDark;

  TimetableListSortOrder get sortOrder => _userSettings?.sortOrder ?? TimetableListSortOrder.dateModifiedDesc;

  List<String> get customTimetableOrder => _userSettings?.customTimetableOrder ?? [];
  
  bool get dontShowBottomDisclaimer => _userSettings?.dontShowBottomDisclaimer ?? false;
  
  DateTime? get dontShowTopUpdated => _userSettings?.dontShowTopUpdated;

  TimetableSettings getTimetableSettings(String timetableId) {
    return _userSettings?.getTimetableSettings(timetableId) ?? TimetableSettings.defaultSettings();
  }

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

  Future<void> migrateFromOldPreferences() async {
    // Old preferences aren't migrated.
  }

  Future<void> clearSettings() async {
    _userSettings = null;
    _sent = null;
    _unsaved.clear();
    // Otherwise the next account would skip loading its own settings.
    _initialized = false;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(StorageKeys.userSettings);
    } catch (e) {
      SecureLogger.error('USER_SETTINGS', 'Error clearing local settings', e);
    }
    
    notifyListeners();
  }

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
import 'timetable_display.dart';
import 'app_theme.dart';
import '../utils/datetime_utils.dart';

enum AppThemeMode { light, dark, system }

enum TimetableListSortOrder {
  dateCreatedDesc,
  dateCreatedAsc,
  dateModifiedDesc,
  dateModifiedAsc,
  alphabeticalAsc,
  alphabeticalDesc,
  custom
}

class TimetableSettings {
  final TimetableSize size;
  final TimetableLayout layout;

  /// Whether the credits-or-hours notice has been dismissed for this timetable.
  final bool creditBasisNoticeDismissed;

  /// The layout chosen on a phone, kept apart so a phone's day view does not
  /// follow the student to their laptop. Null until they pick one.
  final TimetableLayout? phoneLayout;

  const TimetableSettings({
    required this.size,
    required this.layout,
    this.phoneLayout,
    this.creditBasisNoticeDismissed = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'size': size.toString(),
      'sizeV': 2,
      'layout': layout.toString(),
      if (phoneLayout != null) 'phoneLayout': phoneLayout.toString(),
      // Written only once dismissed, so the default costs nothing in every
      // settings document that predates it.
      if (creditBasisNoticeDismissed) 'creditBasisNoticeDismissed': true,
    };
  }

  factory TimetableSettings.fromJson(Map<String, dynamic> json) {
    final size =
        TimetableSize.values
            .where((e) => e.toString() == json['size'])
            .firstOrNull ??
        TimetableSize.fit;
    return TimetableSettings(
      // Medium was once the default and was saved with any other setting, so
      // without the mark it was never chosen.
      size:
          size == TimetableSize.medium && json['sizeV'] == null
              ? TimetableSize.fit
              : size,
      layout: TimetableLayout.values.firstWhere(
        (e) => e.toString() == json['layout'],
        orElse: () => TimetableLayout.vertical,
      ),
      phoneLayout:
          TimetableLayout.values
              .where((e) => e.toString() == json['phoneLayout'])
              .firstOrNull,
      creditBasisNoticeDismissed:
          json['creditBasisNoticeDismissed'] as bool? ?? false,
    );
  }

  factory TimetableSettings.defaultSettings() {
    return const TimetableSettings(
      size: TimetableSize.fit,
      layout: TimetableLayout.vertical,
    );
  }

  TimetableSettings copyWith({
    TimetableSize? size,
    TimetableLayout? layout,
    TimetableLayout? phoneLayout,
    bool? creditBasisNoticeDismissed,
  }) {
    return TimetableSettings(
      size: size ?? this.size,
      layout: layout ?? this.layout,
      phoneLayout: phoneLayout ?? this.phoneLayout,
      creditBasisNoticeDismissed:
          creditBasisNoticeDismissed ?? this.creditBasisNoticeDismissed,
    );
  }
}

class UserSettings {
  final String userId;
  final AppThemeMode themeMode;
  final AppTheme themeVariant;
  final List<SavedTheme> savedThemes;
  final TimetableListSortOrder sortOrder;
  final Map<String, TimetableSettings> timetableSettings; // timetableId -> settings
  final List<String> customTimetableOrder; // for custom sorting
  final bool dontShowBottomDisclaimer; // whether to hide the bottom disclaimer permanently
  final DateTime? dontShowTopUpdated; // when the user last dismissed the top announcement
  final Set<String> completedTutorials;
  final Set<String> acadDriveBookmarks;
  final Set<String> starredCourses;

  /// Electives saved while browsing.
  final Set<String> electiveShortlist;

  /// By course: what to take instead if it fills up, first choice first.
  final Map<String, List<String>> electiveBackups;

  /// The timetable every page opens on. Empty means Tabulr picks.
  final String defaultTimetableId;
  final DateTime lastUpdated;

  const UserSettings({
    required this.userId,
    required this.themeMode,
    required this.themeVariant,
    this.savedThemes = const [],
    required this.sortOrder,
    required this.timetableSettings,
    required this.customTimetableOrder,
    this.dontShowBottomDisclaimer = false,
    this.dontShowTopUpdated,
    this.completedTutorials = const {},
    this.acadDriveBookmarks = const {},
    this.starredCourses = const {},
    this.electiveShortlist = const {},
    this.electiveBackups = const {},
    this.defaultTimetableId = '',
    required this.lastUpdated,
  });

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'themeMode': themeMode.toString(),
      'themeVariant': themeVariant.toString(),
      'savedThemes': encodeThemes(savedThemes),
      'sortOrder': sortOrder.toString(),
      'timetableSettings': timetableSettings.map(
        (key, value) => MapEntry(key, value.toJson()),
      ),
      'customTimetableOrder': customTimetableOrder,
      'dontShowBottomDisclaimer': dontShowBottomDisclaimer,
      'dontShowTopUpdated': dontShowTopUpdated?.toIso8601String(),
      'completedTutorials': completedTutorials.toList(),
      'acadDriveBookmarks': acadDriveBookmarks.toList(),
      'starredCourses': starredCourses.toList(),
      'electiveShortlist': electiveShortlist.toList(),
      'electiveBackups': electiveBackups,
      if (defaultTimetableId.isNotEmpty)
        'defaultTimetableId': defaultTimetableId,
      'lastUpdated': lastUpdated.toIso8601String(),
    };
  }

  factory UserSettings.fromJson(Map<String, dynamic> json) {
    return UserSettings(
      userId: json['userId'] ?? '',
      themeMode: AppThemeMode.values.firstWhere(
        (e) => e.toString() == json['themeMode'],
        orElse: () => AppThemeMode.system,
      ),
      savedThemes: decodeThemes(json['savedThemes'], legacy: json['themeSeeds']),
      themeVariant: AppTheme.values.firstWhere(
        (e) => e.toString() == json['themeVariant'],
        orElse: () => json['themeVariant'] == null ? AppTheme.tabulr : AppTheme.githubDark,
      ),
      sortOrder: TimetableListSortOrder.values.firstWhere(
        (e) => e.toString() == json['sortOrder'],
        orElse: () => TimetableListSortOrder.dateModifiedDesc,
      ),
      timetableSettings: (json['timetableSettings'] as Map<String, dynamic>? ?? {})
          .map((key, value) => MapEntry(
                key,
                TimetableSettings.fromJson(value as Map<String, dynamic>),
              )),
      customTimetableOrder: List<String>.from(json['customTimetableOrder'] ?? []),
      dontShowBottomDisclaimer: json['dontShowBottomDisclaimer'] ?? false,
      dontShowTopUpdated: json['dontShowTopUpdated'] != null ? parseDateTime(json['dontShowTopUpdated']) : null,
      completedTutorials: Set<String>.from(json['completedTutorials'] ?? []),
      acadDriveBookmarks: Set<String>.from(json['acadDriveBookmarks'] ?? []),
      starredCourses: Set<String>.from(json['starredCourses'] ?? []),
      electiveShortlist: Set<String>.from(json['electiveShortlist'] ?? []),
      electiveBackups: {
        for (final MapEntry(:key, :value)
            in (json['electiveBackups'] as Map? ?? {}).entries)
          key as String: List<String>.from(value as List),
      },
      defaultTimetableId: json['defaultTimetableId'] as String? ?? '',
      lastUpdated: parseDateTime(json['lastUpdated']),
    );
  }

  factory UserSettings.defaultSettings(String userId) {
    return UserSettings(
      userId: userId,
      themeMode: AppThemeMode.system,
      themeVariant: AppTheme.tabulr,
      sortOrder: TimetableListSortOrder.dateModifiedDesc,
      timetableSettings: {},
      customTimetableOrder: [],
      dontShowBottomDisclaimer: false,
      dontShowTopUpdated: null,
      completedTutorials: const {},
      acadDriveBookmarks: const {},
      starredCourses: const {},
      lastUpdated: DateTime.now(),
    );
  }

  UserSettings copyWith({
    String? userId,
    AppThemeMode? themeMode,
    AppTheme? themeVariant,
    List<SavedTheme>? savedThemes,
    TimetableListSortOrder? sortOrder,
    Map<String, TimetableSettings>? timetableSettings,
    List<String>? customTimetableOrder,
    bool? dontShowBottomDisclaimer,
    DateTime? dontShowTopUpdated,
    Set<String>? completedTutorials,
    Set<String>? acadDriveBookmarks,
    Set<String>? starredCourses,
    Set<String>? electiveShortlist,
    Map<String, List<String>>? electiveBackups,
    String? defaultTimetableId,
    DateTime? lastUpdated,
  }) {
    return UserSettings(
      userId: userId ?? this.userId,
      themeMode: themeMode ?? this.themeMode,
      themeVariant: themeVariant ?? this.themeVariant,
      savedThemes: savedThemes ?? this.savedThemes,
      sortOrder: sortOrder ?? this.sortOrder,
      timetableSettings: timetableSettings ?? this.timetableSettings,
      customTimetableOrder: customTimetableOrder ?? this.customTimetableOrder,
      dontShowBottomDisclaimer: dontShowBottomDisclaimer ?? this.dontShowBottomDisclaimer,
      dontShowTopUpdated: dontShowTopUpdated ?? this.dontShowTopUpdated,
      completedTutorials: completedTutorials ?? this.completedTutorials,
      acadDriveBookmarks: acadDriveBookmarks ?? this.acadDriveBookmarks,
      starredCourses: starredCourses ?? this.starredCourses,
      electiveShortlist: electiveShortlist ?? this.electiveShortlist,
      electiveBackups: electiveBackups ?? this.electiveBackups,
      defaultTimetableId: defaultTimetableId ?? this.defaultTimetableId,
      lastUpdated: lastUpdated ?? DateTime.now(),
    );
  }

  TimetableSettings getTimetableSettings(String timetableId) {
    return timetableSettings[timetableId] ?? TimetableSettings.defaultSettings();
  }

  UserSettings updateTimetableSettings(String timetableId, TimetableSettings settings) {
    final newTimetableSettings = Map<String, TimetableSettings>.from(timetableSettings);
    newTimetableSettings[timetableId] = settings;
    
    return copyWith(
      timetableSettings: newTimetableSettings,
      lastUpdated: DateTime.now(),
    );
  }

  UserSettings removeTimetableSettings(String timetableId) {
    final newTimetableSettings = Map<String, TimetableSettings>.from(timetableSettings);
    newTimetableSettings.remove(timetableId);
    
    final newCustomOrder = List<String>.from(customTimetableOrder);
    newCustomOrder.remove(timetableId);
    
    return copyWith(
      timetableSettings: newTimetableSettings,
      customTimetableOrder: newCustomOrder,
      defaultTimetableId: defaultTimetableId == timetableId ? '' : null,
      lastUpdated: DateTime.now(),
    );
  }
}
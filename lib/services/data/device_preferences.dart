import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/app_constants.dart';

/// Local conveniences with existing on-disk formats. New student records belong
/// in StudentStore, where account, campus and sync are resolved together.
class DevicePreferences {
  DevicePreferences._(this._prefs);
  final SharedPreferences _prefs;

  static Future<DevicePreferences> open() async =>
      DevicePreferences._(await SharedPreferences.getInstance());

  static const _wishes = 'timetable_stats_wishes';
  List<String> get wishes => _prefs.getStringList(_wishes) ?? const [];
  Future<bool> saveWishes(List<String> values) =>
      _prefs.setStringList(_wishes, values);

  int lastRead(String id) => _prefs.getInt('bug_report_read_$id') ?? 0;
  Future<bool> markRead(String id, DateTime at) =>
      _prefs.setInt('bug_report_read_$id', at.millisecondsSinceEpoch);

  // AuthService clears this prefix on sign-out.
  String _target(String? profile) =>
      '${StorageKeys.cgpaTargetPrefix}${profile ?? 'main'}';
  double? target(String? profile) => _prefs.getDouble(_target(profile));
  Future<bool> saveTarget(String? profile, double value) =>
      _prefs.setDouble(_target(profile), value);
}

/// Capture the account before awaiting storage. Equal records can be compared
/// again before showing the result after a campus or account switch.
typedef PaletteOwner = ({String campus, String? uid});

class PalettePreferences {
  PalettePreferences._(this._prefs, PaletteOwner owner)
    : _key =
          'command_palette_recent_v2_${owner.campus}_${owner.uid ?? "guest"}';
  final SharedPreferences _prefs;
  final String _key;

  static Future<PalettePreferences> open(PaletteOwner owner) async =>
      PalettePreferences._(await SharedPreferences.getInstance(), owner);

  List<String> get recent => _prefs.getStringList(_key) ?? const [];
  List<String> get courses => _prefs.getStringList('$_key.courses') ?? const [];
  List<String> get pins => _prefs.getStringList('$_key.pins') ?? const [];
  bool get slash => _prefs.getBool('$_key.slash') ?? false;

  Future<bool> saveRecent(List<String> ids) => _prefs.setStringList(_key, ids);
  Future<bool> saveCourses(List<String> ids) =>
      _prefs.setStringList('$_key.courses', ids);
  Future<bool> savePins(List<String> ids) =>
      _prefs.setStringList('$_key.pins', ids);
  Future<bool> saveSlash(bool enabled) =>
      _prefs.setBool('$_key.slash', enabled);
}

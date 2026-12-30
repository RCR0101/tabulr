import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'campus_service.dart';

/// Flat fields on reference/app_config. Each change is a merge of one field
/// so admins editing different campuses cannot overwrite one another.
enum StudentFeature {
  sharing('sharing'),
  links('shared_links', emergency: true),
  zip('drive_zip'),
  files('drive_files', emergency: true),
  driveSubmissions('drive_submissions'),
  chamberSuggestions('chamber_suggestions'),
  seating('seating', byCampus: true),
  updates('updates', byCampus: true),
  audit('degree_audit', byCampus: true);

  const StudentFeature(
    this.key, {
    this.byCampus = false,
    this.emergency = false,
  });
  final String key;
  final bool byCampus;
  final bool emergency;

  String field([String? campus]) {
    if (!byCampus) return '${key}_off';
    final code = campus ?? CampusService.campusId;
    if (!Campus.values.any((c) => c.code == code)) {
      throw ArgumentError.value(code);
    }
    return '${key}_${code}_off';
  }

  bool get enabled => StudentFeatures.instance.allows(this);
}

class StudentFeatures extends ChangeNotifier {
  static final instance = StudentFeatures();
  static final _fields = {
    for (final feature in StudentFeature.values)
      if (feature.byCampus)
        for (final campus in Campus.values) feature.field(campus.code)
      else
        feature.field(),
  };

  Set<String> _off = {};
  bool _admin = false;
  bool _confirmed = false;
  bool get confirmed => _confirmed;

  void setAdmin(bool admin) {
    if (_admin == admin) return;
    _admin = admin;
    notifyListeners();
  }

  void apply(Map<String, dynamic>? data, {bool fromCache = false}) {
    final off = {
      for (final key in _fields)
        if (data?[key] == true) key,
    };
    if (setEquals(off, _off) && _confirmed == !fromCache) return;
    _off = off;
    _confirmed = !fromCache;
    notifyListeners();
  }

  void unavailable() {
    if (!_confirmed) return;
    _confirmed = false;
    notifyListeners();
  }

  bool paused(StudentFeature feature, [String? campus]) =>
      _off.contains(feature.field(campus));

  bool allows(StudentFeature feature, [String? campus]) {
    // Suspending delivery also pauses the actions that would create unusable
    // links or ZIPs. Leave those switches untouched for when service resumes.
    if (feature == StudentFeature.sharing && paused(StudentFeature.links)) {
      return false;
    }
    if (feature == StudentFeature.zip && paused(StudentFeature.files)) {
      return false;
    }
    return (_admin && !feature.emergency) || !paused(feature, campus);
  }
}

/// Keep existing screen state (including unsaved work) on a live switch change.
mixin WatchStudentFeatures<T extends StatefulWidget> on State<T> {
  @override
  void initState() {
    super.initState();
    StudentFeatures.instance.addListener(featuresChanged);
  }

  void featuresChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    StudentFeatures.instance.removeListener(featuresChanged);
    super.dispose();
  }
}

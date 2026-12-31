import 'package:flutter/foundation.dart';

/// Student registration and shared availability are separate from publishing.
/// The old erp_enabled flag is deliberately ignored, including on stale clients
/// that have cached an opt-in.
class RegistrationAccess extends ChangeNotifier {
  static final instance = RegistrationAccess();
  bool _admin = false;
  bool _loading = false;
  bool _registrationOff = false;
  String _term = '';
  Map<String, int> _enabled = {};
  String? _uid, _campus;
  bool get registrationOff => _registrationOff;
  bool get loading => _loading;
  bool get showRegistration => _admin || (!_loading && !_registrationOff);
  String get term => _term;
  String? scope(String campus, String? planTerm) {
    if (!showRegistration ||
        _uid == null ||
        _term.isEmpty ||
        (planTerm != null && planTerm.isNotEmpty && planTerm != _term) ||
        (!_admin && _campus != campus) ||
        !_enabled.containsKey(campus)) {
      return null;
    }
    return '$_uid/$_term/$campus/${_enabled[campus]}';
  }

  void setAccount(String? uid, String? email) {
    _uid = uid;
    _campus = RegExp(
      r'@(hyderabad|pilani|goa)\.bits-pilani\.ac\.in$',
    ).firstMatch(email?.toLowerCase() ?? '')?.group(1);
    notifyListeners();
  }

  void waitForSettings() {
    _loading = true;
    notifyListeners();
  }

  void setAdmin(bool admin) {
    if (admin == _admin) return;
    _admin = admin;
    notifyListeners();
  }

  void apply(Map<String, dynamic>? config, {bool fromCache = false}) {
    final off = config?['registration_off'] == true;
    final term = config?['current_term'];
    final enabled = <String, int>{
      if (!fromCache && config?['maintenance'] != true)
        for (final campus in ['hyderabad', 'pilani', 'goa'])
          if (config?['availability_${campus}_enabled'] == true)
            campus:
                (config?['availability_${campus}_epoch'] as num?)?.toInt() ?? 0,
    };
    if (!_loading &&
        _registrationOff == off &&
        _term == term &&
        mapEquals(_enabled, enabled)) {
      return;
    }
    _loading = false;
    _registrationOff = off;
    _term = term is String ? term : '';
    _enabled = enabled;
    notifyListeners();
  }
}

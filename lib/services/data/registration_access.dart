import 'package:flutter/foundation.dart';

/// The two dashboard switches describe student access. Admins can still test
/// either feature without changing what appears for everyone else.
class RegistrationAccess extends ChangeNotifier {
  static final instance = RegistrationAccess();

  bool _admin = false;
  bool _loading = false;
  bool _registrationOff = false;
  bool _erpEnabled = false;

  bool get registrationOff => _registrationOff;
  bool get erpEnabled => _erpEnabled;
  bool get loading => _loading;
  bool get showRegistration => _admin || (!_loading && !_registrationOff);
  bool get showErp => _admin || (showRegistration && _erpEnabled);

  /// Avoid briefly showing a disabled button before the initial snapshot.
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
    // An offline copy of a previous opt-in must not start an ERP check.
    final enabled = !fromCache && config?['erp_enabled'] == true;
    if (!_loading && _registrationOff == off && _erpEnabled == enabled) return;
    _loading = false;
    _registrationOff = off;
    _erpEnabled = enabled;
    notifyListeners();
  }
}

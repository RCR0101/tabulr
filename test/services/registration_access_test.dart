import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/registration_access.dart';

void main() {
  test('student controls stay hidden until settings arrive', () {
    final access = RegistrationAccess()..waitForSettings();
    expect(access.showRegistration, isFalse);
    expect(access.showErp, isFalse);
    access.setAdmin(true);
    expect(access.showRegistration, isTrue);
    expect(access.showErp, isTrue);
    access.setAdmin(false);
    access.apply({});
    expect(access.loading, isFalse);
    expect(access.showRegistration, isTrue);
    expect(access.showErp, isFalse);
  });

  test('the existing checklist defaults on, ERP defaults off', () {
    final access = RegistrationAccess()..apply(null);
    expect(access.showRegistration, isTrue);
    expect(access.showErp, isFalse);
  });

  test('the parent hides both, preserving the child choice for later', () {
    final access = RegistrationAccess();
    for (final off in [true, false]) {
      for (final erp in [true, false]) {
        access.apply({'registration_off': off, 'erp_enabled': erp});
        expect(access.showRegistration, !off);
        expect(access.showErp, !off && erp);
        access.setAdmin(true);
        expect(access.showRegistration, isTrue);
        expect(access.showErp, isTrue);
        expect(access.registrationOff, off);
        expect(access.erpEnabled, erp);
        access.setAdmin(false);
        expect(access.showRegistration, !off);
        expect(access.showErp, !off && erp);
      }
    }
  });

  test('a cached opt-in cannot launch the reader', () {
    final access = RegistrationAccess();
    access.apply({'erp_enabled': true}, fromCache: true);
    expect(access.showErp, isFalse);
    access.apply({'erp_enabled': true});
    expect(access.showErp, isTrue);
    access.apply({'erp_enabled': false});
    expect(access.showErp, isFalse);
  });
}

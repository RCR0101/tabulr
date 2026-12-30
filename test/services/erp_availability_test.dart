import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/core/erp_availability.dart';

void main() {
  test('limits the reader to distinct codes and a known term', () {
    final plan = ErpAvailability.plan('Goa', '2026-2027_sem2', [
      'CS F212',
      'CS F212',
      'BITS F240R',
    ]);
    expect(jsonDecode(plan!), {
      'codes': ['BITS F240R', 'CS F212'],
      'campus': 'Goa',
      'term': 'SECOND SEMESTER 2026-2027',
    });
    for (final term in ['', '2024-2026_sem1', '2026-2027_sem3']) {
      expect(ErpAvailability.plan('Goa', term, ['CS F212']), isNull);
    }
    expect(
      ErpAvailability.plan('Goa', '2026-2027_sem2', ['https://example.org']),
      isNull,
    );
  });
  test(
    'does not leak unrelated, outdated or malformed results into registration',
    () {
      final now = DateTime.utc(2026, 12, 30);
      final data = jsonEncode({
        'state': 'connected',
        'skipped': ['CS F333', 'ME F211'],
        'snapshots': [
          {
            'code': 'CS F212',
            'at': now.millisecondsSinceEpoch,
            'sections': [
              {
                'id': 'CS F212 P1',
                'status': 'Closed',
                'seats': 0,
                'capacity': 22,
              },
              {
                'id': 'CS F212 L2',
                'status': 'Open',
                'seats': 26,
                'capacity': 22,
              },
              {'id': 'CS F212 L3', 'status': 'Registered'},
              {'id': 'CS F211 P1', 'status': 'Open'},
            ],
          },
          {
            'code': 'CS F211',
            'at':
                now
                    .subtract(const Duration(minutes: 15))
                    .millisecondsSinceEpoch,
            'sections': [
              {'id': 'CS F211 L1', 'status': 'Open'},
            ],
          },
        ],
      });
      final parsed = ErpAvailability.parse(data, {
        'CS F211',
        'CS F212',
        'CS F333',
      }, now);
      expect(parsed.sections, {
        'CS F212 P1': 'Closed · 0 of 22 seats left',
        'CS F212 L2': 'Open',
      });
      expect(parsed.skipped, ['CS F333', 'CS F211']);
      expect(
        ErpAvailability.parse('{"state":"ended"}', {}, now).active,
        isFalse,
      );
    },
  );
}

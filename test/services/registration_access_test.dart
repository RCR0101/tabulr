import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/services/data/registration_access.dart';
import 'package:timetable_maker/services/data/section_availability.dart';

const term = '2026-2027_sem2';
const config = {'current_term': term, 'availability_goa_enabled': true};

void main() {
  test(
    'Registration gates student availability and ignores legacy ERP opt-ins',
    () {
      final access = RegistrationAccess()..waitForSettings();
      expect(access.showRegistration, isFalse);
      access.setAccount('user', 'user@goa.bits-pilani.ac.in');
      access.apply({'erp_enabled': true, 'current_term': term});
      expect(access.showRegistration, isTrue);
      expect(access.scope('goa', term), isNull);
      access.apply(config, fromCache: true);
      expect(access.scope('goa', term), isNull);
      access.apply(config);
      expect(access.scope('goa', term), isNotNull);
      expect(access.scope('pilani', term), isNull);
      expect(access.scope('goa', '2026-2027_sem1'), isNull);
      access.apply({...config, 'registration_off': true});
      expect(access.showRegistration, isFalse);
      expect(access.scope('goa', term), isNull);
      access.setAdmin(true);
      expect(access.showRegistration, isTrue);
      access.setAdmin(false);
      access.apply(config);
      access.setAccount('other', 'user@gmail.com');
      expect(access.scope('goa', term), isNull);
    },
  );
  test('an old count is never presented as current', () {
    const row = {'at': 1, 'status': 'Open', 'seats': 7, 'capacity': 15};
    expect(availabilityLabel(row, 0), isNull);
    expect(availabilityLabel(row, 899999), 'Open · 7/15 left · 14 min ago');
    expect(availabilityLabel(row, 900001), 'Out of date · 15 min ago');
  });

  testWidgets(
    'refresh is deduplicated and an in-flight read cannot restore withdrawn results',
    (tester) async {
      final access =
          RegistrationAccess()
            ..setAccount('uid', 'a@goa.bits-pilani.ac.in')
            ..apply(config);
      final requests = <Completer<Map<String, dynamic>>>[];
      final sent = <Object?>[];
      final versions = StreamController<String?>.broadcast();
      final feed = SectionAvailability(
        campus: 'goa',
        term: term,
        plan: 'test',
        access: access,
        versions: versions.stream,
        call: (args) {
          sent.add(args['codes']);
          final c = Completer<Map<String, dynamic>>();
          requests.add(c);
          return c.future;
        },
      );
      feed.select(['CS F211', 'CS F211', 'invalid']);
      versions.add('1');
      await tester.pump();
      expect(requests, hasLength(1), reason: '${feed.enabled} ${feed.message}');
      expect(sent.single, ['CS F211']);
      final now = DateTime.now().millisecondsSinceEpoch;
      final result = {
        'now': now,
        'until': now + 900000,
        'version': '1',
        'rows': {
          'CS F211 L1': {'status': 'Open', 'at': now},
        },
      };
      requests.single.complete(result);
      await tester.pump();
      expect(feed.labels['CS F211 L1'], contains('Open'));
      await feed.refresh();
      expect(requests, hasLength(1), reason: '${feed.enabled} ${feed.message}');
      versions.add('2');
      await tester.pump();
      expect(feed.labels, isEmpty);
      expect(requests, hasLength(2));
      access.apply(null);
      requests.last.complete(result);
      await tester.pump();
      expect(feed.enabled, isFalse);
      expect(feed.labels, isEmpty);
      feed.dispose();
      await versions.close();
    },
  );

  testWidgets(
    'observations expire before the next automatic or manual refresh',
    (tester) async {
      final access =
          RegistrationAccess()
            ..setAccount('uid', 'a@goa.bits-pilani.ac.in')
            ..apply(config);
      var reads = 0;
      final feed = SectionAvailability(
        campus: 'goa',
        term: term,
        plan: 'test',
        access: access,
        versions: Stream.value('v1'),
        clock: tester.binding.clock.now,
        call: (args) async {
          reads++;
          final now = tester.binding.clock.now().millisecondsSinceEpoch;
          return {
            'now': now,
            'version': 'v1',
            'until': now + 900000,
            'rows': {
              'CS F211 L1': {
                'at': now - 780000,
                'status': 'Open',
                'seats': 2,
                'capacity': 10,
              },
            },
          };
        },
      );
      feed.select(['CS F211']);
      await tester.pump();
      expect(reads, 1);
      expect(feed.labels.values.single, 'Open · 2/10 left · 13 min ago');
      await tester.pump(const Duration(minutes: 2));
      expect(feed.labels.values.single, 'Out of date · 15 min ago');
      expect(feed.canRefresh, isFalse);
      expect(reads, 1);
      await tester.pump(const Duration(minutes: 13));
      expect(reads, 2);
      feed.setAutomatic(false);
      await tester.pump(const Duration(minutes: 15));
      expect(reads, 2);
      expect(feed.canRefresh, isTrue);
      await feed.refresh();
      expect(reads, 3);
      expect(feed.minutes, 15);
      feed.dispose();
    },
  );
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/models/academic_calendar_event.dart';
import 'package:timetable_maker/models/calendar_event.dart';
import 'package:timetable_maker/models/course.dart';
import 'package:timetable_maker/models/course_announcement.dart';
import 'package:timetable_maker/models/timetable.dart';
import 'package:timetable_maker/services/core/calendar_controller.dart';

import '../helpers/test_data.dart';

class _Source extends CalendarSource {
  _Source(this.data);

  CalendarData data;
  Completer<void>? hold;
  bool fail = false;
  final saves = <Map<String, dynamic>>[];

  @override
  String? uid = 'me';

  @override
  Future<CalendarData> fetch() async {
    final now = data;
    await hold?.future;
    if (fail) throw Exception('offline');
    return now;
  }

  @override
  Future<Timetable?> starting(List<Timetable> all, Timetable? saved) async =>
      saved ?? all.firstOrNull;

  @override
  Future<void> save(String uid, Map<String, dynamic> prefs) async =>
      saves.add(prefs);

  @override
  Stream<List<CourseAnnouncement>> announcements(List<String> codes, String campus) =>
      const Stream.empty();

  @override
  Future<List<AcademicCalendarEvent>> academicEvents(String campus) async => [];
}

void main() {
  final lab = makeSection(days: [DayOfWeek.M], hours: [2, 3]);
  final tt = makeTimetable(
    courses: [makeCourse(courseCode: 'A F111', sections: [lab])],
    selectedSections: [
      SelectedSection(courseCode: 'A F111', sectionId: lab.sectionId, section: lab),
    ],
  );
  CalendarEvent event(String id, [DayOfWeek day = DayOfWeek.M]) =>
      CalendarEvent(id: id, title: id, type: 'custom', day: day, hour: 3, durationHours: 2);
  CalendarData data({List<CalendarEvent> events = const [], String? on, List<String>? cancelled}) => (
    timetables: [tt],
    studentId: '',
    exams: const [],
    courses: const [],
    prefs: {
      'selectedTimetableId': on ?? tt.id,
      'customEvents': [for (final e in events) e.toJson()],
      'cancelled': cancelled ?? <String>[],
    },
  );
  Future<(CalendarController, _Source)> open(CalendarData d) async {
    final source = _Source(d);
    final c = CalendarController(source);
    addTearDown(c.dispose);
    await c.load();
    return (c, source);
  }

  test('a cancelled day comes back whole, your own events included', () async {
    final (c, source) = await open(data(events: [event('gym'), event('club', DayOfWeek.T)]));
    c.cancelWeek();
    expect(c.isCancelled('class-M-3') && c.isCancelled('event-gym-4'), isTrue);
    c.restoreDay(DayOfWeek.M);
    expect(['class-M-2', 'class-M-3', 'event-gym-3', 'event-gym-4'].where(c.isCancelled), isEmpty);
    expect(c.isCancelled('event-club-3'), isTrue); // another day
    expect(source.saves.last['cancelled'], hasLength(2));
  });

  test('restoring a two-hour block after cancelling the day restores both hours', () async {
    final (c, _) = await open(data(events: [event('gym')]));
    c.cancelDay(DayOfWeek.M);
    c.restoreSlot('class-M-2', hours: 2);
    expect(c.isCancelled('class-M-2') || c.isCancelled('class-M-3'), isFalse);
    expect(c.isCancelled('event-gym-3'), isTrue);
  });

  test('cancelling is for one week only', () async {
    final (c, _) = await open(data());
    c.cancelCourse('A F111');
    c.moveWeek(1);
    expect(c.isCancelled('class-M-2'), isFalse);
    c.moveWeek(-1);
    expect(c.isCancelled('class-M-2'), isTrue);
  });

  test('an event added while the calendar refreshes is kept and saved', () async {
    final (c, source) = await open(data(events: [event('gym')]));
    source.hold = Completer();
    final refresh = c.load();
    c.addEvent(event('new'));
    source.hold!.complete();
    await refresh;
    expect([for (final e in c.events) e.id], ['gym', 'new']);
    expect(source.saves.last['customEvents'], hasLength(2));
  });

  test('a failed first load offers no empty calendar to save over the real one', () async {
    final source = _Source(data())..fail = true;
    final c = CalendarController(source);
    addTearDown(c.dispose);
    await c.load();
    expect((c.loadFailed, c.isLoading, c.isStale), (true, false, true));
    source.fail = false;
    await c.load();
    expect((c.loadFailed, c.selected?.id), (false, tt.id));
    source.fail = true;
    await c.load();
    expect((c.loadFailed, c.selected?.id), (false, tt.id)); // stays up
    expect(source.saves, isEmpty);
  });

  test("a guest's refresh keeps their events; another account starts clean", () async {
    final (c, source) = await open(data());
    source.uid = null;
    source.data = (timetables: [tt], studentId: '', exams: const [], courses: const [], prefs: null);
    await c.load();
    c.addEvent(event('mine'));
    await c.load();
    expect(c.events.single.id, 'mine');
    source.uid = 'someone else';
    await c.load();
    expect(c.events, isEmpty);
    expect(source.saves, isEmpty);
  });

  test('cancelled classes stay with the timetable they were cancelled on', () async {
    final week = CalendarController.mondayOf(DateTime.now()).toIso8601String().substring(0, 10);
    final (same, _) = await open(data(cancelled: ['$week:class-M-2']));
    expect(same.isCancelled('class-M-2'), isTrue);
    final (other, _) = await open(data(on: 'deleted', cancelled: ['$week:class-M-2']));
    expect(other.isCancelled('class-M-2'), isFalse);
  });

  test('switching names the events a class would sit on', () async {
    final (c, _) = await open(data(events: [event('gym')]));
    expect(c.clashesWith(tt).single, contains('clashes with "gym"'));
  });
}

import '../data/student_features.dart';
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show FieldValue;
import 'package:flutter/foundation.dart';

import '../../models/academic_calendar_event.dart';
import '../../models/calendar_event.dart';
import '../../models/course.dart';
import '../../models/course_announcement.dart';
import '../../models/timetable.dart';
import '../../utils/calendar_period.dart';
import '../../utils/datetime_utils.dart';
import '../data/academic_calendar_service.dart';
import '../data/auth_service.dart';
import '../data/calendar_prefs_service.dart';
import '../data/course_announcement_service.dart';
import '../data/course_data_service.dart';
import '../data/exam_seating_service.dart';
import '../data/profile_service.dart';
import '../ui/secure_logger.dart';
import 'timetable_service.dart';

typedef CalendarData =
    ({
      List<Timetable> timetables,
      String studentId,
      List<ExamSeating> exams,
      List<Course> courses,
      Map<String, dynamic>? prefs,
    });

/// Where the calendar reads and saves. Tests put a fake in its place.
class CalendarSource {
  String? get uid => AuthService().userDocId;

  Future<CalendarData> fetch() async {
    final id = uid;
    final (timetables, userData, exams, courses, prefs) =
        await (
          TimetableService().getAllTimetables(),
          ExamSeatingService().loadUserData().catchError((_) => null),
          // The week matters more than the rooms.
          ExamSeatingService().fetchAllExamSeating().catchError((_) => <ExamSeating>[]),
          CourseDataService().fetchCourses().catchError((_) => <Course>[]),
          id != null
              ? CalendarPrefsService().getPrefs(id)
              : Future.value(null),
        ).wait;
    var studentId = userData?.studentId ?? '';
    if (studentId.isEmpty) {
      studentId = (await ProfileService().load()).studentId;
    }
    return (
      timetables: timetables,
      studentId: studentId,
      exams: exams,
      courses: courses,
      prefs: prefs?.data(),
    );
  }

  Future<Timetable?> starting(List<Timetable> all, Timetable? saved) =>
      startingTimetable(all, otherwise: saved);

  Future<void> save(String uid, Map<String, dynamic> prefs) =>
      CalendarPrefsService().savePrefs(uid, prefs);

  Future<bool> saveStudentId(String id) =>
      ExamSeatingService().saveStudentId(id);

  Stream<List<CourseAnnouncement>> announcements(
    List<String> codes,
    String campus,
  ) => CourseAnnouncementService().watchAnnouncements(codes, campus);

  Future<List<AcademicCalendarEvent>> academicEvents(String campus) =>
      AcademicCalendarService().load(campusId: campus);
}

/// What the calendar shows: the timetable, the student's own events, which
/// classes are cancelled in which week, and saving all of it.
class CalendarController extends ChangeNotifier {
  CalendarController([CalendarSource? source])
    : _source = source ?? CalendarSource();

  final CalendarSource _source;

  List<Timetable> timetables = [];
  Timetable? selected;
  bool isLoading = true;

  /// Shown in place of the calendar, so nothing can be added to, and then
  /// saved over, events that were never read.
  bool loadFailed = false;

  String? studentId;
  Map<String, ExamRoom?> examRooms = {};
  Map<String, Course> courses = {};
  List<CourseAnnouncement> announcements = [];
  List<AcademicCalendarEvent> academicEvents = [];
  List<CalendarEvent> events = [];

  /// Cancelled slots of every recent week, as `<Monday>:<slot>`. A slot is
  /// `class-<day>-<hour>` or `event-<id>-<hour>`.
  Set<String> _cancelled = {};

  /// The timetable the saved cancelled slots belong to.
  String? _cancelledOn;

  /// [events] exactly as saved. Taking one off the saved list needs the same
  /// map, and older ones can have other keys than [CalendarEvent.toJson].
  List<Map<String, dynamic>> _savedEvents = [];

  List<ExamSeating> _exams = [];
  StreamSubscription<List<CourseAnnouncement>>? _announcementSub;
  String? _loadedUid;
  bool _disposed = false;

  /// Only the newest load may fill the page, and none may undo an edit made
  /// while it was reading.
  int _loads = 0;
  int _edits = 0;

  DateTime weekStart = mondayOf(DateTime.now());

  static DateTime mondayOf(DateTime date) =>
      DateTime(date.year, date.month, date.day - (date.weekday - 1));

  String get weekKey => _keyOf(weekStart);

  static String _keyOf(DateTime monday) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${monday.year}-${two(monday.month)}-${two(monday.day)}';
  }

  @override
  void dispose() {
    _disposed = true;
    _announcementSub?.cancel();
    super.dispose();
  }

  // -- Loading --

  /// [_stamp] as of the last load.
  String? _loadedStamp;

  static String get _stamp =>
      '${TimetableService.listStamp}|${CalendarPrefsService.addedElsewhere}';

  /// Whether the timetables or events changed since they were loaded.
  bool get isStale => _loadedStamp != null && _loadedStamp != _stamp;

  Future<void> load() async {
    final load = ++_loads;
    final edits = _edits;
    bool current() => !_disposed && load == _loads;
    _loadedStamp = _stamp;
    // A refresh behind a calendar already on screen keeps it there.
    isLoading = timetables.isEmpty;
    loadFailed = false;
    notifyListeners();

    try {
      final uid = _source.uid;
      final data = await _source.fetch();
      final prefs = data.prefs;
      final savedId = prefs?['selectedTimetableId'] as String?;
      final starting = await _source.starting(
        data.timetables,
        data.timetables.where((t) => t.id == savedId).firstOrNull,
      );
      if (!current()) return;

      timetables = data.timetables;
      studentId = data.studentId;
      _exams = data.exams;
      courses = {for (final c in data.courses) c.courseCode: c};
      if (edits == _edits) {
        selected = starting;
        if (prefs != null) {
          _savedEvents = [
            for (final e in prefs['customEvents'] as List? ?? const [])
              Map<String, dynamic>.from(e as Map),
          ];
          events = _savedEvents.map(CalendarEvent.fromJson).toList();
          _cancelledOn = savedId;
          _cancelled = {
            // Cancelled classes belong to the timetable they were cancelled on.
            if (savedId == null || starting?.id == savedId)
              ...?(prefs['cancelled'] as List?)?.whereType<String>(),
          };
        } else if (uid != _loadedUid) {
          // Guests have nowhere to save these, so their own refresh keeps
          // what is up; someone else's never carries over.
          events = [];
          _savedEvents = [];
          _cancelled = {};
          _cancelledOn = null;
        }
      }
      // What was just read is only partly up, so read it again next time.
      if (edits != _edits) _loadedStamp = '';
      _loadedUid = uid;
      isLoading = false;
      _dropOldCancellations();
      _showSelected();
    } catch (_) {
      if (!current()) return;
      isLoading = false;
      // A failed refresh keeps the calendar that is up; the stamp makes the
      // next visit try again.
      loadFailed = timetables.isEmpty;
      _loadedStamp = '';
      notifyListeners();
    }
  }

  /// Weeks long gone, so the saved list stops growing.
  void _dropOldCancellations() {
    final uid = _source.uid;
    final recent = keepRecentCancellations(_cancelled, DateTime.now()).toSet();
    final old = _cancelled.difference(recent).toList();
    if (uid == null || old.isEmpty) return;
    _cancelled = recent;
    _source.save(uid, {'cancelled': FieldValue.arrayRemove(old)}).ignore();
  }

  /// Everything that follows from which timetable is up.
  void _showSelected() {
    academicEvents = [];
    _resolveExamRooms();
    notifyListeners();
    _watchAnnouncements();
    unawaited(_loadAcademicEvents());
  }

  void clearSeating() {
    _exams = [];
    examRooms = {};
    notifyListeners();
  }

  void _resolveExamRooms() {
    final id = studentId ?? '';
    examRooms = {};
    if (id.isEmpty || !StudentFeature.seating.enabled) return;
    for (final s in selected?.selectedSections ?? const <SelectedSection>[]) {
      // One paper can be shared by several course codes.
      final exam =
          _exams
              .where((e) => examCoversCourse(e.courseCode, s.courseCode))
              .firstOrNull;
      if (exam != null) examRooms[s.courseCode] = exam.findRoomForStudent(id);
    }
  }

  void _watchAnnouncements() {
    _announcementSub?.cancel();
    final tt = selected;
    if (tt == null || tt.selectedSections.isEmpty) return;
    _announcementSub = _source
        .announcements(
          {for (final s in tt.selectedSections) s.courseCode}.toList(),
          tt.campus.code,
        )
        .listen((found) {
          announcements = found;
          notifyListeners();
        }, onError: (Object e) {
          // The week shows without them.
          SecureLogger.warning('CALENDAR', 'No course updates', {'error': '$e'});
        });
  }

  /// On failure the calendar just goes without holidays and deadlines.
  Future<void> _loadAcademicEvents() async {
    final campus = selected?.campus.code;
    if (campus == null) return;
    try {
      final found = await _source.academicEvents(campus);
      if (_disposed || selected?.campus.code != campus) return;
      academicEvents = found;
      notifyListeners();
    } catch (e) {
      SecureLogger.warning('CALENDAR', 'Academic dates unavailable', {
        'error': e.toString(),
      });
    }
  }

  // -- Changing it --

  /// False until the saved events have been read: an edit before that would be
  /// lost, or would save over them.
  bool get canEdit => !isLoading && !loadFailed;

  /// Makes [change] and saves what it returns. That is only what was added or
  /// removed wherever possible, so an event from Free Time or another device
  /// survives.
  void _edit(Map<String, dynamic> Function() change) {
    if (!canEdit) return;
    _edits++;
    final prefs = change();
    notifyListeners();
    final uid = _source.uid;
    if (uid != null) unawaited(_source.save(uid, prefs));
  }

  void showWeek(DateTime day) {
    weekStart = mondayOf(day);
    notifyListeners();
  }

  /// [by] weeks forward, or back when negative.
  void moveWeek(int by) => showWeek(
    DateTime(weekStart.year, weekStart.month, weekStart.day + 7 * by),
  );

  /// The classes of [timetable] that meet during one of the student's events.
  List<String> clashesWith(Timetable timetable) => [
    for (final s in timetable.selectedSections)
      for (final entry in s.section.schedule)
        for (final day in entry.days)
          for (final hour in entry.hours)
            for (final event in events)
              if (event.day == day && event.occupiedHours.contains(hour))
                '${s.courseCode} (${getDayName(day, abbreviated: true)} H$hour) clashes with "${event.title}"',
  ];

  void select(Timetable timetable) {
    _edit(() {
      selected = timetable;
      _cancelled = {};
      _cancelledOn = timetable.id;
      announcements = [];
      return {'selectedTimetableId': timetable.id, 'cancelled': <String>[]};
    });
    _showSelected();
  }

  Future<bool> setStudentId(String id) {
    studentId = id;
    _resolveExamRooms();
    notifyListeners();
    return _source.saveStudentId(id);
  }

  void addEvent(CalendarEvent event) => _edit(() {
    final saved = event.toJson();
    events.add(event);
    _savedEvents.add(saved);
    return {
      'customEvents': FieldValue.arrayUnion([saved]),
    };
  });

  void deleteEvent(CalendarEvent event) => _edit(() {
    final saved = _savedEvents.where((e) => e['id'] == event.id).toList();
    events.removeWhere((e) => e.id == event.id);
    _savedEvents.removeWhere((e) => e['id'] == event.id);
    return {'customEvents': FieldValue.arrayRemove(saved)};
  });

  // -- Cancelled this week --

  /// In the week of [on], or else the one showing.
  bool isCancelled(String slot, {DateTime? on}) => _cancelled.contains(
    '${on == null ? weekKey : _keyOf(mondayOf(on))}:$slot',
  );

  void _cancel(Iterable<String> slots) =>
      _setCancelled([for (final s in slots) '$weekKey:$s'], true);

  void _setCancelled(List<String> keys, bool cancelled) => _edit(() {
    cancelled ? _cancelled.addAll(keys) : _cancelled.removeAll(keys);
    final id = selected?.id;
    final sameTimetable = _cancelledOn == id;
    _cancelledOn = id;
    return {
      'selectedTimetableId': id,
      'cancelled':
          !sameTimetable
              // What is saved is another timetable's.
              ? keepRecentCancellations(_cancelled, DateTime.now())
              : cancelled
              ? FieldValue.arrayUnion(keys)
              : FieldValue.arrayRemove(keys),
    };
  });

  Iterable<String> _classSlots({String? courseCode, DayOfWeek? day}) => [
    for (final s in selected?.selectedSections ?? const <SelectedSection>[])
      if (courseCode == null || s.courseCode == courseCode)
        for (final entry in s.section.schedule)
          for (final d in entry.days)
            if (day == null || d == day)
              for (final hour in entry.hours) 'class-${d.name}-$hour',
  ];

  Iterable<String> _eventSlots({DayOfWeek? day}) => [
    for (final e in events)
      if (day == null || e.day == day)
        for (final hour in e.occupiedHours) 'event-${e.id}-$hour',
  ];

  void cancelSlot(String slot) => _cancel([slot]);
  void cancelCourse(String code) => _cancel(_classSlots(courseCode: code));
  void cancelEvent(CalendarEvent event) =>
      _cancel([for (final h in event.occupiedHours) 'event-${event.id}-$h']);
  void cancelDay(DayOfWeek day) =>
      _cancel([..._classSlots(day: day), ..._eventSlots(day: day)]);
  void cancelWeek() => _cancel([..._classSlots(), ..._eventSlots()]);

  /// Brings back a block of [hours] hours that starts at [slot]. Cancelling a
  /// whole day marks every hour of it, so every hour has to go.
  void restoreSlot(String slot, {int hours = 1}) {
    final cut = slot.lastIndexOf('-') + 1;
    final first = int.tryParse(slot.substring(cut));
    _setCancelled([
      '$weekKey:$slot',
      for (var i = 1; first != null && i < hours; i++)
        '$weekKey:${slot.substring(0, cut)}${first + i}',
    ], false);
  }

  void restoreDay(DayOfWeek day) {
    final own = {for (final s in _eventSlots(day: day)) '$weekKey:$s'};
    _setCancelled([
      for (final k in _cancelled)
        if (k.startsWith('$weekKey:class-${day.name}-') || own.contains(k)) k,
    ], false);
  }

  void restoreWeek() => _setCancelled([
    for (final k in _cancelled)
      if (k.startsWith('$weekKey:')) k,
  ], false);
}

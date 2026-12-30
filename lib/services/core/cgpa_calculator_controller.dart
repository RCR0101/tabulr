import 'dart:convert';
import 'dart:math' show max;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/cgpa_data.dart';
import '../../models/course_type.dart';
import '../../models/all_course.dart';
import '../data/cgpa_service.dart';
import '../data/course_guide_service.dart';
import '../data/courses_master_service.dart';
import '../parsers/performance_sheet_parser.dart';
import '../ui/secure_logger.dart';
import 'course_catalog_service.dart';

/// Outcome of [CGPACalculatorController.saveSemester]: distinguishes a real
/// save from "there was nothing to persist" so the UI can give honest feedback.
enum SemesterSaveResult { saved, nothingToSave, failed, unreadable }

/// Outcome of [CGPACalculatorController.addCourseToSemester].
enum AddCourseResult { added, duplicate, basisMismatch }

class CGPACalculatorController extends ChangeNotifier {
  final CGPAService? _cgpaService;
  final CourseCatalogService? _coursesService;

  CGPACalculatorController({CGPAService? cgpaService, CourseCatalogService? coursesService})
      : _cgpaService = cgpaService,
        _coursesService = coursesService;

  CGPAService get _cgpa => _cgpaService ?? CGPAService();
  CourseCatalogService get _courses => _coursesService ?? CourseCatalogService();

  List<String> _semesters = [];
  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
  CGPAData _cgpaData = CGPAData();
  List<AllCourse> _allCourses = [];
  bool _isLoading = true;
  bool _isSaving = false;

  /// Semesters with unsaved edits. Saving one must not clear the others.
  final Set<String> _dirtySemesters = {};

  /// Edits per semester, so one made during a save stays flagged unsaved.
  final Map<String, int> _edits = {};

  void _markDirty(String semesterName) {
    _dirtySemesters.add(semesterName);
    _edits[semesterName] = (_edits[semesterName] ?? 0) + 1;
    // A phone can close the app at any moment, so don't wait for Save.
    _keepDraft().ignore();
  }

  /// Clears the flag for each of [saved] that wasn't edited since [before].
  void _markSaved(Iterable<String> saved, Map<String, int> before) {
    _dirtySemesters.removeWhere(
      (s) => saved.contains(s) && _edits[s] == before[s],
    );
  }

  /// Each semester as last loaded or saved.
  Map<String, String> _saved = {};

  String? get _draftKey {
    final account = _cgpa.accountId;
    return account == null
        ? null
        : '${StorageKeys.cgpaDraftPrefix}${account}_${_profileId ?? 'main'}';
  }

  /// Keeps the unsaved semesters on this device, or clears the copy when there
  /// are none.
  Future<void> _keepDraft() async {
    final key = _draftKey;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    if (_dirtySemesters.isEmpty) {
      await prefs.remove(key);
      return;
    }
    await prefs.setString(
      key,
      jsonEncode({
        for (final s in _dirtySemesters)
          if (_cgpaData.semesters[s] != null)
            s: {'was': _saved[s], 'now': _cgpaData.semesters[s]!.toJson()},
      }),
    );
  }

  /// Whether the last load brought back grades that had not been uploaded.
  bool get restoredDraft => _restoredDraft;
  bool _restoredDraft = false;

  /// Puts back semesters that never reached the account, except where the
  /// account has changed since.
  Future<void> _restoreDraft() async {
    _restoredDraft = false;
    final key = _draftKey;
    if (key == null) return;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(key);
      if (raw == null) return;
      (jsonDecode(raw) as Map<String, dynamic>).forEach((name, entry) {
        if (_cgpaData.unreadable.contains(name)) return;
        if (entry['was'] != _saved[name]) return;
        _cgpaData = _cgpaData.copyWith(
          semesters: {
            ..._cgpaData.semesters,
            name: SemesterData.fromJson(entry['now']),
          },
        );
        if (!_semesters.contains(name)) _insertSemester(name);
        _markDirty(name);
        _restoredDraft = true;
      });
      await _keepDraft();
    } catch (e) {
      SecureLogger.warning('CGPA', 'Unsaved grades could not be restored', {
        'error': e.toString(),
      });
    }
  }

  /// The record being edited: null is the main one, else a profile id.
  String? _profileId;
  List<CgpaProfile> _profiles = [];

  String? get profileId => _profileId;
  List<CgpaProfile> get profiles => _profiles;

  /// Name of the record on screen.
  String get profileName {
    if (_profileId == null) return mainProfileName;
    for (final p in _profiles) {
      if (p.id == _profileId) return p.name;
    }
    return mainProfileName;
  }

  static const mainProfileName = 'My record';

  List<String> get semesters => _semesters;
  CGPAData get cgpaData => _cgpaData;
  List<AllCourse> get allCourses => _allCourses;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;

  /// The record could not be read, so there is nothing safe to edit.
  bool get loadFailed => _loadFailed;
  bool _loadFailed = false;

  /// Whether any semester has unsaved edits.
  bool get hasUnsavedChanges => _dirtySemesters.isNotEmpty;

  Future<void> loadData() async {
    _isLoading = true;
    _loadFailed = false;
    notifyListeners();

    final List<Object> results;
    try {
      results = await Future.wait<Object>([
        _courses.fetchAllCourses(),
        _cgpa.loadAllCGPAData(profileId: _profileId),
        _cgpa.listProfiles(),
      ]);
    } catch (_) {
      _loadFailed = true;
      _isLoading = false;
      notifyListeners();
      return;
    }

    // Edits change these lists in place, and the service keeps the original.
    final loaded = results[1] as CGPAData;
    final cgpaData = loaded.copyWith(
      semesters: {
        for (final e in loaded.semesters.entries)
          e.key: e.value.copyWith(courses: [...e.value.courses]),
      },
    );
    _allCourses = results[0] as List<AllCourse>;
    _cgpaData = cgpaData;
    _profiles = results[2] as List<CgpaProfile>;
    // Deleted on another device: fall back to the main record.
    if (_profileId != null && !_profiles.any((p) => p.id == _profileId)) {
      _profileId = null;
      return loadData();
    }

    if (cgpaData.semesters.isNotEmpty) {
      _semesters = [...{...cgpaData.semesters.keys, ...cgpaData.unreadable}]
        ..sort(SemesterConstants.compare);
    } else {
      _semesters = List.from(CGPAService.defaultSemesters);
    }

    _dirtySemesters.clear();
    _saved = {
      for (final s in cgpaData.semesters.entries)
        s.key: jsonEncode(s.value.toJson()),
    };
    await _restoreDraft();
    // After the draft, which is matched against the record as it was saved.
    _cgpaData = _withListedGrading(_cgpaData);
    _isLoading = false;
    notifyListeners();
  }

  /// Saves every semester with changes. False if any is left unsaved.
  Future<bool> saveAll() async {
    for (final semester in _dirtySemesters.toList()) {
      await saveSemester(semester);
    }
    return !hasUnsavedChanges;
  }

  Future<SemesterSaveResult> saveSemester(String semesterName) async {
    if (_isSaving) return SemesterSaveResult.failed;

    final semesterData = _cgpaData.semesters[semesterName];
    if (semesterData == null) return SemesterSaveResult.nothingToSave;
    if (_cgpaData.unreadable.contains(semesterName)) {
      return SemesterSaveResult.unreadable;
    }

    final before = Map.of(_edits);
    final sent = jsonEncode(semesterData.toJson());
    _isSaving = true;
    notifyListeners();

    final success = await _cgpa.saveSemesterData(
      semesterName,
      semesterData,
      profileId: _profileId,
    );

    if (success) {
      _saved[semesterName] = sent;
      _markSaved([semesterName], before);
    }
    await _keepDraft();
    _isSaving = false;
    notifyListeners();
    return success ? SemesterSaveResult.saved : SemesterSaveResult.failed;
  }

  /// Whether the course list grades [courseCode] Good or Poor instead of A to E,
  /// as it does Environmental Studies.
  bool isGoodOrPoor(String courseCode) =>
      _allCourses.any((c) => c.courseCode == courseCode && c.type == 'ATC');

  /// Each course is saved with its kind of grade, and imports used to save every
  /// one as A to E. A letter grade already entered is left alone: changing it
  /// would change the CGPA.
  CGPAData _withListedGrading(CGPAData data) {
    final listed = {
      for (final c in _allCourses)
        if (c.type == 'ATC') c.courseCode,
    };
    return data.copyWith(
      semesters: {
        for (final e in data.semesters.entries)
          e.key: e.value.copyWith(
            courses: [
              for (final c in e.value.courses)
                listed.contains(c.courseCode) &&
                        !GradeConstants.isLetterGrade(c.grade)
                    ? c.copyWith(courseType: CourseType.atc)
                    : c,
            ],
          ),
      },
    );
  }

  /// Contact hours the catalogue gives [courseCode], 0 when it gives none.
  double _hoursOf(String courseCode) {
    for (final c in _allCourses) {
      if (c.courseCode == courseCode) return c.creditHours;
    }
    return 0;
  }

  /// Adds a course to the record, from whichever screen, in the units or credit
  /// hours the record already counts in.
  AddCourseResult addCourseToSemester(String semesterName, AllCourse course) {
    if (_cgpaData.semesters[semesterName]?.courses.any(
          (c) => c.courseCode == course.courseCode,
        ) ??
        false) {
      return AddCourseResult.duplicate;
    }

    final hours =
        course.creditHours > 0 ? course.creditHours : _hoursOf(course.courseCode);
    final revised = CGPAData.isRevisedCode(course.courseCode);
    var inHours = _cgpaData.isInCreditHours;
    if (inHours == null) {
      inHours = hours > 0 && (revised || course.creditValue <= 0);
    } else if (!inHours && revised && hours > 0) {
      // A 2026 student whose first courses went in as units.
      final restated = _cgpaData.inCreditHours(_hoursOf);
      if (restated != null) {
        _cgpaData = restated;
        inHours = true;
        // Saved one by one, so the others would stay in units.
        restated.semesters.keys.forEach(_markDirty);
      }
    }
    final weight = inHours ? hours : course.creditValue;
    if (weight <= 0 && (inHours || hours > 0)) {
      return AddCourseResult.basisMismatch;
    }

    final semester = _cgpaData.semesters[semesterName] ??
        SemesterData(semesterName: semesterName);
    semester.courses.add(CourseEntry(
      courseCode: course.courseCode,
      courseTitle: course.courseTitle,
      credits: weight,
      isInCreditHours: inHours,
      courseType:
          isGoodOrPoor(course.courseCode)
              ? CourseType.atc
              : CourseType.fromJson(course.type),
    ));
    _cgpaData.semesters[semesterName] = semester;
    _markDirty(semesterName);
    notifyListeners();
    return AddCourseResult.added;
  }

  /// Returns a way to put the course back, grade included.
  VoidCallback? removeCourseFromSemester(String semesterName, int index) {
    final semester = _cgpaData.semesters[semesterName];
    if (semester == null) return null;
    final removed = semester.courses.removeAt(index);
    final profile = _profileId;
    _markDirty(semesterName);
    notifyListeners();
    return () {
      final courses = _cgpaData.semesters[semesterName]?.courses;
      // Another record is open, or the course was added again since.
      if (courses == null || profile != _profileId ||
          courses.any((c) => c.courseCode == removed.courseCode)) { return; }
      courses.insert(index.clamp(0, courses.length), removed);
      _markDirty(semesterName);
      if (!_disposed) notifyListeners(); // the page may be closed by now
    };
  }

  void updateGrade(String semesterName, int courseIndex, String? grade) {
    final semester = _cgpaData.semesters[semesterName];
    if (semester != null && courseIndex < semester.courses.length) {
      final course = semester.courses[courseIndex];
      semester.courses[courseIndex] = course.copyWith(
        courseType:
            isGoodOrPoor(course.courseCode) &&
                    !GradeConstants.isLetterGrade(grade)
                ? CourseType.atc
                : null,
      )..grade = grade;
      _cgpaData.semesters[semesterName] = semester;
      _markDirty(semesterName);
      notifyListeners();
    }
  }

  /// False, with nothing changed, when the account still has the semester.
  Future<bool> removeSemester(String semesterName) async {
    final isSaved =
        _saved.containsKey(semesterName) ||
        _cgpaData.unreadable.contains(semesterName);
    if (isSaved &&
        !await _cgpa.deleteSemesterData(semesterName, profileId: _profileId)) {
      return false;
    }
    _saved.remove(semesterName);
    _semesters.remove(semesterName);
    _dirtySemesters.remove(semesterName);
    final updatedSemesters =
        Map<String, SemesterData>.from(_cgpaData.semesters);
    updatedSemesters.remove(semesterName);
    _cgpaData = _cgpaData.copyWith(semesters: updatedSemesters);
    notifyListeners();
    _keepDraft().ignore();
    return true;
  }

  /// Opens another record. Unsaved edits in the current one are dropped, so
  /// the screen asks first.
  Future<void> switchProfile(String? profileId) async {
    if (hasUnsavedChanges) {
      _dirtySemesters.clear();
      await _keepDraft();
    }
    _profileId = profileId;
    await loadData();
  }

  /// Creates a profile and opens it. False when the write failed.
  Future<bool> createProfile(String name, {bool copy = false}) async {
    final semesters = {
      for (final e in _cgpaData.semesters.entries)
        if (e.value.courses.isNotEmpty) e.key: e.value,
    };
    final id = await _cgpa.createProfile(name);
    if (id == null) return false;
    if (copy && semesters.isNotEmpty &&
        !await _cgpa.saveAllSemesters(semesters, profileId: id)) {
      await _cgpa.deleteProfile(id);
      return false;
    }
    await switchProfile(id);
    return true;
  }

  Future<bool> renameProfile(String name) async {
    final id = _profileId;
    if (id == null) return false;
    final ok = await _cgpa.renameProfile(id, name);
    if (ok) {
      _profiles = [
        for (final p in _profiles) p.id == id ? (id: id, name: name) : p,
      ];
      notifyListeners();
    }
    return ok;
  }

  /// Deletes the open profile and returns to the main record.
  Future<bool> deleteProfile() async {
    final id = _profileId;
    if (id == null) return false;
    final ok = await _cgpa.deleteProfile(id);
    if (ok) await switchProfile(null);
    return ok;
  }

  /// The regular semester to offer next: the first gap in the sequence, so a
  /// deleted one can come back.
  String nextNormalSemester() {
    for (final s in SemesterConstants.regular) {
      if (!_semesters.contains(s)) return s;
    }
    // Past the catalogue's last year (a long degree) — keep the pattern going.
    final last = SemesterConstants.regular.last.split('-');
    return '${int.parse(last[0]) + 1}-1';
  }

  /// Summer terms run from 1 without gaps, so offer the first missing one.
  String nextSummerTerm() {
    var n = 1;
    while (_semesters.contains('ST $n')) {
      n++;
    }
    return 'ST $n';
  }

  bool addSemester(String name) {
    if (name.isEmpty || _semesters.contains(name)) return false;
    _insertSemester(name);
    notifyListeners();
    return true;
  }

  /// Puts [name] at its place in the sequence, since [cumulativeCgpa] treats
  /// the last as the newest. Unknown names sort last.
  void _insertSemester(String name) => _semesters
    ..add(name)
    ..sort(SemesterConstants.compare);

  /// Where the newest semester with courses is, or the first one.
  int get latestIndex => max(
      0,
      _semesters.lastIndexWhere(
          (s) => _cgpaData.semesters[s]?.courses.isNotEmpty ?? false));

  double cumulativeCgpa(String upToSemester) {
    final semIndex = _semesters.indexOf(upToSemester);
    if (semIndex < 0) return 0.0;

    final subset = <String, SemesterData>{};
    for (int i = 0; i <= semIndex; i++) {
      final sem = _cgpaData.semesters[_semesters[i]];
      if (sem != null) subset[_semesters[i]] = sem;
    }
    final partial = CGPAData(semesters: subset);
    return partial.cgpa;
  }

  /// The later semester whose grade for [courseCode] counts instead, or null if
  /// this attempt stands.
  String? supersededBy(String semesterName, String courseCode) {
    final currentIdx = _semesters.indexOf(semesterName);
    if (currentIdx == -1) return null;
    String? by;
    for (var i = currentIdx + 1; i < _semesters.length; i++) {
      final later = _cgpaData.semesters[_semesters[i]];
      if (later != null &&
          later.courses.any(
            (c) => c.courseCode == courseCode && c.countsTowardCgpa,
          )) {
        by = _semesters[i];
      }
    }
    return by;
  }

  /// `leftOut` are the courses the record's units or credit hours ruled out.
  ({int added, List<String> leftOut}) importCoursesFromTimetable(
    Map<String, List<AllCourse>> selectedCourses,
  ) {
    int importedCount = 0;
    final leftOut = <String>[];

    for (final entry in selectedCourses.entries) {
      final semesterName = entry.key;
      final courses = entry.value;

      if (!_semesters.contains(semesterName)) {
        _insertSemester(semesterName);
      }

      for (final course in courses) {
        switch (addCourseToSemester(semesterName, course)) {
          case AddCourseResult.added:
            importedCount++;
          case AddCourseResult.basisMismatch:
            leftOut.add(course.courseCode);
          case AddCourseResult.duplicate:
            break;
        }
      }
    }

    notifyListeners();
    return (added: importedCount, leftOut: leftOut);
  }

  Future<({int importedCount, bool saveSuccess, List<String> leftOut})>
  importPerformanceSheetData(ParsedPerformanceSheet parsed) async {
    // The sheet replaces the semesters it fills; the rest of the record stays
    // and decides how the sheet is counted, unless it can switch to hours.
    final leftOut = <String>[];
    var importedData =
        PerformanceSheetParser.toCGPAData(parsed, _allCourses, leftOut: leftOut);
    final rest = CGPAData(semesters: {
      for (final e in _cgpaData.semesters.entries)
        if (!importedData.semesters.containsKey(e.key)) e.key: e.value,
    });
    final sheetInHours = importedData.isInCreditHours;
    final restInHours = rest.isInCreditHours;
    final recounted = <String>{};
    if (restInHours != null && sheetInHours != null && restInHours != sheetInHours) {
      final restated = sheetInHours ? rest.inCreditHours(_hoursOf) : null;
      if (restated != null) {
        _cgpaData = _cgpaData.copyWith(
          semesters: {..._cgpaData.semesters, ...restated.semesters},
        );
        recounted.addAll(restated.semesters.keys);
      } else {
        leftOut.clear();
        importedData = PerformanceSheetParser.toCGPAData(
          parsed,
          _allCourses,
          inHours: restInHours,
          leftOut: leftOut,
        );
      }
    }

    importedData = _withListedGrading(importedData);
    for (final entry in importedData.semesters.entries) {
      final semName = entry.key;
      final semData = entry.value;

      if (!_semesters.contains(semName)) {
        _insertSemester(semName);
      }

      _cgpaData = _cgpaData.copyWith(
        semesters: {
          ..._cgpaData.semesters,
          semName: semData,
        },
      );
    }

    notifyListeners();

    final semestersToSave = <String, SemesterData>{};
    for (final semName in {...importedData.semesters.keys, ...recounted}) {
      final data = _cgpaData.semesters[semName];
      if (data != null) semestersToSave[semName] = data;
    }
    final before = Map.of(_edits);
    final sent = {
      for (final s in semestersToSave.entries)
        s.key: jsonEncode(s.value.toJson()),
    };
    final success =
        await _cgpa.saveAllSemesters(semestersToSave, profileId: _profileId);
    if (success) {
      _saved.addAll(sent);
      _markSaved(semestersToSave.keys, before);
    } else {
      semestersToSave.keys.forEach(_markDirty);
      notifyListeners();
    }
    await _keepDraft();

    return (
      importedCount: parsed.totalCourses - leftOut.length,
      saveSuccess: success,
      leftOut: leftOut,
    );
  }

  /// Imports a degree's CDCs at [semester] into [targetSemester]. Returns how
  /// many were added and which the record's units or credit hours ruled out.
  /// [chosen] answers the optional CDCs; unanswered ones are skipped.
  Future<({int added, List<String> leftOut})> loadCDCs({
    required String primaryBranch,
    String? secondaryBranch,
    required String semester,
    required String targetSemester,
    Set<String> chosen = const {},
    int? batch,
  }) async {
    final courseGuideService = CourseGuideService();
    final cdcData = await courseGuideService.getCDCsForDegree(
      primaryBranch,
      secondaryBranch,
      semester: semester,
      batch: batch,
    );

    final cdcSlots = cdcData[semester] ?? <CourseGuideSlot>[];
    if (cdcSlots.isEmpty) return (added: 0, leftOut: const <String>[]);

    final unused = {...chosen};
    final cdcCourses = <CourseGuideEntry>[];
    for (final slot in cdcSlots) {
      if (!slot.isChoice) {
        cdcCourses.add(slot.first);
        continue;
      }
      for (final option in slot.options) {
        if (unused.remove(option.code)) {
          cdcCourses.add(option);
          break;
        }
      }
    }

    int importedCount = 0;
    final leftOut = <String>[];
    for (final cdcCourse in cdcCourses) {
      final existingSemester = _cgpaData.semesters[targetSemester];
      final courseExists = existingSemester?.courses
              .any((c) => c.courseCode == cdcCourse.code) ??
          false;

      if (!courseExists) {
        final masterService = CoursesMasterService();
        final title = cdcCourse.name.isNotEmpty
            ? cdcCourse.name
            : masterService.getTitle(cdcCourse.code);
        final allCourse = AllCourse(
          courseCode: cdcCourse.code,
          courseTitle: title,
          // The guide's one number is hours where no units are published.
          creditValue: cdcCourse.isInCreditHours ? 0 : cdcCourse.credits,
          creditHours: cdcCourse.isInCreditHours ? cdcCourse.credits : 0,
          type: 'Normal',
        );
        final result = addCourseToSemester(targetSemester, allCourse);
        if (result == AddCourseResult.added) importedCount++;
        if (result == AddCourseResult.basisMismatch) leftOut.add(cdcCourse.code);
      }
    }

    return (added: importedCount, leftOut: leftOut);
  }

  List<AllCourse> searchCourses(String pattern) {
    return _courses.searchCourses(_allCourses, pattern);
  }
}

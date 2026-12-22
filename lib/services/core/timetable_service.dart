import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../constants/app_constants.dart';
import '../../models/timetable.dart';
import '../../models/course.dart';
import '../../models/timetable_reconciliation.dart';
import 'account_scoped_cache.dart';
import 'clash_detector.dart';
import '../data/auth_service.dart';
import '../data/timetable_storage_service.dart';
import '../data/course_data_service.dart';
import '../data/campus_service.dart';
import '../data/config_service.dart';
import 'course_catalog_service.dart';
import '../ui/secure_logger.dart';

enum TimetableSaveOutcome {
  synced,
  savedLocally,
  savedLocallyAfterCloudFailure,
}

/// Merges account-scoped pending saves with cloud data. A local fallback only
/// wins when it is newer, so successfully synced cloud state remains primary.
List<Timetable> mergeTimetableCopies(
  List<Timetable> cloud,
  List<Timetable> local,
) {
  final merged = {for (final timetable in cloud) timetable.id: timetable};
  for (final timetable in local) {
    final existing = merged[timetable.id];
    if (existing == null || timetable.updatedAt.isAfter(existing.updatedAt)) {
      merged[timetable.id] = timetable;
    }
  }
  final result = merged.values.toList();
  result.sort((a, b) => a.createdAt.compareTo(b.createdAt));
  return result;
}

/// The timetable to open on when the student has not picked one: this term's,
/// on the campus the app is set to, edited most recently. The list is in
/// creation order, so its first entry was often two semesters old.
Timetable? defaultTimetable(List<Timetable> timetables) {
  int rank(Timetable t) =>
      (ConfigService().isPastTerm(t.term) ? 0 : 2) +
      (t.campus == CampusService.currentCampus ? 1 : 0);
  Timetable? best;
  for (final t in timetables) {
    if (best == null ||
        rank(t) > rank(best) ||
        (rank(t) == rank(best) && t.updatedAt.isAfter(best.updatedAt))) {
      best = t;
    }
  }
  return best;
}

Timetable? newestTimetableCopy(Timetable? cloud, Timetable? local) {
  if (cloud == null) return local;
  if (local == null) return cloud;
  return local.updatedAt.isAfter(cloud.updatedAt) ? local : cloud;
}

/// Copies guest timetables into the signed-in account and drops each local
/// guest copy once the account holds it, so it is neither offered again nor
/// left to drift from the account copy. The id is kept, so a repeated run
/// writes the same document instead of a duplicate, and an id the account
/// already has is never re-uploaded: that copy may have been edited since.
/// A failed upload keeps its local copy. Returns how many of [guest] the
/// account now holds.
Future<int> copyGuestTimetables(
  List<Timetable> guest, {
  required Set<String> accountIds,
  required Future<bool> Function(Timetable) upload,
  required Future<void> Function(String id) removeLocal,
}) async {
  var inAccount = 0;
  for (final timetable in guest) {
    if (!accountIds.contains(timetable.id) && !await upload(timetable)) {
      continue;
    }
    inAccount++;
    await removeLocal(timetable.id);
  }
  return inAccount;
}

class TimetableService {
  static final TimetableService _instance = TimetableService._internal();
  factory TimetableService() => _instance;
  TimetableService._internal();

  final AuthService _authService = AuthService();
  final TimetableStorageService _firestoreService = TimetableStorageService();
  final CourseDataService _courseDataService = CourseDataService();
  final CourseCatalogService _allCourseService = CourseCatalogService();

  final AccountScopedCache<List<Timetable>> _cachedTimetables =
      AccountScopedCache<List<Timetable>>();

  String get _cacheOwner {
    final uid = _authService.userDocId;
    return uid == null ? 'guest' : 'user:$uid';
  }

  /// Guest keys when [guest], else the signed-in account's (guest when
  /// signed out).
  String? _localOwner(bool guest) => guest ? null : _authService.userDocId;

  String _localListKeyFor(bool guest) {
    final uid = _localOwner(guest);
    return uid == null
        ? StorageKeys.userTimetablesList
        : '${StorageKeys.userTimetablesList}_$uid';
  }

  String _localKeyFor(String id, bool guest) {
    final uid = _localOwner(guest);
    return uid == null ? 'timetable_$id' : 'timetable_${uid}_$id';
  }

  String get _localTimetableListKey => _localListKeyFor(false);
  String _localTimetableKey(String id) => _localKeyFor(id, false);

  /// Bumped by every invalidation. A list read only caches its result if no
  /// write invalidated the list while it was reading: a read overlapping a
  /// save used to cache the pre-save list until the next save or reload.
  static int _listGeneration = 0;

  /// Changes whenever a saved timetable or the campus does. Tabs stay alive
  /// while hidden, so they compare this on return to know if they are stale.
  static String get listStamp =>
      '$_listGeneration|${CampusService.campusId}';

  void invalidateCache() {
    _listGeneration++;
    _cachedTimetables.clear();
  }
  
  // Save timetable using Firestore for authenticated users or local storage for guests.
  Future<TimetableSaveOutcome> saveTimetable(Timetable timetable) async {
    invalidateCache();
    final perfSw = Stopwatch()..start();
    final updatedTimetable = timetable.copyWith(updatedAt: DateTime.now());
    try {
      if (_authService.isAuthenticated) {
        var synced = false;
        try {
          synced = await _firestoreService.saveTimetable(updatedTimetable);
        } catch (e) {
          SecureLogger.error(
            'TIMETABLE_SVC',
            'Cloud save threw before local fallback',
            e,
          );
        }
        if (synced) {
          try {
            await _removeLocalTimetableCopy(updatedTimetable.id);
          } catch (e) {
            SecureLogger.warning(
              'TIMETABLE_SVC',
              'Cloud save succeeded but pending-copy cleanup failed: $e',
            );
          }
          return TimetableSaveOutcome.synced;
        }

        SecureLogger.warning(
          'TIMETABLE_SVC',
          'Cloud save failed; saving an account-scoped local fallback',
        );
        await saveTimetableToStorage(updatedTimetable);
        await _addTimetableToList(updatedTimetable.id);
        return TimetableSaveOutcome.savedLocallyAfterCloudFailure;
      }

      await saveTimetableToStorage(updatedTimetable);
      await _addTimetableToList(updatedTimetable.id);
      return TimetableSaveOutcome.savedLocally;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Failed to persist timetable', e);
      rethrow;
    } finally {
      // Again after the write: a list read that started after the first
      // invalidation but before this write landed read the old copy.
      invalidateCache();
      perfSw.stop();
      SecureLogger.performance('save_timetable', perfSw.elapsed);
    }
  }

  // Load timetable using Firestore for authenticated users or local storage for guests
  Future<Timetable> loadTimetable() async {
    try {
      Timetable? timetable;
      
      // If user is authenticated, try to load from Firestore
      if (_authService.isAuthenticated) {
        timetable = await _firestoreService.loadTimetable();
        timetable ??= await _loadFromLocalStorage();
      } else {
        // Guest user - load from local storage
        timetable = await _loadFromLocalStorage();
      }

      // If no timetable found, create a new one
      if (timetable == null) {
        final now = DateTime.now();
        timetable = Timetable(
          id: now.millisecondsSinceEpoch.toString(),
          name: 'My Timetable',
          createdAt: now,
          updatedAt: now,
          campus: CampusService.currentCampus,
          availableCourses: [],
          selectedSections: [],
          clashWarnings: [],
        );
      }
      
      // Set the campus to match the timetable's campus
      if (CampusService.currentCampus != timetable.campus) {
        await CampusService.setCampus(timetable.campus);
      }

      // Always check for updated courses from Firestore
      await _loadCoursesFromFirestore(timetable);

      return timetable;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error loading timetable: $e');
      final now = DateTime.now();
      final timetable = Timetable(
        id: now.millisecondsSinceEpoch.toString(),
        name: 'My Timetable',
        createdAt: now,
        updatedAt: now,
        campus: CampusService.currentCampus,
        availableCourses: [],
        selectedSections: [],
        clashWarnings: [],
      );
      await _loadCoursesFromFirestore(timetable);
      return timetable;
    }
  }

  /// The most recently edited timetable in local storage.
  ///
  /// This used to read only the pre-multi-timetable `user_timetable_data` key,
  /// which nothing writes any more, so every guest visit opened a fresh empty
  /// "My Timetable" and the saved one sat unlisted in storage.
  Future<Timetable?> _loadFromLocalStorage() async {
    final listed = await _getAllTimetablesFromLocalStorage();
    if (listed.isNotEmpty) {
      return listed.reduce((a, b) => b.updatedAt.isAfter(a.updatedAt) ? b : a);
    }
    try {

      final prefs = await SharedPreferences.getInstance();
      final data = prefs.getString(StorageKeys.userTimetableData);

      if (data == null) {
        return null;
      } else {
        final jsonData = jsonDecode(data);
        return Timetable.fromJson(jsonData);
      }
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error loading timetable from local storage: $e');
      return null;
    }
  }

  Future<void> _hydrateCourses(
    List<Timetable> timetables,
    Future<List<Course>> coursesFuture,
  ) async {
    try {
      final courses = await coursesFuture;
      if (courses.isEmpty) return;
      final currentCampus = CampusService.currentCampus;
      for (final timetable in timetables) {
        if (timetable.campus == currentCampus &&
            timetable.availableCourses.isEmpty) {
          timetable.availableCourses.addAll(courses);
        }
      }
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error hydrating courses: $e');
    }
  }

  /// Reconciles [timetable] with the current academic term, and refreshes its
  /// clash warnings when it still belongs to that term.
  ///
  /// A timetable from a past term is left exactly as saved. Its sections were
  /// chosen from a catalog that no longer applies — the student is taking
  /// different courses now — so recomputing clashes would mix this semester's
  /// exam dates into last semester's grid and report conflicts that do not
  /// exist. Such timetables are historical records; [ConfigService.isPastTerm]
  /// keeps them out of the live list.
  ///
  /// Unstamped timetables adopt the current term, so introducing term tracking
  /// never retroactively archives anything.
  void applyCurrentTerm(Timetable timetable) {
    final config = ConfigService();

    if (config.isPastTerm(timetable.term)) {
      SecureLogger.info('TIMETABLE_SVC', 'Timetable is from a past term', {
        'timetableTerm': timetable.term,
        'currentTerm': config.currentTerm,
      });
      return;
    }

    if (timetable.term == null && config.currentTerm.isNotEmpty) {
      timetable.term = config.currentTerm;
    }

    // Recompute against the catalog just loaded rather than trusting the stored
    // warnings: exam dates can move within a term, so a timetable that started
    // clean may have become clashing while closed.
    timetable.clashWarnings
      ..clear()
      ..addAll(ClashDetector.detectClashes(
        timetable.selectedSections,
        timetable.availableCourses,
      ));
  }

  /// Compares each saved selection against the freshly loaded catalogue,
  /// rewriting the embedded section in place when its details moved and flagging
  /// selections whose section (or course) is gone. Nothing is dropped — a
  /// removed section stays selected so the student never silently loses a course
  /// — the returned report just records what to surface.
  @visibleForTesting
  static TimetableReconciliation reconcileSelections(Timetable timetable) {
    final byCode = <String, Course>{
      for (final c in timetable.availableCourses) c.courseCode: c,
    };
    final changes = <SectionChange>[];

    for (var i = 0; i < timetable.selectedSections.length; i++) {
      final sel = timetable.selectedSections[i];
      final course = byCode[sel.courseCode];
      // Added without a section and the course still has none: nothing moved.
      if (sel.sectionId == Section.unlistedId &&
          course != null &&
          course.sections.isEmpty) {
        continue;
      }
      final fresh = course?.sections
          .cast<Section?>()
          .firstWhere((s) => s!.sectionId == sel.sectionId, orElse: () => null);

      if (fresh == null) {
        changes.add(SectionChange(
          courseCode: sel.courseCode,
          courseTitle: course?.courseTitle ?? sel.courseCode,
          sectionId: sel.sectionId,
          changedFields: const [],
          oldSection: sel.section,
          newSection: null,
        ));
        continue;
      }

      final diff = _sectionDiff(sel.section, fresh);
      if (diff.isEmpty) continue;

      changes.add(SectionChange(
        courseCode: sel.courseCode,
        courseTitle: course!.courseTitle,
        sectionId: sel.sectionId,
        changedFields: diff,
        oldSection: sel.section,
        newSection: fresh,
      ));
      // Adopt the corrected data so the grid, clashes and exports are accurate.
      timetable.selectedSections[i] = SelectedSection(
        courseCode: sel.courseCode,
        sectionId: sel.sectionId,
        section: fresh,
        comCode: sel.comCode,
      );
    }

    return TimetableReconciliation(changes);
  }

  /// Human-readable labels for the fields that differ between a saved section
  /// and its fresh counterpart. Empty when they are equivalent.
  static List<String> _sectionDiff(Section saved, Section fresh) {
    final fields = <String>[];
    if (saved.instructor.trim() != fresh.instructor.trim()) {
      fields.add('Instructor');
    }
    if (saved.room.trim() != fresh.room.trim()) fields.add('Room');
    if (!_sameTiming(saved, fresh)) fields.add('Timing');
    return fields;
  }

  /// Order-insensitive comparison of when two sections meet, by their set of
  /// (day, hour) slots — schedule entries can be split or reordered on re-parse
  /// without the actual timing having changed.
  static bool _sameTiming(Section a, Section b) {
    Set<String> slots(Section s) => {
          for (final e in s.schedule)
            for (final d in e.days)
              for (final h in e.hours) '${d.index}:$h',
        };
    final sa = slots(a);
    final sb = slots(b);
    return sa.length == sb.length && sa.containsAll(sb);
  }

  Future<void> _loadCoursesFromFirestore(Timetable timetable) async {
    try {
      // Try to fetch courses directly without checking metadata first
      final courses = await _courseDataService.fetchCourses();

      if (courses.isEmpty) {
        throw Exception('No course data found in Firestore. Please ensure the upload script has been run successfully.');
      }

      // Clear existing courses before adding new ones
      timetable.availableCourses.clear();
      timetable.availableCourses.addAll(courses);

      // Refresh saved selections against the catalogue just loaded. A past-term
      // timetable is a historical record built from a catalogue that no longer
      // applies, so it is never reconciled — its saved sections stay frozen.
      final reconciliation = ConfigService().isPastTerm(timetable.term)
          ? null
          : reconcileSelections(timetable);
      timetable.reconciliation = reconciliation;

      applyCurrentTerm(timetable);

      // Hydrating availableCourses only touches derived, in-memory state, and
      // neither storage form embeds the catalog now, so a signed-in write-back
      // would normally persist nothing new while costing a document write on
      // every open. The exception is a reconcile that actually rewrote embedded
      // section data: persisting it once (preserving updatedAt, so the list
      // doesn't reorder) is what makes the "what changed" notice fire exactly
      // once rather than on every open. The guest save is kept unconditionally
      // because it is cheap (slim JSON) and also migrates old catalog-embedded
      // saves down to the slim format on first open.
      if (!_authService.isAuthenticated) {
        await saveTimetableToStorage(timetable);
        // Listed, or the next visit can't find it (see _loadFromLocalStorage).
        await _addTimetableToList(timetable.id);
      } else if (reconciliation?.hasChanges ?? false) {
        // Direct write, not saveTimetable(), so updatedAt is preserved.
        await _firestoreService.saveTimetable(timetable);
      }
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error loading courses from Firestore: $e');
      
      // Show a more user-friendly error message
      String userMessage = 'Failed to load course data.';
      if (e.toString().contains('Permission denied')) {
        userMessage = 'Access denied to course data. Please check your internet connection and try again.';
      } else if (e.toString().contains('Network connection error')) {
        userMessage = 'Network connection error. Please check your internet connection and try again.';
      } else if (e.toString().contains('No course data found')) {
        userMessage = 'Course data is not available. Please contact the administrator.';
      }
      
      throw Exception(userMessage);
    }
  }

  /// Adds a section and persists the timetable. The returned [AddSectionCheck]
  /// explains any refusal; pass [allowExamClash] to override an exam collision.
  Future<AddSectionCheck> addSection(
    String courseCode,
    String sectionId,
    Timetable timetable, {
    bool allowExamClash = false,
  }) async {
    try {
      final course = timetable.availableCourses.firstWhere(
        (c) => c.courseCode == courseCode,
        orElse: () => throw Exception('Course not found: $courseCode'),
      );

      final section = course.addableSections.firstWhere(
        (s) => s.sectionId == sectionId,
        orElse: () => throw Exception('Section not found: $sectionId'),
      );

      final newSelection = SelectedSection(
        courseCode: courseCode,
        sectionId: sectionId,
        section: section,
        // A course printed both ways has to say which row it was taken under,
        // or it is read back as the first one, normally units.
        comCode: course.hasVariantChoice
            ? course.variantOn(timetable.creditBasis)?.comCode
            : null,
      );

      final check = ClashDetector.evaluateAdd(
        newSelection,
        timetable.selectedSections,
        timetable.availableCourses,
        allowExamClash: allowExamClash,
      );

      if (check.isAllowed) {
        timetable.selectedSections.add(newSelection);
        timetable.clashWarnings.clear();
        timetable.clashWarnings.addAll(
          ClashDetector.detectClashes(timetable.selectedSections, timetable.availableCourses)
        );
        await saveTimetable(timetable);
      } else {
        _logRefusal('addSection', courseCode, sectionId, check, allowExamClash);
      }
      return check;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error in addSection: $e', e, null, {
        'courseCode': courseCode,
        'sectionId': sectionId,
      });
      rethrow;
    }
  }

  /// Records why an add was refused, so a "why can't I add this?" report can be
  /// answered from logs without reproducing the user's timetable.
  void _logRefusal(
    String origin,
    String courseCode,
    String sectionId,
    AddSectionCheck check,
    bool allowExamClash,
  ) {
    SecureLogger.info(
      'TIMETABLE_SVC',
      '$origin refused $courseCode-$sectionId (${check.blockedBy!.name}): ${check.message}',
      {
        'courseCode': courseCode,
        'sectionId': sectionId,
        'reason': check.blockedBy!.name,
        'conflictingCourses': check.conflictingCourses,
        'overridable': check.isOverridable,
        'examClashAllowed': allowExamClash,
      },
    );
  }

  Future<void> removeSection(String courseCode, String sectionId, Timetable timetable) async {
    timetable.selectedSections.removeWhere(
      (s) => s.courseCode == courseCode && s.sectionId == sectionId,
    );
    timetable.clashWarnings.clear();
    timetable.clashWarnings.addAll(
      ClashDetector.detectClashes(timetable.selectedSections, timetable.availableCourses)
    );
    await saveTimetable(timetable);
  }

  // Non-saving versions for manual save functionality
  /// In-memory counterpart of [addSection]; the caller persists separately.
  AddSectionCheck addSectionWithoutSaving(
    String courseCode,
    String sectionId,
    Timetable timetable, {
    bool allowExamClash = false,
    bool allowSectionClash = false,
  }) {
    try {
      final course = timetable.availableCourses.firstWhere(
        (c) => c.courseCode == courseCode,
        orElse: () => throw Exception('Course not found: $courseCode'),
      );

      final section = course.addableSections.firstWhere(
        (s) => s.sectionId == sectionId,
        orElse: () => throw Exception('Section not found: $sectionId'),
      );

      final newSelection = SelectedSection(
        courseCode: courseCode,
        sectionId: sectionId,
        section: section,
        // A course printed both ways has to say which row it was taken under,
        // or it is read back as the first one, normally units.
        comCode: course.hasVariantChoice
            ? course.variantOn(timetable.creditBasis)?.comCode
            : null,
      );

      final check = ClashDetector.evaluateAdd(
        newSelection,
        timetable.selectedSections,
        timetable.availableCourses,
        allowExamClash: allowExamClash,
        allowSectionClash: allowSectionClash,
      );

      if (check.isAllowed) {
        timetable.selectedSections.add(newSelection);
        timetable.clashWarnings.clear();
        timetable.clashWarnings.addAll(
          ClashDetector.detectClashes(timetable.selectedSections, timetable.availableCourses)
        );
      } else {
        _logRefusal('addSectionWithoutSaving', courseCode, sectionId, check, allowExamClash);
      }
      return check;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error in addSectionWithoutSaving: $e', e, null, {
        'courseCode': courseCode,
        'sectionId': sectionId,
      });
      rethrow;
    }
  }

  void removeSectionWithoutSaving(String courseCode, String sectionId, Timetable timetable) {
    timetable.selectedSections.removeWhere(
      (s) => s.courseCode == courseCode && s.sectionId == sectionId,
    );
    timetable.clashWarnings.clear();
    timetable.clashWarnings.addAll(
      ClashDetector.detectClashes(timetable.selectedSections, timetable.availableCourses)
    );
  }

  List<TimetableSlot> generateTimetableSlots(List<SelectedSection> selectedSections, List<Course> availableCourses, {Campus? campus}) {
    if (selectedSections.isEmpty) return const [];
    final courseIndex = {
      for (final c in availableCourses) c.courseCode: c,
    };
    final List<TimetableSlot> slots = [];

    for (var selectedSection in selectedSections) {
      // Find the course title with improved fallback
      final course = courseIndex[selectedSection.courseCode];
      final String courseTitle;
      if (course != null) {
        courseTitle = course.courseTitle;
      } else {
        courseTitle = _allCourseService.getCachedCourseTitle(
              selectedSection.courseCode,
              campus: campus,
            ) ??
            selectedSection.courseCode;
      }

      // Use the new schedule structure to handle different hours for different days
      for (var scheduleEntry in selectedSection.section.schedule) {
        for (var day in scheduleEntry.days) {
          slots.add(TimetableSlot(
            day: day,
            hours: scheduleEntry.hours,
            courseCode: selectedSection.courseCode,
            courseTitle: courseTitle,
            sectionId: selectedSection.sectionId,
            instructor: selectedSection.section.instructor,
            room: selectedSection.section.room,
          ));
        }
      }
    }

    return slots;
  }

  // Check for incomplete course selections (missing L, P, or T sections)
  List<String> getIncompleteSelectionWarnings(List<SelectedSection> selectedSections, List<Course> availableCourses) {
    if (selectedSections.isEmpty) return const [];
    final courseIndex = {
      for (final c in availableCourses) c.courseCode: c,
    };
    final List<String> warnings = [];

    // Group selected sections by course code
    final Map<String, List<SelectedSection>> courseSelections = {};
    for (var selection in selectedSections) {
      (courseSelections[selection.courseCode] ??= []).add(selection);
    }

    // Check each course for missing section types
    for (var entry in courseSelections.entries) {
      final courseCode = entry.key;
      final selections = entry.value;

      // Find the course to see what sections are available
      final course = courseIndex[courseCode];
      if (course == null || course.sections.isEmpty) continue;

      // Check what section types are available for this course
      final availableSectionTypes = course.sections.map((s) => s.type).toSet();

      // Check what section types are selected
      final selectedSectionTypes = selections.map((s) => s.section.type).toSet();

      // Find missing section types
      final missingSectionTypes = availableSectionTypes.difference(selectedSectionTypes);

      for (var missingType in missingSectionTypes) {
        warnings.add('$courseCode ${missingType.name} not selected');
      }
    }

    return warnings;
  }

  // Multiple timetables functionality
  Future<List<Timetable>> getAllTimetables() async {
    final cacheOwner = _cacheOwner;
    final cached = _cachedTimetables.read(cacheOwner);
    if (cached != null) return cached;
    final generation = _listGeneration;

    final perfSw = Stopwatch()..start();
    try {
      List<Timetable> timetables = [];

      // Started before the timetable fetch so the two network loads overlap.
      // Errors are held in the future and surface in _hydrateCourses, so an
      // early throw below cannot leave this one unhandled.
      final coursesFuture = _courseDataService.fetchCourses();
      coursesFuture.ignore();

      if (_authService.isAuthenticated) {
        final pending = await _getAllTimetablesFromLocalStorage();
        final List<Timetable> cloud;
        try {
          cloud = await _firestoreService.getAllTimetables();
        } catch (_) {
          // Copies still waiting to upload are better than nothing, but they
          // are not the whole list, so they are not cached as it.
          if (pending.isEmpty) rethrow;
          await _hydrateCourses(pending, coursesFuture);
          return pending;
        }
        timetables = mergeTimetableCopies(cloud, pending);
        _retryPendingUploads(
          pending.where((p) => timetables.any((t) => identical(t, p))),
        );
      } else {
        timetables = await _getAllTimetablesFromLocalStorage();
      }

      // Always hydrate: neither the Firestore form (toFirestoreJson) nor the
      // local form (toJson) embeds the catalog any more, so list entries load
      // with an empty availableCourses and need it filled from CourseDataService
      // before clash counts or the course panel can render.
      await _hydrateCourses(timetables, coursesFuture);

      // If no timetables exist, try to migrate from old format or create a default one
      if (timetables.isEmpty) {
        // Try to migrate from old timetable format
        final oldTimetable = _authService.isAuthenticated
            ? null
            : await _migrateFromOldFormat();
        if (oldTimetable != null) {
          timetables.add(oldTimetable);
        } else {
          final defaultTimetable = await createNewTimetable("My Timetable");
          timetables.add(defaultTimetable);
        }
      }

      if (generation == _listGeneration) {
        _cachedTimetables.write(cacheOwner, timetables);
      }
      return timetables;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error getting all timetables: $e');
      rethrow;
    } finally {
      perfSw.stop();
      SecureLogger.performance('get_all_timetables', perfSw.elapsed);
    }
  }

  Future<List<Timetable>> _getAllTimetablesFromLocalStorage({
    bool guest = false,
  }) async {
    try {

      final prefs = await SharedPreferences.getInstance();
      final timetableIds = prefs.getStringList(_localListKeyFor(guest)) ?? [];

      List<Timetable> timetables = [];
      for (String id in timetableIds) {
        final data = prefs.getString(_localKeyFor(id, guest));
        if (data != null) {
          try {
            final jsonData = jsonDecode(data);
            final timetable = Timetable.fromJson(jsonData);
            timetables.add(timetable);
          } catch (e) {
            SecureLogger.error('TIMETABLE_SVC', 'Error parsing timetable $id: $e');
          }
        }
      }

      return timetables;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error loading timetables from local storage: $e');
      return [];
    }
  }

  /// [creditBasis] is what the new timetable counts in. Passed by every caller
  /// that already knows — a generator run, a sample, an imported share — because
  /// defaulting to units silently restates a 2026-batch timetable as a
  /// 2025-batch one, and the editor then refuses to add any more hours courses
  /// to it.
  Future<Timetable> createNewTimetable(
    String name, {
    CreditBasis creditBasis = CreditBasis.units,
  }) async {
    invalidateCache();
    final now = DateTime.now();
    final id = now.millisecondsSinceEpoch.toString();
    
    // Load available courses
    List<Course> courses = [];
    try {
      courses = await _courseDataService.fetchCourses();
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error loading courses for new timetable: $e');
    }
    
    final timetable = Timetable(
      id: id,
      name: name,
      createdAt: now,
      updatedAt: now,
      campus: CampusService.currentCampus,
      availableCourses: courses,
      selectedSections: [],
      clashWarnings: [],
      creditBasis: creditBasis,
      // Stamped at creation so a rollover can later tell this timetable apart
      // from one built against the new catalog.
      term: ConfigService().currentTerm.isEmpty ? null : ConfigService().currentTerm,
    );
    
    try {
      if (_authService.isAuthenticated) {
        final success = await _firestoreService.saveTimetable(timetable);
        if (!success) {
          SecureLogger.error('TIMETABLE_SVC', 'Failed to save new timetable to Firestore, falling back to local storage');
          await saveTimetableToStorage(timetable);
          await _addTimetableToList(id);
        }
      } else {
        await saveTimetableToStorage(timetable);
        await _addTimetableToList(id);
      }
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error saving new timetable: $e');
      rethrow;
    }
    
    return timetable;
  }

  Future<void> saveTimetableToStorage(Timetable timetable) async {
    try {

      final prefs = await SharedPreferences.getInstance();
      final data = jsonEncode(timetable.toJson());
      final key = _localTimetableKey(timetable.id);

      await prefs.setString(key, data);

      // Verify it was saved
      final savedData = prefs.getString(key);
      if (savedData == null) {
        throw Exception('Failed to save timetable to storage');
      }
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error saving timetable to storage: $e');
      rethrow;
    }
  }

  Future<void> _addTimetableToList(String id) async {
    try {

      final prefs = await SharedPreferences.getInstance();
      final timetableIds = prefs.getStringList(_localTimetableListKey) ?? [];

      if (!timetableIds.contains(id)) {
        timetableIds.add(id);
        await prefs.setStringList(_localTimetableListKey, timetableIds);
      }
      } catch (e) {
        SecureLogger.error('TIMETABLE_SVC', 'Error adding timetable to list: $e');
        rethrow;
      }
    }

  /// A signed-in user's local copy is a cloud save that failed, and nothing
  /// else retries it: the editor reopened it looking saved while other devices
  /// kept the older cloud copy. Each time one is read back as the newest copy,
  /// try the upload again, and drop the local copy once the cloud has it.
  void _retryPendingUploads(Iterable<Timetable> pending) {
    for (final timetable in pending) {
      unawaited(() async {
        try {
          if (!await _firestoreService.saveTimetable(timetable)) return;
          // Only the copy just uploaded: a newer failed save may have
          // replaced it meanwhile, and that one still needs the cloud.
          final prefs = await SharedPreferences.getInstance();
          final raw = prefs.getString(_localTimetableKey(timetable.id));
          if (raw == null) return;
          final stored = Timetable.fromJson(jsonDecode(raw));
          if (stored.updatedAt != timetable.updatedAt) return;
          await _removeLocalTimetableCopy(timetable.id);
          invalidateCache();
        } catch (e) {
          SecureLogger.warning('TIMETABLE_SVC', 'Pending upload retry failed', {
            'error': e.toString(),
          });
        }
      }());
    }
  }

    Future<void> _removeLocalTimetableCopy(String id, {bool guest = false}) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_localKeyFor(id, guest));
      final listKey = _localListKeyFor(guest);
      final timetableIds = prefs.getStringList(listKey) ?? [];
      if (timetableIds.remove(id)) {
        await prefs.setStringList(listKey, timetableIds);
      }
    }

  /// Timetables made as a guest on this device that a signed-in user has not
  /// yet been asked about. Empty ones are skipped: every guest visit makes an
  /// empty "My Timetable", which is not work worth offering.
  Future<List<Timetable>> guestTimetablesToImport() async {
    if (!_authService.isAuthenticated) return [];
    final prefs = await SharedPreferences.getInstance();
    final declined =
        prefs.getStringList(StorageKeys.guestImportDeclined) ?? const [];
    final guest = await _getAllTimetablesFromLocalStorage(guest: true);
    return guest
        .where((t) =>
            t.selectedSections.isNotEmpty && !declined.contains(t.id))
        .toList();
  }

  Future<int> importGuestTimetables(List<Timetable> guest) async {
    invalidateCache();
    try {
      final accountIds = {
        for (final t in await _firestoreService.getAllTimetables()) t.id,
      };
      return await copyGuestTimetables(
        guest,
        accountIds: accountIds,
        upload: _firestoreService.saveTimetable,
        removeLocal: (id) => _removeLocalTimetableCopy(id, guest: true),
      );
    } finally {
      invalidateCache(); // see saveTimetable
    }
  }

  /// "Not now": these stay guest-only on this device and are not offered
  /// again. Guest timetables made later still get their own offer.
  Future<void> declineGuestImport(List<Timetable> guest) async {
    final prefs = await SharedPreferences.getInstance();
    final declined = {
      ...?prefs.getStringList(StorageKeys.guestImportDeclined),
      ...guest.map((t) => t.id),
    };
    await prefs.setStringList(
      StorageKeys.guestImportDeclined,
      declined.toList(),
    );
  }

  /// The newest saved copy of [id], cloud or local, without its catalogue.
  Future<Timetable?> _fetchTimetable(String id) async {
    Timetable? cloud;
    if (_authService.isAuthenticated) {
      cloud = await _firestoreService.getTimetableById(id);
    }

    Timetable? local;
    final prefs = await SharedPreferences.getInstance();
    final data = prefs.getString(_localTimetableKey(id));
    if (data != null) {
      local = Timetable.fromJson(jsonDecode(data));
    }

    final timetable = newestTimetableCopy(cloud, local);
    if (timetable == null) return null;
    if (_authService.isAuthenticated && identical(timetable, local)) {
      _retryPendingUploads([timetable]);
    }
    return timetable;
  }

  /// Opens [id] for editing: the app follows it to its campus and its courses
  /// are loaded. Anything that only needs the saved copy uses [_fetchTimetable].
  Future<Timetable?> getTimetableById(String id) async {
    try {
      final timetable = await _fetchTimetable(id);
      if (timetable == null) return null;

      if (CampusService.currentCampus != timetable.campus) {
        await CampusService.setCampus(timetable.campus);
      }
      await _loadCoursesFromFirestore(timetable);
      return timetable;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error getting timetable by id: $e');
      return null;
    }
  }

  Future<void> deleteTimetable(String id) async {
    invalidateCache();
    try {
      if (_authService.isAuthenticated) {
        final success = await _firestoreService.deleteTimetableById(id);
        if (!success) {
          SecureLogger.error('TIMETABLE_SVC', 'Failed to delete timetable from Firestore');
        }
      }

      // Also delete the guest or account-scoped pending copy.
      await _removeLocalTimetableCopy(id);
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error deleting timetable: $e');
    }
    invalidateCache(); // see saveTimetable
  }

  Future<Timetable> duplicateTimetable(Timetable sourceTimetable, String newName) async {
    invalidateCache();
    final now = DateTime.now();
    final newId = now.millisecondsSinceEpoch.toString();
    
    final duplicatedTimetable = sourceTimetable.duplicateAs(
      id: newId,
      name: newName,
      at: now,
    );
    
    try {
      if (_authService.isAuthenticated) {
        final success = await _firestoreService.saveTimetable(duplicatedTimetable);
        if (!success) {
          SecureLogger.error('TIMETABLE_SVC', 'Failed to save duplicated timetable to Firestore, falling back to local storage');
          await saveTimetableToStorage(duplicatedTimetable);
          await _addTimetableToList(newId);
        }
      } else {
        await saveTimetableToStorage(duplicatedTimetable);
        await _addTimetableToList(newId);
      }

    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error saving duplicated timetable: $e');
      rethrow;
    }
    
    return duplicatedTimetable;
  }

  Future<void> updateTimetableName(String id, String newName) async {
    final timetable = await _fetchTimetable(id);
    if (timetable == null) throw Exception('Timetable not found');
    await saveTimetable(
      timetable.copyWith(name: newName, updatedAt: DateTime.now()),
    );
  }

  // Migration method to convert old timetable format to new format
  Future<Timetable?> _migrateFromOldFormat() async {
    try {

      final prefs = await SharedPreferences.getInstance();
      final oldData = prefs.getString(StorageKeys.userTimetableData);

      if (oldData != null) {
        final jsonData = jsonDecode(oldData);
        
        // Check if this is old format (missing id, name, etc.)
        if (jsonData['id'] == null) {
          final now = DateTime.now();
          final id = now.millisecondsSinceEpoch.toString();
          
          // Create new timetable with old data
          final migratedTimetable = Timetable(
            id: id,
            name: 'My Timetable',
            createdAt: now,
            updatedAt: now,
            campus: Campus.hyderabad, // Default to hyderabad for migration
            availableCourses: (jsonData['availableCourses'] as List)
                .map((c) => Course.fromJson(c))
                .toList(),
            selectedSections: (jsonData['selectedSections'] as List)
                .map((s) => SelectedSection.fromJson(s))
                .toList(),
            clashWarnings: (jsonData['clashWarnings'] as List)
                .map((w) => ClashWarning.fromJson(w))
                .toList(),
          );
          
          // Save to new format
          await saveTimetableToStorage(migratedTimetable);
          await _addTimetableToList(id);
          
          // Remove old format
          await prefs.remove(StorageKeys.userTimetableData);

          return migratedTimetable;
        }
      }

      return null;
    } catch (e) {
      SecureLogger.error('TIMETABLE_SVC', 'Error during migration: $e');
      return null;
    }
  }
}
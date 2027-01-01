import '../data/offline_card.dart';
import 'package:flutter/foundation.dart';

import '../../models/course.dart';
import '../../models/credit_mix.dart';
import '../../models/timetable.dart';
import '../ui/toast_service.dart';
import 'clash_detector.dart';
import 'plan_journal.dart';
import 'sample_timetable_service.dart';
import 'timetable_service.dart';
import 'undo_redo_service.dart';

/// The editor's opt-in overrides for refusing a section, for this session only.
enum TimetableBypass {
  /// Two courses whose midsem/compre fall in the same slot.
  examClash,

  /// Two sections meeting in the same grid cell.
  sectionClash,

  /// Semester load above the ceiling for the timetable's basis — see [capFor].
  creditLimit,
}

/// Editing one timetable: what may be added, undo, credit limits and saving.
/// The page around it draws the result and asks the questions.
class TimetableEditorController extends ChangeNotifier {
  TimetableEditorController({
    required this.service,
    required this.onUnsavedChanged,
    required this.onCourseAdded,
    this.onSelectionEdited,
    required this.onError,
  });

  final TimetableService service;
  final ValueChanged<bool> onUnsavedChanged;
  final ValueChanged<String> onCourseAdded;
  final void Function(List<SelectedSection> before, List<SelectedSection> after)? onSelectionEdited;
  List<SelectedSection> _previousSections = const [];
  final ValueChanged<String> onError;

  final UndoRedoService undoRedo = UndoRedoService();

  Timetable? _timetable;
  Timetable? get currentTimetable => _timetable;
  set currentTimetable(Timetable? value) {
    _timetable = value;
    _previousSections = List.of(value?.selectedSections ?? const []);
    if (value != null) {
      final next = PlanJournal.forWeek(value);
      if (_journal?.id != value.id || _journal?.store.scope != next.store.scope) {
        _journal = next;
      }
      _journal!.changes(value);
      if (!hasUnsavedChanges) _baseline = value.copyWith(selectedSections: List.of(value.selectedSections), clashWarnings: List.of(value.clashWarnings));
    }
    notifyListeners();
  }

  /// The course list came after the timetable was opened. Added in place: a
  /// page over the editor holds this timetable.
  void addCourses(List<Course> courses) {
    final tt = _timetable;
    if (tt == null || tt.availableCourses.isNotEmpty || courses.isEmpty) return;
    tt.availableCourses.addAll(courses);
    _clashCourses = null; // the same list, so it would look already checked
    notifyListeners();
  }

  PlanJournal? _journal;
  Timetable? _baseline;
  TimetableSaveOutcome? lastSave;
  bool saveFailed = false;
  bool draftFailed = false;
  PlanJournal get journal => _journal!;
  void discardDraft() { _journal?.draft(null); }
  String get saveStatus => isSaving ? 'Saving' : saveFailed ? 'Save failed' :
    draftFailed ? 'Draft failed' : lastSave == TimetableSaveOutcome.savedLocallyAfterCloudFailure ? 'Sync pending' :
    hasUnsavedChanges ? 'Unsaved' : lastSave == TimetableSaveOutcome.savedLocally ? 'On device' : 'Saved';

  bool isSaving = false;
  bool hasUnsavedChanges = false;

  /// Bumped by every edit; a save compares it to tell whether anything changed
  /// while it was in flight.
  int _editRevision = 0;

  /// Tells screens pushed over the editor that selectedSections changed.
  final ValueNotifier<int> selectionRevision = ValueNotifier(0);

  /// Hours the student wants free, as 'M 3'. Kept here for the course lists,
  /// which sit outside the grid that loads them.
  final ValueNotifier<Set<String>> avoidHours = ValueNotifier(const {});

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    selectionRevision.dispose();
    avoidHours.dispose();
    undoRedo.dispose();
    super.dispose();
  }

  /// Marks the timetable dirty or clean. Every edit goes through here so the
  /// back guard and the browser's refresh prompt can't disagree.
  void markUnsaved(bool value) {
    if (value) {
      final rev = ++_editRevision;
      final tt = currentTimetable;
      if (tt != null) {
        lastSave = null;
        journal.draft(tt).then((ok) {
          if (!_disposed && hasUnsavedChanges && rev == _editRevision && draftFailed == ok) {
            draftFailed = !ok;
            notifyListeners();
          }
        });
      }
    }
    hasUnsavedChanges = value;
    onUnsavedChanged(value);
    notifyListeners();
  }

  void _changed({bool restoring = false}) {
    final sections = currentTimetable!.selectedSections;
    if (!restoring) onSelectionEdited?.call(_previousSections, sections);
    _previousSections = List.of(sections);
    markUnsaved(true);
    selectionRevision.value++;
  }

  /// Runs an edit that needed the student's answer first, as one undo step.
  void edit(String description, void Function(Timetable tt) change) {
    final tt = currentTimetable;
    if (tt == null) return;
    pushUndo(description);
    change(tt);
    _changed();
  }

  // -- Clash / credit bypasses -- Only an explicit "on" is session state.
  // Whether a bypass reads as on is derived from the timetable below, since a
  // saved clash outlives a reload.
  bool _allowExamClash = false;
  bool _allowSectionClash = false;
  bool _allowCreditBypass = false;

  bool get allowExamClash => _allowExamClash || _hasExamClash;
  bool get allowSectionClash => _allowSectionClash || _hasSectionClash;
  bool get allowCreditBypass => _allowCreditBypass || _isOverCreditCap;

  /// Clashes currently on the grid, however they got there (an active bypass
  /// or a timetable loaded with one already in it).
  List<ClashWarning> _currentClashes() {
    final tt = currentTimetable;
    if (tt == null) return const [];
    // Read several times per build. The selection is edited in place, so it is
    // compared section by section with what was last checked.
    if (!identical(tt.availableCourses, _clashCourses) ||
        !listEquals(tt.selectedSections, _clashSections)) {
      _clashCourses = tt.availableCourses;
      _clashSections = List.of(tt.selectedSections);
      _clashes = ClashDetector.detectClashes(
        tt.selectedSections,
        tt.availableCourses,
      );
    }
    return _clashes;
  }

  List<Course>? _clashCourses;
  List<SelectedSection> _clashSections = const [];
  List<ClashWarning> _clashes = const [];

  bool get _hasExamClash => _currentClashes().any(
    (w) => w.type == ClashType.midSemExam || w.type == ClashType.endSemExam,
  );
  bool get _hasSectionClash =>
      _currentClashes().any((w) => w.type == ClashType.regularClass);
  bool get _isOverCreditCap => currentTotalCredits() > capFor(creditBasis);

  bool setBypassAllowed(TimetableBypass bypass, bool allowed) {
    if (!allowed) {
      final String? refusal = switch (bypass) {
        TimetableBypass.examClash =>
          _hasExamClash
              ? 'An exam clash is still on the grid. Remove one of the clashing courses first.'
              : null,
        TimetableBypass.sectionClash =>
          _hasSectionClash
              ? 'A section clash is still on the grid. Remove one of the clashing sections first.'
              : null,
        TimetableBypass.creditLimit =>
          _isOverCreditCap
              ? 'Still over the ${capFor(creditBasis).toInt()} ${creditBasis.label} limit. Remove a course first.'
              : null,
      };
      if (refusal != null) {
        ToastService.showError(refusal);
        return false;
      }
    }
    switch (bypass) {
      case TimetableBypass.examClash:
        _allowExamClash = allowed;
      case TimetableBypass.sectionClash:
        _allowSectionClash = allowed;
      case TimetableBypass.creditLimit:
        _allowCreditBypass = allowed;
    }
    notifyListeners();
    return true;
  }

  /// Remembers the timetable as it is, before a change.
  void pushUndo(String description) {
    final tt = currentTimetable;
    if (tt != null) undoRedo.pushState(tt, description);
  }

  /// Puts [sections] on the grid in place of everything there, with the clash
  /// banner to match.
  void _replaceSections(Timetable tt, List<SelectedSection> sections) {
    tt.selectedSections
      ..clear()
      ..addAll(sections);
    tt.clashWarnings
      ..clear()
      ..addAll(
        ClashDetector.detectClashes(tt.selectedSections, tt.availableCourses),
      );
    _changed(restoring: true);
  }

  void _applySnapshot(TimetableSnapshot snapshot) {
    final tt = currentTimetable;
    if (tt == null) return;
    tt.creditBasis = snapshot.creditBasis ?? tt.creditBasis;
    _replaceSections(tt, snapshot.sections);
  }

  void undo() {
    final tt = currentTimetable;
    if (tt == null) return;
    final snapshot = undoRedo.undo(tt);
    if (snapshot != null) _applySnapshot(snapshot);
  }

  /// Undo for a message about the change that made [revision]. Once something
  /// else has changed it does nothing: it would take that back instead.
  void Function() undoFrom(int revision) => () {
    if (!_disposed && selectionRevision.value == revision) undo();
  };

  void redo() {
    final tt = currentTimetable;
    if (tt == null) return;
    final snapshot = undoRedo.redo(tt);
    if (snapshot != null) _applySnapshot(snapshot);
  }

  /// What this timetable counts in — units unless it was switched.
  CreditBasis get creditBasis =>
      currentTimetable?.creditBasis ?? CreditBasis.units;

  /// Switches the timetable between units and contact hours. Refuses while
  /// courses of the other basis are still on it.
  void setCreditBasis(CreditBasis basis) {
    final tt = currentTimetable;
    if (tt == null || tt.creditBasis == basis) return;

    // A course printed both ways changes row; one printed only the other way
    // can't come along.
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    final stranded = <String>{
      for (final s in tt.selectedSections)
        if (!(byCode[s.courseCode]?.offersBasis(basis) ?? false)) s.courseCode,
    };
    if (stranded.isNotEmpty) {
      ToastService.showError(
        'Remove ${stranded.length} course${stranded.length == 1 ? '' : 's'} first: '
        '${stranded.take(3).join(', ')}${stranded.length > 3 ? '…' : ''} '
        '${stranded.length == 1 ? 'is' : 'are'} not offered in ${basis.label}.',
      );
      return;
    }

    pushUndo('Switch to ${basis.label}');
    restateOn(tt, basis);
    _changed();
  }

  /// Puts [tt] on [basis] and re-registers every selection under that basis's
  /// com cod. The caller checks that everything on the grid is offered on
  /// [basis].
  void restateOn(Timetable tt, CreditBasis basis) {
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    tt.creditBasis = basis;
    for (var i = 0; i < tt.selectedSections.length; i++) {
      final sel = tt.selectedSections[i];
      final comCode = byCode[sel.courseCode]?.variantOn(basis)?.comCode;
      tt.selectedSections[i] = sel.withComCode(comCode);
    }
  }

  /// What this timetable currently counts in, and whether it is coherent.
  CreditMix get creditMix {
    final tt = currentTimetable;
    if (tt == null) return CreditMix.empty;
    return CreditMix.of(tt.selectedSections, tt.availableCourses);
  }

  /// The timetable's load on its own basis. Units would read 0 on a
  /// credit-hours timetable and never reach the cap.
  double currentTotalCredits() {
    final tt = currentTimetable;
    if (tt == null) return 0;
    final basis = creditBasis;
    final credits = creditMix.amountFor(basis);
    // Timetables saved before projects were added as courses still carry a
    // count of them, 3 units each with no hours figure.
    return basis == CreditBasis.units ? credits + tt.projectCount * 3 : credits;
  }

  /// Adds a section, explaining any refusal. When only an exam clash is in the
  /// way, the toast offers an Override that retries with [overrideExamClash].
  void addSection(
    String courseCode,
    String sectionId, {
    bool overrideExamClash = false,
    int? comCode,
  }) {
    final tt = currentTimetable;
    // The toast's Override can outlive the editor.
    if (_disposed || tt == null) return;

    // Read once, before the add: they depend on the clashes on the grid, so
    // afterwards they would include this one.
    final examClashAllowed = overrideExamClash || allowExamClash;
    final sectionClashAllowed = allowSectionClash;

    final isNewCourse =
        !tt.selectedSections.any((s) => s.courseCode == courseCode);
    final course = tt.availableCourses.cast<Course?>().firstWhere(
      (c) => c!.courseCode == courseCode,
      orElse: () => null,
    );
    // A course already on the grid keeps the basis it was added under. A new
    // one takes the timetable's.
    final basisCode =
        isNewCourse
            ? (comCode ?? course?.variantOn(creditBasis)?.comCode)
            : tt.selectedSections
                .firstWhere((s) => s.courseCode == courseCode)
                .comCode;
    final variant = course?.variantFor(basisCode);

    // The course list is already filtered by basis. This catches quick replace,
    // imports and deep links, which bypass it.
    if (isNewCourse && course != null && !course.offersBasis(creditBasis)) {
      ToastService.showError(
        '$courseCode is not offered in ${creditBasis.label}; '
        'this timetable counts in ${creditBasis.label}.',
      );
      return;
    }

    // 25 units, or 70 contact hours for a 2026-batch timetable.
    final cap = capFor(creditBasis);
    if (isNewCourse && !allowCreditBypass) {
      final addedCredits = variant?.amount ?? 0;
      if (currentTotalCredits() + addedCredits > cap) {
        ToastService.showError(
          'Adding this course would exceed the ${cap.toInt()} ${creditBasis.label} limit',
        );
        return;
      }
    }

    // Adding a second L, T or P of a course already on the grid means switching
    // to it.
    final incoming = course?.sections.cast<Section?>().firstWhere(
      (s) => s!.sectionId == sectionId,
      orElse: () => null,
    );
    final replaced =
        incoming == null
            ? null
            : tt.selectedSections.cast<SelectedSection?>().firstWhere(
              (s) =>
                  s!.courseCode == courseCode &&
                  s.section.type == incoming.type &&
                  s.sectionId != sectionId,
              orElse: () => null,
            );

    try {
      // Snapshot before the attempt, commit to the undo stack only on success —
      // a refused add must not leave a no-op entry for the user to undo.
      final sectionsBefore = List<SelectedSection>.of(tt.selectedSections);
      final warningsBefore = List.of(tt.clashWarnings);
      // Removed first, or the add is refused as a duplicate type. Restored
      // below if the add fails for another reason.
      if (replaced != null) {
        service.removeSectionWithoutSaving(
          courseCode,
          replaced.sectionId,
          tt,
        );
      }
      final result = service.addSectionWithoutSaving(
        courseCode,
        sectionId,
        tt,
        allowExamClash: examClashAllowed,
        allowSectionClash: sectionClashAllowed,
      );
      if (!result.isAllowed && replaced != null) {
        tt.selectedSections
          ..clear()
          ..addAll(sectionsBefore);
        tt.clashWarnings
          ..clear()
          ..addAll(warningsBefore);
      }

      if (result.isAllowed) {
        // The service doesn't know about com cods, so record the basis here.
        if (basisCode != null) {
          for (var i = 0; i < tt.selectedSections.length; i++) {
            final s = tt.selectedSections[i];
            if (s.courseCode == courseCode &&
                (s.comCode == null || s.sectionId == sectionId)) {
              tt.selectedSections[i] = s.withComCode(basisCode);
            }
          }
        }
        // One entry for a switch, so undo puts the old section back in a step.
        final what =
            replaced == null
                ? 'Add $courseCode $sectionId'
                : 'Switch $courseCode ${replaced.sectionId} to $sectionId';
        undoRedo.pushSections(
          sectionsBefore,
          overrideExamClash
              ? '$what (exam clash overridden)'
              : (examClashAllowed || sectionClashAllowed)
              ? '$what (clash bypassed)'
              : what,
        );
        _changed();
        if (isNewCourse) onCourseAdded(courseCode);
        // Warn only when the add actually produced a clash — a bypass that is
        // on but unused shouldn't cry wolf on every add.
        if (examClashAllowed || sectionClashAllowed) {
          final clashes =
              ClashDetector.detectClashes(
                    tt.selectedSections,
                    tt.availableCourses,
                  )
                  .where((w) => w.conflictingCourses.contains(courseCode))
                  .toList();
          if (clashes.isNotEmpty) {
            ToastService.showWarning(
              'Added $courseCode-$sectionId with a clash: ${clashes.first.message}',
            );
          }
        }
      } else if (result.isOverridable) {
        ToastService.showError(
          result.message,
          actionLabel: 'Override',
          onAction:
              () => addSection(courseCode, sectionId, comCode: comCode, overrideExamClash: true),
        );
      } else {
        ToastService.showError(result.message);
      }
    } catch (e) {
      onError('Error adding section: $e');
    }
  }

  /// Adds a branch's compulsory courses as one undo step, then says which ones
  /// didn't fit.
  void addCompulsory(List<SelectedSection> sections) {
    final tt = currentTimetable;
    if (tt == null) return;
    final byCode = {for (final c in tt.availableCourses) c.courseCode: c};
    final already = {for (final s in tt.selectedSections) s.courseCode};
    // An empty timetable takes on what the courses are counted in.
    final codes = [for (final s in sections) s.courseCode];
    final fits = codes.every(
      (c) => byCode[c]?.offersBasis(creditBasis) ?? false,
    );
    final basis =
        already.isNotEmpty || fits
            ? creditBasis
            : SampleTimetableService.basisFor(codes, tt.availableCourses);

    // Tried on a copy, so a run that adds nothing leaves nothing to undo.
    final trial = tt.copyWith(
      selectedSections: List.of(tt.selectedSections),
      clashWarnings: List.of(tt.clashWarnings),
      creditBasis: basis,
    );
    var added = 0;
    final refused = <String, String>{};
    for (final s in sections) {
      final code = s.courseCode;
      if (already.contains(code)) continue;
      final variant = byCode[code]?.variantOn(basis);
      if (variant == null) {
        refused[code] = '$code is not offered in ${basis.label}.';
        continue;
      }
      final check = service.addSectionWithoutSaving(code, s.sectionId, trial);
      if (check.isAllowed) {
        added++;
        trial.selectedSections.last = trial.selectedSections.last.withComCode(
          variant.comCode,
        );
      } else {
        refused[code] = check.message;
      }
    }

    if (added > 0) {
      edit('Add compulsory courses', (tt) {
        tt.creditBasis = basis;
        tt.selectedSections
          ..clear()
          ..addAll(trial.selectedSections);
        tt.clashWarnings
          ..clear()
          ..addAll(trial.clashWarnings);
      });
    }
    final done = 'Added $added compulsory course${added == 1 ? '' : 's'}';
    if (refused.isNotEmpty) {
      ToastService.showWarning(
        "${added == 0 ? '' : '$done. '}Couldn't add "
        '${refused.keys.join(', ')}: ${refused.values.first}',
      );
    } else if (added == 0) {
      ToastService.showInfo(
        'Your compulsory courses are already on this timetable',
      );
    } else {
      ToastService.showSuccess(
        TimetableService.missingParts(tt.selectedSections, tt.availableCourses).isEmpty
            ? done
            : '$done. Now pick their labs and tutorials.',
      );
    }
  }

  void removeSection(String courseCode, String sectionId) {
    final tt = currentTimetable;
    if (tt == null) return;

    try {
      pushUndo('Remove $courseCode $sectionId');
      service.removeSectionWithoutSaving(courseCode, sectionId, tt);
      _changed();
    } catch (e) {
      onError('Error removing section: $e');
    }
  }

  /// Every section of [courseCode], as one step to take back.
  void removeCourse(String courseCode) {
    final tt = currentTimetable;
    if (tt == null) return;
    pushUndo('Remove $courseCode');
    for (final s in [...tt.selectedSections]) {
      if (s.courseCode == courseCode) {
        service.removeSectionWithoutSaving(courseCode, s.sectionId, tt);
      }
    }
    _changed();
  }

  /// Puts a replacement week on the timetable. False when it was refused.
  /// [done] says what changed, and offers to take it back.
  bool sectionShuffle(List<SelectedSection> newSections, {String? done}) {
    final tt = currentTimetable;
    if (tt == null) return false;

    // Same rule as Add: a heavier course must not slip past the limit here. A
    // swap that lowers an over-limit load is still let through.
    double load(List<SelectedSection> s) =>
        CreditMix.of(s, tt.availableCourses).amountFor(creditBasis);
    final added = load(newSections) - load(tt.selectedSections);
    final cap = capFor(creditBasis);
    if (added > 0 &&
        !allowCreditBypass &&
        currentTotalCredits() + added > cap) {
      ToastService.showError(
        'This swap would exceed the ${cap.toInt()} ${creditBasis.label} limit',
      );
      return false;
    }

    try {
      pushUndo(done ?? 'Replace');
      // Repair plans already contain catalogue-backed, clash-checked selections.
      // Assign them directly so their com codes survive the apply operation.
      tt.selectedSections
        ..clear()
        ..addAll(newSections);
      tt.clashWarnings
        ..clear()
        ..addAll(
          ClashDetector.detectClashes(tt.selectedSections, tt.availableCourses),
        );

      _changed();
      if (done == null) {
        ToastService.showSuccess('Timetable updated');
      } else {
        ToastService.showSuccess(done, actionLabel: 'Undo', onAction: undoFrom(selectionRevision.value));
      }
      return true;
    } catch (e) {
      onError('Error applying the change: $e');
      return false;
    }
  }

  /// True once every change so far is kept, even if only on this device.
  /// [success] replaces "Timetable saved" when nothing is left to sync.
  Future<bool> saveTimetable({String? success}) async {
    final tt = currentTimetable;
    if (tt == null) return false;
    if (isSaving) {
      ToastService.showInfo('Still saving. Try again in a moment.');
      return false;
    }

    // An edit made during the save isn't in what was written, so the flag must
    // stay set.
    final revision = _editRevision;
    isSaving = true;
    notifyListeners();

    try {
      final saved = tt.copyWith(selectedSections:List.of(tt.selectedSections), clashWarnings:List.of(tt.clashWarnings));
      final log = journal;
      final before = _baseline;
      final outcome = await service.saveTimetable(tt);
      if (OfflineCard.id == saved.id) OfflineCard.store(saved);
      if (before != null && PlanJournal.snapshot(before) != PlanJournal.snapshot(saved)) {
        await log.keep(before, 'Before save');
      }
      _baseline = saved;
      saveFailed = draftFailed = false;
      if (_editRevision == revision) await log.draft(null);
      if (_disposed) return true;
      final everythingKept = _editRevision == revision;
      final cloudPending =
          outcome == TimetableSaveOutcome.savedLocallyAfterCloudFailure;
      isSaving = false;
      markUnsaved(cloudPending || !everythingKept);
      if (everythingKept) lastSave = outcome; // marking unsaved clears it

      if (cloudPending) {
        ToastService.showWarning(
          'Saved on this device. It will sync when you\'re back online.',
        );
      } else if (outcome == TimetableSaveOutcome.savedLocally) {
        ToastService.showSuccess(success ?? 'Saved in this browser only. Sign in to keep it.');
      } else {
        ToastService.showSuccess(success ?? 'Timetable saved');
      }
      return everythingKept;
    } catch (e) {
      if (_disposed) return false;
      isSaving = false;
      saveFailed = true;
      notifyListeners();
      onError('Error saving timetable: $e');
      return false;
    }
  }
}

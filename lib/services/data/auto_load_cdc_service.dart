import 'package:flutter/foundation.dart' show visibleForTesting;
import '../../models/cdc_slot.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import 'branch_structure_service.dart';

class AutoLoadCDCService {
  static final AutoLoadCDCService _instance = AutoLoadCDCService._internal();
  factory AutoLoadCDCService() => _instance;
  AutoLoadCDCService._internal();

  final BranchStructureService _branchService = BranchStructureService();

  /// Chart codes a campus's timetable prints differently: Goa's booklet has
  /// Engineering Design and Prototyping as ME U103.
  @visibleForTesting
  static const printedAs = {'BITS U103': 'ME U103'};

  /// Term detection and course loading must agree on campus-specific codes.
  static String? offeredCode(String code, Set<String> offered) {
    if (offered.contains(code)) return code;
    final alternate = printedAs[code];
    return alternate != null && offered.contains(alternate) ? alternate : null;
  }

  /// The CDC codes for this degree at [semester] that the campus offers. Codes,
  /// not sections: the generator picks those. [chosen] answers the optional
  /// CDCs; unanswered ones load nothing.
  Future<List<String>> loadCDCCodesForDegree({
    required String primaryBranch,
    String? secondaryBranch,
    required String semester,
    required List<Course> availableCourses,
    Set<String> chosen = const {},
    int? batch,
  }) async {
    final slots = await _branchService.getCoreCourseSlots(
      semester,
      primaryBranch,
      null,
      secondaryBranch,
      batch: batch,
    );
    final offered = {for (final c in availableCourses) c.courseCode};
    return [
      for (final code in CdcSlot.resolveSlots(slots, chosen))
        if (offeredCode(code, offered) case final match?) match,
    ];
  }

  /// The component to place for [course]: its lectures, or whatever a lab-only
  /// course has.
  List<Section> _primarySections(Course course) {
    for (final type in SectionType.values) {
      final sections = course.sections.where((s) => s.type == type).toList();
      if (sections.isNotEmpty) return sections;
    }
    return const [];
  }

  Future<List<SelectedSection>> loadCDCsForDegree({
    required String primaryBranch,
    String? secondaryBranch,
    required String semester,
    required List<Course> availableCourses,
    Set<String> chosen = const {},
    int? batch,
  }) async {
    try {
      final cdcCodes = await loadCDCCodesForDegree(
        primaryBranch: primaryBranch,
        secondaryBranch: secondaryBranch,
        semester: semester,
        availableCourses: availableCourses,
        chosen: chosen,
        batch: batch,
      );

      final selectedSections = <SelectedSection>[];

      for (final code in cdcCodes) {
        final course = availableCourses.where((c) => c.courseCode == code).firstOrNull;
        if (course != null) {
          final lectureSections = _primarySections(course);
          for (final lectureSection in lectureSections) {
            final tempSection = SelectedSection(
              courseCode: course.courseCode,
              sectionId: lectureSection.sectionId,
              section: lectureSection,
            );

            bool hasConflict = false;
            for (final existing in selectedSections) {
              if (_hasTimeConflict(tempSection.section, existing.section)) {
                hasConflict = true;
                break;
              }
            }

            if (!hasConflict) {
              selectedSections.add(tempSection);
              break;
            }
          }
        }
      }

      return selectedSections;
    } catch (e) {
      rethrow;
    }
  }

  bool _hasTimeConflict(Section section1, Section section2) {
    for (final entry1 in section1.schedule) {
      for (final entry2 in section2.schedule) {
        final commonDays = entry1.days.where((day) => entry2.days.contains(day));
        if (commonDays.isNotEmpty) {
          final hours1 = Set.from(entry1.hours);
          final hours2 = Set.from(entry2.hours);
          if (hours1.intersection(hours2).isNotEmpty) {
            return true;
          }
        }
      }
    }
    return false;
  }
}

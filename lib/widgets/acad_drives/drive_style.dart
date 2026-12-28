import '../../models/acad_drive_search.dart';
import 'package:flutter/material.dart';
import '../../models/acad_resource_type.dart';

/// "21 past papers · 2016–2024" from the index's `[count, firstYear?, lastYear?]`.
String? pyqLabel(List<int>? pyq) {
  if (pyq == null || pyq.isEmpty) return null;
  final n = pyq[0];
  final label = '$n past paper${n == 1 ? '' : 's'}';
  if (pyq.length < 3) return label;
  return '$label · ${pyq[1] == pyq[2] ? '${pyq[1]}' : '${pyq[1]}–${pyq[2]}'}';
}

/// A hue per resource type, shown with the type's name: never colour alone.
Color driveTypeColor(AcadResourceType type, BuildContext context) {
  if (type == AcadResourceType.other) {
    return Theme.of(context).colorScheme.onSurfaceVariant;
  }
  final hue = switch (type) {
    AcadResourceType.pyq => 16.0,
    AcadResourceType.solutions => 140.0,
    AcadResourceType.lectures => 212.0,
    AcadResourceType.notes => 275.0,
    AcadResourceType.assignments => 178.0,
    AcadResourceType.books => 330.0,
    AcadResourceType.handout => 42.0,
    AcadResourceType.other => 0.0,
  };
  return driveHueColor(hue, context);
}

IconData driveTypeIcon(AcadResourceType type) => switch (type) {
  AcadResourceType.pyq => Icons.history_edu_rounded,
  AcadResourceType.solutions => Icons.fact_check_outlined,
  AcadResourceType.lectures => Icons.slideshow_rounded,
  AcadResourceType.notes => Icons.edit_note_rounded,
  AcadResourceType.assignments => Icons.science_outlined,
  AcadResourceType.books => Icons.menu_book_rounded,
  AcadResourceType.handout => Icons.description_outlined,
  AcadResourceType.other => Icons.insert_drive_file_outlined,
};

Color driveHueColor(double hue, BuildContext context) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return HSLColor.fromAHSL(1, hue, dark ? .7 : .62, dark ? .72 : .40).toColor();
}

const driveCourseSortLabels = {
  CourseSortOption.fileCountDesc: 'Most files',
  CourseSortOption.pyqDesc: 'Most past papers',
  CourseSortOption.fileCountAsc: 'Fewest files',
  CourseSortOption.nameAsc: 'Code A–Z',
  CourseSortOption.nameDesc: 'Code Z–A',
};

const driveFileSortLabels = {
  FileSortOption.yearDesc: 'Newest first',
  FileSortOption.nameAsc: 'Name A–Z',
  FileSortOption.nameDesc: 'Name Z–A',
  FileSortOption.sizeDesc: 'Largest first',
  FileSortOption.sizeAsc: 'Smallest first',
};

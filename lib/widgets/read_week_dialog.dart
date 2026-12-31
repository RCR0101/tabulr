import 'timetable/course_tags.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import '../models/timetable.dart';
import '../models/course.dart';
import '../services/core/section_reader.dart';
import '../services/data/course_data_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/read_week_stub.dart'
    if (dart.library.js_interop) '../services/data/read_week_web.dart';
import '../services/data/student_batch.dart';
import '../services/data/timetable_sharing_service.dart';
import 'common/app_dialog.dart';
import 'common/app_dropdown.dart';

class ReadWeekDialog extends StatefulWidget {
  const ReadWeekDialog({super.key});
  @override
  State<ReadWeekDialog> createState() => _ReadWeekState();
}

class _ReadWeekState extends State<ReadWeekDialog> {
  final input = TextEditingController();
  String? problem;
  bool busy = false;
  List<SelectedSection> matches = [];
  Set<String> unmatched = {}, duplicates = {};
  final keep = <SelectedSection>{};
  CreditBasis? picked;
  CreditBasis basis = CreditBasis.units;

  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void _resetResults() {
    problem = null;
    matches = [];
    unmatched = {};
    duplicates = {};
    keep.clear();
  }

  Future<void> check({bool screenshot = false}) async {
    setState(() {
      busy = true;
      _resetResults();
    });
    try {
      if (screenshot) {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom, allowedExtensions: ['png','jpg','jpeg','webp'], withData: true);
        if (!mounted || result == null) return;
        final file = result.files.single;
        if (file.size > 10 * 1024 * 1024) {
          problem = 'Crop the image to under 10 MB.';
          return;
        }
        final text = await readWeek(file.bytes!).timeout(const Duration(seconds: 60));
        if (!mounted) return;
        input.text = text;
      }
      final catalog = await CourseDataService().fetchCourses();
      if (!mounted) return;
      final result = inspectSections(input.text, catalog);
      matches = result.matches;
      unmatched = result.unmatched;
      duplicates = result.duplicates;
      keep.addAll(matches);
      final codes = {for (final s in matches) s.courseCode};
      basis = picked ?? studentBasis(catalog.where((c) => codes.contains(c.courseCode)));
      if (matches.isEmpty) problem = 'No matching sections. Check course codes and section IDs.';
    } catch (_) {
      problem = 'Couldn’t read this input. Try pasting the course codes and sections.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AppDialogFrame(
    title: 'Import a timetable',
    subtitle: 'Only exact matches in ${CampusService.currentCampusDisplayName} are listed. Check for missing or incorrect sections before creating a new plan.',
    content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (kIsWeb) ...[
        OutlinedButton.icon(onPressed: busy ? null : () => check(screenshot:true),
          icon: const Icon(Icons.image_search), label: const Text('Read screenshot')),
        const Text('Recognition runs in your browser. Crop to course and section codes for best results.'),
      ],
      const SizedBox(height: 12),
      TextField(controller: input, enabled: !busy, maxLines: 4,
          onChanged: (_) => setState(_resetResults),
          decoration: const InputDecoration(labelText: 'Paste or correct text', hintText: 'CS F211 L1\nCS F211 T2')),
      if (problem != null) Text(problem!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (unmatched.isNotEmpty) Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: CourseTags(unmatched, label: 'No match'),
      ),
      if (duplicates.isNotEmpty) Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: CourseTags(duplicates, label: 'Duplicates ignored'),
      ),
      if (busy) const LinearProgressIndicator(),
      if (matches.isNotEmpty) ...[
        AppDropdown<CreditBasis>(value: basis,
          items: [for (final b in CreditBasis.values) DropdownMenuItem(value:b,child:Text(b.label))],
          onChanged: (b) => setState(() => basis = picked = b!)),
        for (final s in matches)
          CheckboxListTile(value: keep.contains(s),
            onChanged: (v) => setState(() => v! ? keep.add(s) : keep.remove(s)),
            title: Text('${s.courseCode} · ${s.sectionId}'),
            subtitle: Text(TimeSlotInfo.getFormattedSchedule(s.section.schedule))),
        const Text('Conflicting classes are skipped. Review exam clashes in the editor.'),
      ],
    ]),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      if (matches.isEmpty)
        FilledButton(onPressed: busy ? null : () => check(), child: const Text('Check sections'))
      else
        FilledButton(onPressed: keep.isEmpty ? null : () => Navigator.pop(context,
          SharedTimetableData(code: '', ownerName: 'your selection', name: 'Imported week',
            campus: CampusService.campusId, creditBasis: basis,
            sections: keep.toList(), createdAt: DateTime.now())),
          child: Text('Import ${keep.length}')),
    ],
  );
}

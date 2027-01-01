import '../widgets/week_print.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/data/timetable_storage_service.dart';
import '../utils/design_constants.dart';
import '../utils/page_transitions.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/timetable_widget.dart';
import '../utils/page_info_helper.dart';

class ArchivedTimetablesScreen extends StatefulWidget {
  final ArchivedSemester semester;

  const ArchivedTimetablesScreen({super.key, required this.semester});

  @override
  State<ArchivedTimetablesScreen> createState() => _ArchivedTimetablesScreenState();
}

class _ArchivedTimetablesScreenState extends State<ArchivedTimetablesScreen> {
  List<Timetable>? _timetables;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<Timetable>? timetables;
    try {
      timetables = await TimetableStorageService().getArchivedTimetables(widget.semester.id);
    } catch (_) {} // The page says so.
    if (mounted) {
      setState(() {
        _timetables = timetables;
        _isLoading = false;
      });
    }
  }

  List<TimetableSlot> _buildSlots(Timetable timetable) {
    final slots = <TimetableSlot>[];
    for (final ss in timetable.selectedSections) {
      final baseTitle = timetable.availableCourses
              .where((c) => c.courseCode == ss.courseCode)
              .firstOrNull
              ?.courseTitle ??
          ss.courseCode;

      for (final entry in ss.section.schedule) {
        for (final day in entry.days) {
          final title = ss.section.type == SectionType.L
              ? baseTitle
              : '$baseTitle (${ss.section.type.name})';
          slots.add(TimetableSlot(
            day: day,
            hours: entry.hours,
            courseCode: ss.courseCode,
            courseTitle: title,
            sectionId: ss.sectionId,
            instructor: ss.section.instructor,
            room: ss.section.room,
          ));
        }
      }
    }
    return slots;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppDesign.appBar(context, title: widget.semester.label,
          actions: [PageInfoHelper.infoButton(context, PageInfoHelper.archivedTimetables)]),
      body: _isLoading
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: const TimetableListSkeleton(count: 4),
              ),
            )
          : _timetables == null
              ? EmptyStateWidget(
                  icon: Icons.cloud_off_outlined,
                  title: "Couldn't load these timetables",
                  subtitle: 'Check your connection, then try again.',
                  actionLabel: 'Try again',
                  actionIcon: Icons.refresh_rounded,
                  onAction: () {
                    setState(() => _isLoading = true);
                    _load();
                  },
                )
          : _timetables!.isEmpty
              ? const EmptyStateWidget(
                  icon: Icons.archive_outlined,
                  title: 'No archived timetables',
                  subtitle: 'No saved timetables were archived for this semester.',
                )
              : Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: ListView.builder(
                      padding: const EdgeInsets.all(AppDesign.spacingMd),
                      itemCount: _timetables!.length,
                      itemBuilder: (context, index) {
                        final tt = _timetables![index];
                        final courseCodes = tt.selectedSections.map((s) => s.courseCode).toSet().toList();
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TabulrSurface(
                            level: TabulrSurfaceLevel.panel,
                            clipBehavior: Clip.antiAlias,
                            onTap: () => Navigator.push(
                              context,
                              FadeSlidePageRoute(
                                page: _ArchivedTimetableDetailScreen(
                                  timetable: tt,
                                  semesterLabel: widget.semester.label,
                                  slots: _buildSlots(tt),
                                ),
                              ),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppDesign.spacingMd,
                              vertical: AppDesign.spacingMd + 2,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    WeekPrint(sections: tt.selectedSections, tile: const Size(11,6)),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(tt.name, style: Theme.of(context).textTheme.titleMedium),
                                    ),
                                  ],
                                ),
                                if (courseCodes.isNotEmpty) ...[
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: courseCodes.map((code) => Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: scheme.surfaceContainerHighest,
                                        borderRadius: AppDesign.chipBorderRadius(context),
                                      ),
                                      child: Text(
                                        code,
                                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                          color: scheme.onSurface.withValues(alpha: 0.8),
                                        ),
                                      ),
                                    )).toList(),
                                  ),
                                ],
                                const SizedBox(height: AppDesign.spacingSm),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: scheme.secondaryContainer,
                                        borderRadius: AppDesign.chipBorderRadius(context),
                                      ),
                                      child: Text(
                                        'Read-only',
                                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                          color: scheme.onSecondaryContainer,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '${courseCodes.length} course${courseCodes.length != 1 ? 's' : ''}',
                                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: scheme.onSurface.withValues(alpha: AppDesign.opacityMedium),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
    );
  }
}

class _ArchivedTimetableDetailScreen extends StatelessWidget {
  final Timetable timetable;
  final String semesterLabel;
  final List<TimetableSlot> slots;

  const _ArchivedTimetableDetailScreen({
    required this.timetable,
    required this.semesterLabel,
    required this.slots,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(context, title: timetable.name),
      body: slots.isEmpty
          ? Center(
              child: Text(
                'No sections in this timetable',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : TimetableWidget(
              timetableSlots: slots,
              selectedSections: timetable.selectedSections,
            ),
    );
  }
}

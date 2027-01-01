import '../widgets/common/hover_nudge.dart';
import '../services/data/student_features.dart';
import '../utils/page_info_helper.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/week_print.dart';
import '../models/timetable.dart';
import '../models/course.dart';
import '../constants/app_constants.dart';
import '../models/academic_record.dart';
import '../models/course_history.dart';
import '../models/timetable_selection_link.dart';
import '../services/data/auth_service.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/professor_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import '../utils/name_utils.dart';
import '../utils/page_transitions.dart';
import '../widgets/common/accent_panel.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/details_panel.dart';
import 'course_screen.dart';
import '../services/ui/secure_logger.dart';

/// A course's name on this campus, for telling cross-listed codes apart.
String? courseTitleOf(String code) => CoursesMasterService().get(code)?.title;

/// Where one instructor sits, their week, and what they have taught.
class PersonScreen extends StatefulWidget {
  const PersonScreen({
    super.key,
    required this.name,
    this.selectionLink,
    this.onClose,
    this.onBack,
    this.onOpenCourse,
  });

  /// As any list writes it; matched by [personKey].
  final String name;

  /// Set when opened from the editor, so their sections can be added.
  final TimetableSelectionLink? selectionLink;

  /// Set when shown as a panel beside a list.
  final VoidCallback? onClose;
  final VoidCallback? onBack;
  final ValueChanged<String>? onOpenCourse;

  static Future<String?> requestChamber(
    BuildContext context,
    Professor professor,
  ) => AppDialog.input(
    context: context,
    title: 'Chamber for ${professor.name}',
    initialValue: professor.chamber == 'Unavailable' ? '' : professor.chamber,
    hint: 'e.g. D-207',
    confirmLabel: 'Send',
  );

  static Future<void> open(
    BuildContext context,
    String name, {
    TimetableSelectionLink? selectionLink,
  }) => Navigator.of(context).push(
    FadeSlidePageRoute<void>(
      page: PersonScreen(name: name, selectionLink: selectionLink),
    ),
  );

  @override
  State<PersonScreen> createState() => _PersonScreenState();
}

class _PersonScreenState extends State<PersonScreen> {
  static const _pastShown = 8;

  final _directory = ProfessorService();
  final _history = CourseHistoryService();
  bool _allPast = false;

  @override
  void initState() {
    super.initState();
    // Usually loaded already by whichever page this was opened from.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _directory.loadProfessors();
      _history.load();
      CoursesMasterService()
          .loadForCampus()
          .then((_) {
            if (mounted) setState(() {});
          })
          .catchError(SecureLogger.ignored('PERSON', 'Course names unavailable'));
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      _directory,
      _history,
      StudentFeatures.instance,
    ]),
    builder: (context, _) {
      final key = _history.history.keyOf(widget.name);
      final professor =
          _directory.cachedProfessors
              .where((p) => _history.history.keyOf(p.name) == key)
              .firstOrNull;
      final record =
          _history.history.instructors
              .where((i) => personKey(i.name) == key)
              .firstOrNull;
      return DetailsPanel.frame(
        context,
        title: 'Faculty',
        info: PageInfoHelper.infoButton(context, PageInfoHelper.person),
        onClose: widget.onClose,
        onBack: widget.onBack,
        body: _body(context, professor, record),
      );
    },
  );

  TextStyle? _quiet(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  Widget _body(
    BuildContext context,
    Professor? professor,
    InstructorTimeline? record,
  ) {
    final name = professor?.name ?? titleCaseName(widget.name);
    final find = professor == null ? null : _findThem(context, professor);
    final week =
        professor == null || professor.schedule.isEmpty
            ? null
            : _week(context, professor);
    final courses = record == null ? null : _courses(context, record);
    const gap = SizedBox(height: 16, width: 16);
    Widget column(List<Widget> cards) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, card) in cards.indexed) ...[if (i > 0) gap, card],
      ],
    );
    final about = [find, week].nonNulls.toList();

    return LayoutBuilder(
      builder:
          (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AccentPanel(
                      child: Row(
                        children: [
                          InitialAvatar(name, radius: 28),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineSmall
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                if (record != null) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _summary(record),
                                    style: _quiet(context),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    gap,
                    if (box.maxWidth >= 900 &&
                        about.isNotEmpty &&
                        courses != null)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: courses),
                          gap,
                          Expanded(child: column(about)),
                        ],
                      )
                    else
                      column([...about, if (courses != null) courses]),
                    if (about.isEmpty && courses == null)
                      Text(
                        _directory.isLoading || _history.isLoading
                            ? 'Loading…'
                            : 'Nothing is recorded for them on this campus yet.',
                        style: _quiet(context),
                      ),
                  ],
                ),
              ),
            ),
          ),
    );
  }

  String _summary(InstructorTimeline record) {
    final courses = CrossListing.group(record.courses, courseTitleOf).length;
    final terms = record.terms.length;
    return '$courses course${courses == 1 ? '' : 's'} over '
        '$terms semester${terms == 1 ? '' : 's'} on record';
  }

  Widget _card(BuildContext context, String title, List<Widget> children) =>
      TabulrSurface(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      );

  Widget _findThem(BuildContext context, Professor professor) {
    final unknown = professor.chamber == 'Unavailable';
    final current = professor.getCurrentClass();
    return _card(context, 'Find them', [
      _row(
        context,
        Icons.meeting_room_outlined,
        unknown ? 'Chamber not known' : professor.chamber,
        detail:
            professor.schedule.isEmpty
                ? null
                : current == null
                ? 'No class now'
                : 'In class now, ${current.courseCode}'
                    '${current.room.isEmpty ? '' : ' in ${current.room}'}',
      ),
      if (professor.email case final email?)
        _row(
          context,
          Icons.email_outlined,
          email,
          onTap: () => launchUrl(Uri.parse('mailto:$email')),
        ),
      if (professor.contact case final phone?)
        _row(
          context,
          Icons.phone_outlined,
          phone,
          onTap: () => launchUrl(Uri.parse('tel:$phone')),
        ),
      if (StudentFeature.chamberSuggestions.enabled)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: () => _suggestChamber(professor),
            icon: const Icon(Icons.edit_location_alt_outlined, size: 18),
            label: Text(unknown ? 'Know the chamber?' : 'Wrong chamber?'),
          ),
        ),
    ]);
  }

  Widget _row(
    BuildContext context,
    IconData icon,
    String text, {
    String? detail,
    VoidCallback? onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  text,
                  style: TextStyle(
                    color: onTap == null ? null : scheme.primary,
                  ),
                ),
                if (detail != null) Text(detail, style: _quiet(context)),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return row;
    return AppTappable(
      onTap: onTap,
      borderRadius: AppDesign.innerBorderRadius(context),
      child: row,
    );
  }

  /// The faculty directory publishes no chambers, so students are the source.
  /// A report waits for an admin before anyone else sees it.
  Future<void> _suggestChamber(Professor professor) async {
    final email = AuthService().userEmail;
    if (email == null || !AuthService().isBitsAccount) {
      ToastService.showInfo(
        'Sign in with your BITS email to suggest a chamber.',
      );
      return;
    }
    final chamber = await PersonScreen.requestChamber(context, professor);
    final value = chamber?.trim() ?? '';
    if (value.isEmpty || value == professor.chamber) return;
    if (value.length > 40) {
      ToastService.showError('That is longer than a chamber number.');
      return;
    }
    try {
      if (!StudentFeature.chamberSuggestions.enabled) {
        ToastService.showInfo('Chamber corrections are paused.');
        return;
      }
      await _directory.suggestChamber(professor, value, email: email);
      ToastService.showSuccess('Thanks! An admin will check it.');
    } catch (_) {
      ToastService.showError('Could not send that. Try again later.');
    }
  }

  Widget _week(BuildContext context, Professor professor) {
    final byDay = professor.getScheduleByDay();
    return _card(context, 'Their week', [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 10),
          child: WeekPrint(
            sections: _asSections(professor.schedule),
            tile: const Size(34, 13),
            dayLetters: true,
            semanticLabel: '',
          ),
        ),
      ),
      for (final (i, day) in DayConstants.singleChar.indexed)
        if (byDay[day] case final entries?)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 48,
                  child: Text(
                    DayConstants.weekDays[i].substring(0, 3),
                    style: _quiet(context),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final line in _classes(entries)) Text(line),
                    ],
                  ),
                ),
              ],
            ),
          ),
      if (widget.selectionLink case final link?)
        ListenableBuilder(
          listenable: link.revision,
          builder: (context, _) => _addable(context, professor, link),
        ),
    ]);
  }

  /// One class under several codes counts once, or it would look like a clash.
  static List<SelectedSection> _asSections(
    List<ProfessorScheduleEntry> entries,
  ) {
    final seen = <String>{};
    return [
      for (final e in entries)
        if (seen.add('${e.days}${e.hours}${e.room}'))
          SelectedSection(
            courseCode: e.courseCode,
            sectionId: e.sectionId,
            section: Section(
              sectionId: e.sectionId,
              type: SectionType.L,
              instructor: '',
              room: e.room,
              schedule: [
                ScheduleEntry(
                  days: [
                    for (final d in DayOfWeek.values)
                      if (e.days.any((s) => s.split('.').last == d.name)) d,
                  ],
                  hours: e.hours,
                ),
              ],
            ),
          ),
    ];
  }

  /// One line a class, however many codes it is listed under.
  static List<String> _classes(List<ProfessorScheduleEntry> entries) {
    final classes = <(String, String), Set<String>>{};
    for (final e in entries) {
      (classes[(e.hourRangeString, e.room)] ??= {}).add(e.courseCode);
    }
    return [
      for (final MapEntry(key: (time, room), value: codes) in classes.entries)
        [
          time,
          CrossListing.label(codes.toList()),
          roomLabel(room),
        ].join('  ·  '),
    ];
  }

  /// Their sections of courses the open timetable has. Kept apart by code,
  /// since a student has to take the one in their own department.
  Widget _addable(
    BuildContext context,
    Professor professor,
    TimetableSelectionLink link,
  ) {
    final offered = {
      for (final c in link.availableCourses)
        AcademicRecord.normalizeCode(c.courseCode),
    };
    final sections = {
      for (final e in professor.schedule)
        if (offered.contains(AcademicRecord.normalizeCode(e.courseCode)))
          (e.courseCode, e.sectionId),
    };
    if (sections.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Add to your timetable', style: _quiet(context)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (code, section) in sections)
                Builder(
                  builder: (context) {
                    final selected = link.selectedSections.any(
                      (s) => s.courseCode == code && s.sectionId == section,
                    );
                    return FilterChip(
                      label: Text('$code $section'),
                      selected: selected,
                      onSelected:
                          (_) => link.onSectionToggle(code, section, selected),
                    );
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _courses(BuildContext context, InstructorTimeline record) {
    final now = _history.history.currentTerm;
    final current = <Widget>[];
    final past = <Widget>[];
    for (final codes in CrossListing.group(record.courses, courseTitleOf)) {
      final terms = [
        for (final t in record.terms.reversed)
          if (record.coursesByTerm[t]!.any(codes.contains)) t,
      ];
      (terms.first == now ? current : past).add(
        _course(context, record, codes, terms, now),
      );
    }
    final shown = _allPast ? past : past.take(_pastShown);
    return _card(context, 'Courses', [
      if (current.isNotEmpty) ...[
        Text('This semester', style: Theme.of(context).textTheme.titleSmall),
        ...current,
        if (past.isNotEmpty) const SizedBox(height: 12),
      ],
      if (past.isNotEmpty) ...[
        Text('Before', style: Theme.of(context).textTheme.titleSmall),
        ...shown,
        if (shown.length < past.length)
          TextButton(
            onPressed: () => setState(() => _allPast = true),
            child: Text('Show all ${past.length} earlier courses'),
          ),
      ],
    ]);
  }

  Widget _course(
    BuildContext context,
    InstructorTimeline record,
    List<String> codes,
    List<String> terms,
    String? now,
  ) {
    final label = CrossListing.label(codes);
    final title = courseTitleOf(codes.first) ?? '';
    final times = terms.length;
    final when =
        terms.first == now
            ? times == 1
                ? 'First time on record'
                : 'Taught in $times semesters'
            : times == 1
            ? Terms.label(terms.first)
            : '$times semesters, last in ${Terms.label(terms.first)}';
    final ran = codes.any((c) => record.wasInChargeOf(terms.first, c));
    return AppTappable(
      borderRadius: AppDesign.innerBorderRadius(context),
      onTap: () {
        final open = widget.onOpenCourse;
        open == null
            ? CourseScreen.open(context, codes.first)
            : open(codes.first);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? label : title,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    [
                      if (title.isNotEmpty) label,
                      when,
                      if (ran) 'in charge',
                    ].join('  ·  '),
                    style: _quiet(context),
                  ),
                ],
              ),
            ),
            HoverNudge(child: Icon(
              Icons.chevron_right,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            )),
          ],
        ),
      ),
    );
  }
}

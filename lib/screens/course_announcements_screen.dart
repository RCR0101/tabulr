import '../services/data/student_features.dart';
import '../widgets/common/app_button_styles.dart';
import 'dart:async';
import '../utils/datetime_utils.dart';
import '../utils/web_utils.dart' as web_utils;
import 'package:flutter/material.dart';
import '../models/announcement_flag.dart';
import '../models/announcement_user_state.dart';
import '../models/announcement_verification.dart';
import '../models/course_announcement.dart';
import '../models/timetable.dart';
import '../models/user_reputation.dart';
import '../services/data/auth_service.dart';
import '../services/data/course_announcement_service.dart';
import '../services/data/reputation_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/core/timetable_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import '../widgets/timetable/course_palette.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/announcements/correction_dialogs.dart';
import '../widgets/announcements/post_announcement_dialog.dart';
import '../widgets/announcements/reaction_button.dart';
import '../widgets/app_destinations.dart';
import '../widgets/command_palette.dart';
import '../utils/page_info_helper.dart';
import '../widgets/tutorial_service.dart';
import '../models/course.dart';
import '../widgets/common/app_menu_choice.dart';
import '../widgets/common/sideways_row.dart';
import '../widgets/exam_dates_widget.dart' show shortExamTime;
import '../widgets/common/app_tappable.dart';

typedef _Exam = ({String code, String name, ExamSchedule exam});

class CourseAnnouncementsScreen extends StatefulWidget {
  const CourseAnnouncementsScreen({super.key});

  @visibleForTesting
  static Future<List<Timetable>> Function()? timetablesForTest;

  @visibleForTesting
  static Stream<List<CourseAnnouncement>> Function(
    List<String> courseCodes,
    String campusCode,
  )?
  announcementsStreamForTest;

  @visibleForTesting
  static Stream<UserReputation?> Function()? reputationStreamForTest;

  @visibleForTesting

  @visibleForTesting
  static String? authorUidForTest;

  @override
  State<CourseAnnouncementsScreen> createState() =>
      _CourseAnnouncementsScreenState();
}

class _CourseAnnouncementsScreenState extends State<CourseAnnouncementsScreen> with WatchStudentFeatures {
  late final CourseAnnouncementService _announcementService =
      CourseAnnouncementService();
  late final TimetableService _timetableService = TimetableService();
  late final AuthService _authService = AuthService();
  late final ReputationService _reputationService = ReputationService();

  List<Timetable> _timetables = [];
  Timetable? _selectedTimetable;
  List<CourseAnnouncement> _allAnnouncements = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _updatesFailed = false;
  bool _showPast = false;

  /// The only course shown, or null for all of them.
  String? _course;
  StreamSubscription? _announcementsSub;
  StreamSubscription? _repSub;
  UserReputation? _currentUserRep;
  final Map<String, AnnouncementUserState> _userStates = {};

  @override
  void initState() {
    super.initState();
    _loadTimetables();
    _subscribeToReputation();
    CommandPaletteActions.register(
      DrawerScreen.announcements,
      () => [
        if (_participating && _selectedTimetable != null)
          CommandPaletteEntry(
            label: 'Post an update',
            subtitle: 'Share a class update or quiz change',
            icon: Icons.campaign_outlined,
            category: CommandCategory.context,
            onSelect: _showPostDialog,
          ),
        CommandPaletteEntry(
          label: _showPast ? 'Show what is coming up' : 'Show past updates',
          subtitle: 'For the courses on your timetable',
          icon: Icons.history_rounded,
          category: CommandCategory.context,
          onSelect: () {
            if (!mounted) return;
            setState(() => _showPast = !_showPast);
          },
        ),
      ],
    );
  }

  /// [TimetableService.listStamp] as of the last load.
  String? _loadedStamp;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the shell turns tickers off behind it.
    if (TickerMode.valuesOf(context).enabled &&
        _loadedStamp != null &&
        _loadedStamp != TimetableService.listStamp) {
      _loadTimetables();
    }
  }

  @override
  void dispose() {
    CommandPaletteActions.unregister(DrawerScreen.announcements);
    _announcementsSub?.cancel();
    _repSub?.cancel();
    super.dispose();
  }

  void _subscribeToReputation() {
    final stream =
        CourseAnnouncementsScreen.reputationStreamForTest?.call() ??
        _reputationService.watchCurrentUserReputation();
    _repSub = stream.listen((rep) {
      if (mounted) setState(() => _currentUserRep = rep);
    });
  }

  Future<void> _loadTimetables() async {
    _loadedStamp = TimetableService.listStamp;
    setState(() {
      _isLoading = _timetables.isEmpty;
      _loadFailed = false;
    });
    final List<Timetable> timetables;
    try {
      timetables =
          await (CourseAnnouncementsScreen.timetablesForTest?.call() ??
              _timetableService.getAllTimetables());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadFailed = _timetables.isEmpty;
        _loadedStamp = '';
      });
      return;
    }
    final starting = await startingTimetable(
      timetables,
      otherwise:
          timetables.where((t) => t.id == _selectedTimetable?.id).firstOrNull,
    );
    if (!mounted) return;
    setState(() {
      _timetables = timetables;
      if (timetables.isNotEmpty) {
        _selectedTimetable = starting;
        _subscribeToAnnouncements();
      } else {
        _isLoading = false;
      }
    });
  }

  void _subscribeToAnnouncements() {
    _announcementsSub?.cancel();
    final timetable = _selectedTimetable;
    if (timetable == null) {
      setState(() {
        _allAnnouncements = [];
        _isLoading = false;
      });
      return;
    }

    final courseCodes =
        timetable.selectedSections.map((s) => s.courseCode).toSet().toList();

    if (courseCodes.isEmpty) {
      setState(() {
        _allAnnouncements = [];
        _isLoading = false;
      });
      return;
    }

    // The timetable's campus, which may not be the app's.
    final stream =
        CourseAnnouncementsScreen.announcementsStreamForTest?.call(
          courseCodes,
          timetable.campus.code,
        ) ??
        _announcementService.watchAnnouncements(
          courseCodes,
          timetable.campus.code,
        );
    _announcementsSub = stream.listen(
          (announcements) {
            setState(() {
              _allAnnouncements = announcements;
              _isLoading = false;
              _updatesFailed = false;
            });
            _loadUserStates(announcements);
          },
          onError: (e) {
            setState(() {
              _isLoading = false;
              _updatesFailed = true;
            });
          },
        );
  }

  void _loadUserStates(List<CourseAnnouncement> announcements) {
    if (CourseAnnouncementsScreen.announcementsStreamForTest != null) return;
    final newIds =
        announcements
            .map((a) => a.id)
            .where((id) => !_userStates.containsKey(id))
            .toList();
    if (newIds.isEmpty) return;
    _announcementService.fetchUserStates(newIds).then((states) {
      if (mounted) setState(() => _userStates.addAll(states));
    });
  }

  static DateTime _dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

  /// Posts and exams by day: what is next first, or for the past, what was last.
  List<(DateTime, List<CourseAnnouncement>, List<_Exam>)> _days() {
    final today = _dayOf(DateTime.now());
    bool shown(String code, DateTime at) =>
        (_course == null || code == _course) && _dayOf(at).isBefore(today) == _showPast;
    final codes = _getCourseCodes().toSet();
    final posts = <DateTime, List<CourseAnnouncement>>{};
    final exams = <DateTime, List<_Exam>>{};
    for (final a in _allAnnouncements) {
      if (shown(a.courseCode, a.eventDate)) (posts[_dayOf(a.eventDate)] ??= []).add(a);
    }
    for (final c in _selectedTimetable?.availableCourses ?? const <Course>[]) {
      if (!codes.contains(c.courseCode)) continue;
      for (final (name, exam) in [('Midsem', c.midSemExam), ('Compre', c.endSemExam)]) {
        if (exam != null && shown(c.courseCode, exam.date)) {
          (exams[_dayOf(exam.date)] ??= []).add((code: c.courseCode, name: name, exam: exam));
        }
      }
    }
    int minutes(CourseAnnouncement a) =>
        a.startTime == null ? -1 : a.startTime!.hour * 60 + a.startTime!.minute;
    final days = {...posts.keys, ...exams.keys}.toList()..sort();
    return [
      for (final day in _showPast ? days.reversed : days)
        (
          day,
          [...?posts[day]]..sort((a, b) => minutes(a).compareTo(minutes(b))),
          [...?exams[day]]..sort((a, b) => a.exam.timeSlot.index.compareTo(b.exam.timeSlot.index)),
        ),
    ];
  }

  void _onTimetableChanged(Timetable? timetable) {
    setState(() {
      _selectedTimetable = timetable;
      _course = null;
      _isLoading = true;
    });
    _subscribeToAnnouncements();
  }

  List<String> _getCourseCodes() {
    return _selectedTimetable?.selectedSections
            .map((s) => s.courseCode)
            .toSet()
            .toList() ??
        [];
  }

  Map<String, List<String>> _getCoursesSectionsMap() {
    final map = <String, List<String>>{};
    for (final s
        in _selectedTimetable?.selectedSections ?? <SelectedSection>[]) {
      map.putIfAbsent(s.courseCode, () => []);
      if (!map[s.courseCode]!.contains(s.sectionId)) {
        map[s.courseCode]!.add(s.sectionId);
      }
    }
    return map;
  }

  // ── Dialog launchers ──────────────────────────────────────────────────

  bool get _participating => StudentFeatures.instance.allows(
    StudentFeature.updates,
    CourseAnnouncementsScreen.announcementsStreamForTest == null
        ? _announcementService.userCampus()
        : _selectedTimetable?.campus.code,
  );

  void _showPostDialog() {
    if (!_participating) return;
    final courseSections = _getCoursesSectionsMap();
    if (courseSections.isEmpty) {
      ToastService.showError('No courses in selected timetable');
      return;
    }
    if (_currentUserRep?.isSuspended == true) {
      ToastService.showError('You are temporarily suspended from posting');
      return;
    }
    AppDialog.open<void>(
      context: context,
      builder: (_) => PostAnnouncementDialog(
        courseSections: courseSections,
        onPost: (
          title,
          description,
          courseCode,
          sectionId,
          eventDate,
          startTime,
          endTime,
          source,
          confidence,
        ) async {
          try {
            if (!_participating) {
              ToastService.showInfo('Posting is paused for your campus.');
              return false;
            }
            await _announcementService.postAnnouncement(
              title: title,
              description: description,
              courseCode: courseCode,
              sectionId: sectionId,
              campus: _announcementService.userCampus() ??
                  _selectedTimetable!.campus.code,
              eventDate: eventDate,
              startTime: startTime,
              endTime: endTime,
              source: source,
              confidence: confidence,
            );
            ToastService.showSuccess('Announcement posted');
            return true;
          } catch (e) {
            ToastService.showError('Couldn\'t post announcement');
            return false;
          }
        },
      ),
    );
  }

  void _showFlagDialog(CourseAnnouncement announcement) {
    if (_currentUserRep?.isSuspended == true) {
      ToastService.showError('You are temporarily suspended');
      return;
    }
    AppDialog.open<void>(
      context: context,
      builder: (_) => FlagDialog(
        onSubmit: (reason, counterSourceUrl, confidence) async {
          final prev =
              _userStates[announcement.id] ?? const AnnouncementUserState();
          if (mounted) {
            setState(() {
              _userStates[announcement.id] = prev.copyWith(
                flag:
                    () => AnnouncementFlag(
                      uid: '',
                      reason: reason,
                      counterSourceUrl: counterSourceUrl,
                      confidence: confidence,
                      weight: 1,
                      timestamp: DateTime.now(),
                    ),
              );
            });
          }
          try {
            await _announcementService.submitFlag(
              announcementId: announcement.id,
              reason: reason,
              counterSourceUrl: counterSourceUrl,
              confidence: confidence,
            );
            ToastService.showSuccess('Flag submitted');
            return true;
          } catch (e) {
            if (mounted) setState(() => _userStates[announcement.id] = prev);
            ToastService.showError('Couldn\'t submit flag');
            return false;
          }
        },
      ),
    );
  }

  void _showAcceptCorrectionDialog(CourseAnnouncement announcement) {
    AppDialog.open<void>(
      context: context,
      builder: (_) => AcceptCorrectionDialog(
        onSubmit: (correctionText, correctionSource) async {
          try {
            await _announcementService.acceptCorrection(
              announcementId: announcement.id,
              correctionText: correctionText,
              correctionSource: correctionSource,
            );
            ToastService.showSuccess('Correction accepted');
            return true;
          } catch (e) {
            ToastService.showError('Couldn\'t accept correction');
            return false;
          }
        },
      ),
    );
  }

  Future<void> _confirmDelete(CourseAnnouncement announcement) async {
    String warning = 'Are you sure you want to delete this announcement?';
    if (announcement.isDisputed || announcement.isCorrectionAccepted) {
      warning +=
          '\n\nThis post is ${announcement.disputeState.replaceAll('_', ' ')}. '
          'Deleting it will incur a reputation penalty.';
    }
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Delete announcement',
      message: warning,
      confirmLabel: 'Delete',
      isDangerous: true,
    );
    if (confirmed) {
      try {
        await _announcementService.deleteAnnouncement(announcement.id);
        ToastService.showSuccess('Announcement deleted');
      } catch (e) {
        ToastService.showError('Couldn\'t delete announcement');
      }
    }
  }

  void _openGoogleCalendar(CourseAnnouncement announcement) {
    web_utils.openUrl(announcement.googleCalendarUrl);
  }

  // ── Formatting helpers ────────────────────────────────────────────────

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays < 7) return '${diff.inDays}d ago';
    return formatDayMonthYear(dt);
  }

  /// What a day is called, and how far off it is.
  static (String, String) _dayNames(DateTime day) {
    final away = day.difference(_dayOf(DateTime.now())).inHours / 24;
    final days = away.round();
    final weekday = const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day.weekday - 1];
    final date = formatDayMonth(day);
    return switch (days) {
      0 => ('Today', '$weekday $date'),
      1 => ('Tomorrow', '$weekday $date'),
      > 1 && < 7 => (weekday, date),
      >= 7 && < 14 => ('$weekday $date', 'in $days days'),
      >= 14 => ('$weekday $date', 'in ${days ~/ 7} weeks'),
      -1 => ('Yesterday', '$weekday $date'),
      _ => ('$weekday $date', ''),
    };
  }

  String _formatTimeRange(TimeOfDay start, TimeOfDay? end) {
    final s = _formatTime(start);
    if (end == null) return s;
    return '$s – ${_formatTime(end)}';
  }

  String _formatTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $period';
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Updates',
        actions: [
          PageInfoHelper.infoButton(
            context,
            PageInfoHelper.announcements,
            key: TutorialKeys.infoAnnouncements,
          ),
          if (_currentUserRep != null) _buildRepChip(theme),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          if (!_participating)
            const Padding(padding: EdgeInsets.all(12), child: Text('Posts and reactions are paused for your campus. You can still report an update.'))
          else if (_currentUserRep?.isSuspended == true)
            _buildSuspensionBanner(theme),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: _centred(_buildControls(theme)),
          ),
          Expanded(child: _buildBody(theme)),
        ],
      ),
    );
  }

  Color _tierColor(BuildContext context, TrustTier tier) => switch (tier) {
    TrustTier.newUser => AppDesign.muted(context),
    TrustTier.contributor => AppDesign.info(context),
    TrustTier.reliable => AppDesign.success(context),
    TrustTier.trusted => Theme.of(context).colorScheme.tertiary,
  };

  Widget _buildRepChip(ThemeData theme) {
    final rep = _currentUserRep!;
    final tier = rep.tier;
    final color = _tierColor(context, tier);
    // Center, since fixed padding clips the pill in a compact app bar.
    return Center(
      child: Tooltip(
        message: 'Your posting score. It goes up when others find your updates right.',
        triggerMode: TooltipTriggerMode.tap,
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: AppDesign.chipBorderRadius(context),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.star_rounded, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              ResponsiveService.isMobile(context)
                  ? '${rep.decayedScore}'
                  : '${rep.decayedScore} · ${UserReputation.tierName(tier)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildSuspensionBanner(ThemeData theme) {
    final until = _currentUserRep!.suspendedUntil;
    final daysLeft =
        until != null ? until.difference(DateTime.now()).inDays + 1 : 0;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: theme.colorScheme.error.withValues(alpha: 0.1),
      child: Row(
        children: [
          Icon(Icons.block, size: 16, color: theme.colorScheme.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'You are suspended from posting for $daysLeft more day${daysLeft == 1 ? '' : 's'}.',
              style: TextStyle(fontSize: 13, color: theme.colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }

  static const _feedWidth = 760.0;

  Widget _centred(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: _feedWidth),
      child: child,
    ),
  );

  /// Whose courses, the way to post, and one button per course.
  Widget _buildControls(ThemeData theme) {
    final selected = _selectedTimetable;
    if (selected == null) return const SizedBox.shrink();
    String named(Timetable t) => t.name.isNotEmpty ? t.name : 'Timetable ${t.id}';
    final today = _dayOf(DateTime.now());
    final counts = <String, int>{};
    for (final a in _allAnnouncements) {
      if (_dayOf(a.eventDate).isBefore(today) == _showPast) {
        counts[a.courseCode] = (counts[a.courseCode] ?? 0) + 1;
      }
    }
    Widget chip(String label, bool on, VoidCallback onTap, {IconData? icon}) => FilterChip(
      label: Text(label),
      avatar: icon == null
          ? null
          : Icon(icon, size: 16, color: on ? theme.colorScheme.onPrimary : null),
      showCheckmark: false,
      selected: on,
      onSelected: (_) => setState(onTap),
    );
    return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: PopupMenuButton<String>(
                    clipBehavior: Clip.antiAlias,
                    tooltip: 'Switch timetable',
                    borderRadius: AppDesign.buttonBorderRadius(context),
                    onSelected: (id) => _onTimetableChanged(_timetables.firstWhere((t) => t.id == id)),
                    itemBuilder: (context) => [
                      for (final t in _timetables)
                        AppMenuChoice(value: t.id, label: named(t), selected: t.id == selected.id),
                    ],
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              named(selected),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                          ),
                          const Icon(Icons.arrow_drop_down_rounded),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_participating)
                FilledButton.icon(
                  onPressed: _showPostDialog,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(
                    MediaQuery.sizeOf(context).width < 360 * MediaQuery.textScalerOf(context).scale(1)
                        ? 'Post'
                        : 'Post an update',
                  ),
                ),
            ],
          ),
          if (_getCourseCodes().isNotEmpty)
            Row(spacing: 6, children: [
              Expanded(child: SidewaysRow.of(spacing: 6, [
              chip('All', _course == null, () => _course = null),
              for (final code in _getCourseCodes())
                chip(
                  counts[code] == null ? code : '$code · ${counts[code]}',
                  _course == code,
                  () => _course = _course == code ? null : code,
                ),
              ])),
              // Not among the ones that scroll: it is for any of them.
              chip('Past', _showPast, () => _showPast = !_showPast, icon: Icons.history_rounded),
            ]),
        ],
    );
  }

  Widget _buildBody(ThemeData theme) {
    if (_isLoading) {
      return const AnnouncementsSkeleton();
    }
    if (_loadFailed) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_outlined,
        title: "Couldn't load your timetables",
        subtitle: 'Check your connection and try again.',
        actionLabel: 'Try again',
        onAction: _loadTimetables,
      );
    }
    if (_timetables.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.schedule,
        title: 'No timetable yet',
        subtitle: 'Create a timetable to see updates for its courses.',
      );
    }
    if (_getCourseCodes().isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.class_outlined,
        title: 'This timetable is empty',
        subtitle: 'Add courses to it to see their updates.',
      );
    }
    final days = _days();
    final posted = days.any((d) => d.$2.isNotEmpty);
    if (days.isEmpty && !_updatesFailed) {
      return EmptyStateWidget(
        icon: _showPast ? Icons.history_rounded : Icons.campaign_outlined,
        title: _showPast ? 'Nothing in the past' : 'Nothing coming up',
        subtitle: 'No updates or exams for ${_course ?? 'your courses'}.',
      );
    }
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final palette = CoursePalette.forSections(
      context,
      _selectedTimetable?.selectedSections ?? const [],
    );
    return RefreshIndicator(
      onRefresh: _loadTimetables,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          if (_updatesFailed)
            _centred(
              Row(
                children: [
                  Icon(Icons.cloud_off_outlined, size: 18, color: theme.colorScheme.error),
                  const SizedBox(width: 8),
                  const Expanded(child: Text("Couldn't load the updates")),
                  TextButton(onPressed: _loadTimetables, child: const Text('Try again')),
                ],
              ),
            )
          else if (!posted)
            _centred(
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: SizedBox(width: double.infinity, child: Text('Nobody has posted for ${_course ?? 'your courses'} yet', style: quiet)),
              ),
            ),
          for (final day in days) _centred(_buildDay(day, palette, theme)),
        ],
      ),
    );
  }

  Widget _buildDay(
    (DateTime, List<CourseAnnouncement>, List<_Exam>) day,
    CoursePalette palette,
    ThemeData theme,
  ) {
    final (at, posts, exams) = day;
    final (name, away) = _dayNames(at);
    final quiet = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final title = Text(name, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700));
    final items = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final post in posts) _buildAnnouncementCard(post, palette.colorFor(post.courseCode), theme),
        for (final exam in exams) _buildExam(exam, palette.colorFor(exam.code), theme),
      ],
    );
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: LayoutBuilder(
        builder: (context, box) {
          final scale = MediaQuery.textScalerOf(context).scale(1);
          if (box.maxWidth < 560 * scale) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 6,
              children: [
                Semantics(
                  header: true,
                  child: Row(spacing: 8, children: [title, Expanded(child: Text(away, style: quiet))]),
                ),
                items,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 104 * scale,
                child: Padding(
                  padding: const EdgeInsets.only(top: 9),
                  child: Semantics(
                    header: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [title, if (away.isNotEmpty) Text(away, style: quiet)],
                    ),
                  ),
                ),
              ),
              Expanded(child: items),
            ],
          );
        },
      ),
    );
  }

  /// A card with the course's colour down its side.
  Widget _card({required Color color, required Widget child, bool quiet = false}) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: TabulrSurface(
      level: quiet ? TabulrSurfaceLevel.canvas : TabulrSurfaceLevel.panel,
      borderColor: quiet ? Theme.of(context).colorScheme.outlineVariant : null,
      child: Stack(
        children: [
          Positioned(left: 0, top: 0, bottom: 0, width: 4, child: ColoredBox(color: color)),
          child,
        ],
      ),
    ),
  );

  Widget _buildExam(_Exam exam, Color color, ThemeData theme) => _card(
    color: color,
    quiet: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 11, 14, 11),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 10,
              runSpacing: 2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(exam.code, style: theme.textTheme.labelLarge?.copyWith(color: color)),
                Text(exam.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  shortExamTime(TimeSlotInfo.getTimeSlotName(
                    exam.exam.timeSlot,
                    campus: _selectedTimetable!.campus.code,
                  )),
                  style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Icon(Icons.assignment_outlined, size: 18, color: theme.colorScheme.onSurfaceVariant),
        ],
      ),
    ),
  );

  // ── Announcement card ─────────────────────────────────────────────────

  Widget _buildAnnouncementCard(
    CourseAnnouncement announcement,
    Color color,
    ThemeData theme,
  ) {
    final isAuthor =
        announcement.authorUid ==
        (CourseAnnouncementsScreen.authorUidForTest ?? _authService.bitsDocId);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final corrected = announcement.isCorrectionAccepted;

    return _card(
          color: color,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 6, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            [
                              announcement.courseCode,
                              if (announcement.isSectionSpecific)
                                announcement.sectionId,
                            ].join(' · '),
                            style: theme.textTheme.labelLarge?.copyWith(color: color),
                          ),
                          if (announcement.hasTime)
                            Text(
                              _formatTimeRange(
                                announcement.startTime!,
                                announcement.endTime,
                              ),
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    _buildCardMenu(announcement, isAuthor),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        announcement.title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          decoration:
                              corrected ? TextDecoration.lineThrough : null,
                          color:
                              corrected
                                  ? theme.colorScheme.onSurfaceVariant
                                  : null,
                        ),
                      ),
                      if (corrected && announcement.correctionText != null) ...[
                        const SizedBox(height: 8),
                        _buildCorrectionBanner(announcement, theme),
                      ],
                      if (announcement.isDisputed) ...[
                        const SizedBox(height: 8),
                        _buildDisputeBanner(announcement, theme, isAuthor),
                      ],
                      if (announcement.description.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          announcement.description,
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                      const SizedBox(height: 8),
                      _buildVerification(announcement, theme),
                      const SizedBox(height: 2),
                      Text(
                        [
                          announcement.authorName,
                          _relativeTime(announcement.createdAt),
                          if (announcement.source.isSourced)
                            announcement.source.label,
                        ].join(' · '),
                        style: muted,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                _buildActionRow(announcement, isAuthor),
              ],
            ),
          ),
    );
  }

  Widget _buildCardMenu(CourseAnnouncement announcement, bool isAuthor) {
    final flagged = _userStates[announcement.id]?.flag != null;
    return PopupMenuButton<VoidCallback>(
      clipBehavior: Clip.antiAlias,
      tooltip: 'More for this update',
      icon: const Icon(Icons.more_vert, size: 20),
      onSelected: (action) => action(),
      itemBuilder:
          (context) => [
            PopupMenuItem(
              value: () => _openGoogleCalendar(announcement),
              child: const Text('Add to Google Calendar'),
            ),
            if (!isAuthor && !announcement.isCorrectionAccepted)
              PopupMenuItem(
                value: () => _showFlagDialog(announcement),
                enabled: !flagged,
                child: Text(
                  flagged ? 'You reported this' : 'Report a mistake',
                ),
              ),
            if (isAuthor)
              PopupMenuItem(
                value: () => _confirmDelete(announcement),
                child: Text(
                  'Delete',
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
    );
  }

  Widget _buildCorrectionBanner(
    CourseAnnouncement announcement,
    ThemeData theme,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppDesign.success(context).withValues(alpha: 0.08),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color: AppDesign.success(context).withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.check_circle,
                size: 16,
                color: AppDesign.success(context),
              ),
              const SizedBox(width: 6),
              Text(
                'Correction',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppDesign.success(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            announcement.correctionText!,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          if (announcement.correctionSource != null) ...[
            const SizedBox(height: 4),
            AppTappable(
              borderRadius: AppDesign.borderRadiusSm,
              onTap: () => web_utils.openUrl(announcement.correctionSource!),
              child: Text(
                'Source: ${announcement.correctionSource}',
                style: TextStyle(
                  fontSize: 11,
                  color: AppDesign.info(context),
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDisputeBanner(
    CourseAnnouncement announcement,
    ThemeData theme,
    bool isAuthor,
  ) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.error.withValues(alpha: 0.08),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(
          color: theme.colorScheme.error.withValues(alpha: 0.2),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 16,
                color: theme.colorScheme.error,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Flagged as potentially incorrect',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ],
          ),
          if (announcement.topFlagReason != null) ...[
            const SizedBox(height: 4),
            Text(
              'Reason: ${announcement.topFlagReason}',
              style: TextStyle(
                fontSize: 11,
                color: theme.colorScheme.error.withValues(alpha: 0.8),
              ),
            ),
          ],
          if (isAuthor) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 30,
              child: TextButton.icon(
                onPressed: () => _showAcceptCorrectionDialog(announcement),
                icon: const Icon(Icons.edit, size: 14),
                label: const Text(
                  'Accept & Correct',
                  style: TextStyle(fontSize: 12),
                ),
                style: AppButtonStyles.danger(context),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// How far to trust the post, in one line and in words.
  Widget _buildVerification(CourseAnnouncement a, ThemeData theme) {
    String people(int n) => n == 1 ? '1 classmate' : '$n classmates';
    final split = '${a.confirmCount} say right, ${a.denyCount} say wrong';
    final (icon, color, text) = switch (a.verificationState) {
      'community_verified' => (
        Icons.verified,
        AppDesign.success(context),
        'Confirmed by ${people(a.confirmCount)}',
      ),
      'partially_verified' => (
        Icons.check_circle_outline,
        AppDesign.info(context),
        a.denyCount > 0
            ? 'Probably right: $split'
            : 'Backed by ${people(a.confirmCount)} so far',
      ),
      'contested' => (
        Icons.warning_amber_rounded,
        AppDesign.warning(context),
        'Classmates disagree: $split',
      ),
      'likely_incorrect' => (
        Icons.error_outline,
        AppDesign.danger(context),
        'Probably wrong: $split',
      ),
      _ => (
        Icons.help_outline,
        theme.colorScheme.onSurfaceVariant,
        a.isStale && a.eventDate.isAfter(DateTime.now())
            ? 'Nobody has confirmed this, and it is coming up soon'
            : a.confirmCount + a.denyCount > 0
            ? 'Not settled yet: $split'
            : 'Not confirmed yet',
      ),
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ── Action row ────────────────────────────────────────────────────────

  /// Shows [next] at once and puts the old state back if [save] is refused.
  Future<void> _react(
    String id,
    AnnouncementUserState next,
    Future<void> Function() save,
  ) async {
    final previous = _userStates[id];
    setState(() => _userStates[id] = next);
    try {
      await save();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        previous == null
            ? _userStates.remove(id)
            : _userStates[id] = previous;
      });
      ToastService.showError("Couldn't save that. Try again.");
    }
  }

  Widget _buildActionRow(CourseAnnouncement announcement, bool isAuthor) {
    if (!_participating) return const SizedBox.shrink();
    final id = announcement.id;
    final state = _userStates[id] ?? const AnnouncementUserState();
    final verdict = state.verification?.type;

    Widget verdictButton(
      VerificationType type,
      IconData icon,
      String label,
      int count,
      Color color,
    ) => ReactionButton(
      icon: icon,
      label: label,
      count: count,
      isActive: verdict == type,
      activeColor: color,
      onTap:
          verdict == type
              ? null
              : () => _react(
                id,
                state.copyWith(
                  verification:
                      () => AnnouncementVerification(
                        uid: '',
                        type: type,
                        weight: 1,
                        timestamp: DateTime.now(),
                      ),
                ),
                () => _announcementService.submitVerification(
                  announcementId: id,
                  type: type,
                ),
              ),
    );

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (!isAuthor && !announcement.isCorrectionAccepted) ...[
          verdictButton(
            VerificationType.confirm,
            Icons.check_rounded,
            'Right',
            announcement.confirmCount,
            AppDesign.success(context),
          ),
          verdictButton(
            VerificationType.deny,
            Icons.close_rounded,
            'Wrong',
            announcement.denyCount,
            AppDesign.danger(context),
          ),
        ],
        ReactionButton(
          icon: Icons.thumb_up_outlined,
          label: 'Helpful',
          secondary: true,
          count: announcement.upvotes,
          isActive: state.vote == 1,
          activeColor: AppDesign.info(context),
          onTap:
              () => _react(
                id,
                state.copyWith(vote: () => state.vote == 1 ? null : 1),
                () => _announcementService.toggleVote(id, 1),
              ),
        ),
      ],
    );
  }
}

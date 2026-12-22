import 'dart:async';
import '../utils/datetime_utils.dart';
import '../utils/web_utils.dart' as web_utils;
import 'package:flutter/material.dart';
import '../models/announcement_flag.dart';
import '../models/announcement_source.dart';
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
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/app_destinations.dart';
import '../widgets/command_palette.dart';
import '../widgets/common/app_button.dart';
import '../utils/page_info_helper.dart';
import '../services/ui/tutorial_service.dart';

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
  static Map<String, TrustTier>? authorTiersForTest;

  @visibleForTesting
  static String? authorUidForTest;

  @override
  State<CourseAnnouncementsScreen> createState() =>
      _CourseAnnouncementsScreenState();
}

class _CourseAnnouncementsScreenState extends State<CourseAnnouncementsScreen> {
  late final CourseAnnouncementService _announcementService =
      CourseAnnouncementService();
  late final TimetableService _timetableService = TimetableService();
  late final AuthService _authService = AuthService();
  late final ReputationService _reputationService = ReputationService();

  List<Timetable> _timetables = [];
  Timetable? _selectedTimetable;
  List<CourseAnnouncement> _allAnnouncements = [];
  List<CourseAnnouncement> _announcements = [];
  bool _isLoading = true;
  bool _loadFailed = false;
  bool _showExpired = false;
  StreamSubscription? _announcementsSub;
  StreamSubscription? _repSub;
  UserReputation? _currentUserRep;
  final Map<String, TrustTier> _authorTiers = {};
  final Map<String, AnnouncementUserState> _userStates = {};

  @override
  void initState() {
    super.initState();
    _loadTimetables();
    _subscribeToReputation();
    CommandPaletteActions.register(
      DrawerScreen.announcements,
      () => [
        if (_selectedTimetable != null)
          CommandPaletteEntry(
            label: 'Post Announcement',
            subtitle: 'Share a class update or quiz change',
            icon: Icons.campaign_outlined,
            category: CommandCategory.context,
            onSelect: _showPostDialog,
          ),
        CommandPaletteEntry(
          label: _showExpired ? 'Hide Past Events' : 'Show Past Events',
          subtitle: 'Toggle past announcement visibility',
          icon: Icons.history_rounded,
          category: CommandCategory.context,
          onSelect: () {
            if (!mounted) return;
            setState(() {
              _showExpired = !_showExpired;
              _applyFilter();
            });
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
    if (!mounted) return;
    setState(() {
      _timetables = timetables;
      if (timetables.isNotEmpty) {
        _selectedTimetable =
            timetables
                .where((t) => t.id == _selectedTimetable?.id)
                .firstOrNull ??
            defaultTimetable(timetables);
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
        _announcements = [];
        _isLoading = false;
      });
      return;
    }

    final courseCodes =
        timetable.selectedSections.map((s) => s.courseCode).toSet().toList();

    if (courseCodes.isEmpty) {
      setState(() {
        _announcements = [];
        _isLoading = false;
      });
      return;
    }

    // Campus comes from the timetable itself, not CampusService: picking a
    // timetable here does not switch the app's campus, and course codes repeat
    // across campuses.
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
              _applyFilter();
              _isLoading = false;
            });
            _loadAuthorTiers();
            _loadUserStates(announcements);
          },
          onError: (e) {
            setState(() => _isLoading = false);
            ToastService.showError('Failed to load announcements');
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

  void _loadAuthorTiers() {
    final testTiers = CourseAnnouncementsScreen.authorTiersForTest;
    if (testTiers != null) {
      setState(() => _authorTiers.addAll(testTiers));
      return;
    }
    // One batched query per 30 authors instead of a document read each.
    final uids =
        _announcements
            .map((a) => a.authorUid)
            .where((uid) => !_authorTiers.containsKey(uid))
            .toSet();
    if (uids.isEmpty) return;
    _reputationService.getReputations(uids).then((reps) {
      if (!mounted) return;
      setState(() {
        reps.forEach((uid, rep) => _authorTiers[uid] = rep.tier);
      });
    });
  }

  void _applyFilter() {
    if (_showExpired) {
      _announcements = List.of(_allAnnouncements);
    } else {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      _announcements =
          _allAnnouncements.where((a) => !a.eventDate.isBefore(today)).toList();
    }
  }

  void _onTimetableChanged(Timetable? timetable) {
    setState(() {
      _selectedTimetable = timetable;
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

  void _showPostDialog() {
    final courseSections = _getCoursesSectionsMap();
    if (courseSections.isEmpty) {
      ToastService.showError('No courses in selected timetable');
      return;
    }
    if (_currentUserRep?.isSuspended == true) {
      ToastService.showError('You are temporarily suspended from posting');
      return;
    }
    AppDialog.adaptive(
      context: context,
      title: 'Post Announcement',
      content: _PostAnnouncementDialog(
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
          Navigator.pop(context);
          try {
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
          } catch (e) {
            ToastService.showError('Failed to post announcement');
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
    AppDialog.adaptive(
      context: context,
      title: 'Flag as Incorrect',
      content: _FlagDialog(
        onSubmit: (reason, counterSourceUrl, confidence) async {
          Navigator.pop(context);
          final prev =
              _userStates[announcement.id] ?? const AnnouncementUserState();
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
          try {
            await _announcementService.submitFlag(
              announcementId: announcement.id,
              reason: reason,
              counterSourceUrl: counterSourceUrl,
              confidence: confidence,
            );
            ToastService.showSuccess('Flag submitted');
          } catch (e) {
            if (mounted) setState(() => _userStates[announcement.id] = prev);
            ToastService.showError('Failed to submit flag');
          }
        },
      ),
    );
  }

  void _showAcceptCorrectionDialog(CourseAnnouncement announcement) {
    AppDialog.adaptive(
      context: context,
      title: 'Accept & Correct',
      content: _AcceptCorrectionDialog(
        onSubmit: (correctionText, correctionSource) async {
          Navigator.pop(context);
          try {
            await _announcementService.acceptCorrection(
              announcementId: announcement.id,
              correctionText: correctionText,
              correctionSource: correctionSource,
            );
            ToastService.showSuccess('Correction accepted');
          } catch (e) {
            ToastService.showError('Failed to accept correction');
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
      title: 'Delete Announcement',
      message: warning,
      confirmLabel: 'Delete',
      isDangerous: true,
    );
    if (confirmed) {
      try {
        await _announcementService.deleteAnnouncement(announcement.id);
        ToastService.showSuccess('Announcement deleted');
      } catch (e) {
        ToastService.showError('Failed to delete announcement');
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
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  String _formatEventDate(DateTime dt) =>
      '${const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][dt.weekday - 1]} '
      '${dt.day} ${monthAbbrev(dt.month)}';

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
        title: 'Announcements',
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
      floatingActionButton:
          _selectedTimetable != null
              ? FloatingActionButton(
                onPressed: _showPostDialog,
                heroTag: 'announcements_post',
                tooltip: 'Post announcement',
                child: const Icon(Icons.add),
              )
              : null,
      body: Column(
        children: [
          if (_currentUserRep?.isSuspended == true)
            _buildSuspensionBanner(theme),
          _buildTimetablePicker(theme),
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
    // Center instead of fixed vertical padding: desktop AppBars can use a
    // compact 44 px toolbarHeight, where symmetric(vertical: 12) crushes the
    // pill to 20 px and clips the text.
    return Center(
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
              '${rep.decayedScore} · ${UserReputation.tierName(tier)}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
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

  Widget _buildTimetablePicker(ThemeData theme) {
    final selected = _selectedTimetable;
    if (ResponsiveService.isMobile(context) && selected != null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(
            bottom: BorderSide(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.calendar_view_week_outlined,
              size: 18,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                selected.name.isNotEmpty ? selected.name : 'Selected timetable',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Switch timetable',
              icon: const Icon(Icons.unfold_more_rounded),
              onSelected: (id) {
                final timetable = _timetables.firstWhere((t) => t.id == id);
                _onTimetableChanged(timetable);
              },
              itemBuilder:
                  (context) => [
                    for (final timetable in _timetables)
                      PopupMenuItem(
                        value: timetable.id,
                        child: Text(
                          timetable.name.isNotEmpty
                              ? timetable.name
                              : 'Timetable ${timetable.id}',
                        ),
                      ),
                  ],
            ),
          ],
        ),
      );
    }
    return Container(
      padding: ResponsiveService.getAdaptivePadding(
        context,
        const EdgeInsets.all(16),
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          bottom: BorderSide(
            color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
          ),
        ),
      ),
      child: DropdownButtonFormField<String>(
        borderRadius: AppDesign.cardBorderRadius(context),
        isExpanded: true,
        initialValue: _selectedTimetable?.id,
        decoration: AppDesign.inputDecoration(
          context,
          label: 'Select Timetable',
        ),
        items:
            _timetables
                .map(
                  (t) => DropdownMenuItem(
                    value: t.id,
                    child: Text(
                      t.name.isNotEmpty ? t.name : 'Timetable ${t.id}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                )
                .toList(),
        onChanged: (id) {
          final timetable = _timetables.firstWhere((t) => t.id == id);
          _onTimetableChanged(timetable);
        },
      ),
    );
  }

  Widget _buildShowOlderToggle(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Row(
        children: [
          FilterChip(
            label: const Text('Show past events'),
            selected: _showExpired,
            showCheckmark: false,
            onSelected: (value) {
              setState(() {
                _showExpired = value;
                _applyFilter();
              });
            },
            avatar: Icon(
              _showExpired ? Icons.history : Icons.history_outlined,
              size: 18,
            ),
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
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
    if (_announcements.isEmpty) {
      return Column(
        children: [
          _buildShowOlderToggle(theme),
          Expanded(
            child: EmptyStateWidget(
              icon: Icons.campaign_outlined,
              title:
                  _showExpired
                      ? 'No updates for your courses yet'
                      : 'Nothing coming up for your courses',
              subtitle: 'Heard about a quiz or a room change? Post it with +.',
            ),
          ),
        ],
      );
    }
    return Column(
      children: [
        _buildShowOlderToggle(theme),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadTimetables,
            child: ListView.builder(
              padding: ResponsiveService.getAdaptivePadding(
                context,
                const EdgeInsets.all(16),
              ),
              itemCount: _announcements.length,
              itemBuilder:
                  (context, index) =>
                      _buildAnnouncementCard(_announcements[index], theme),
            ),
          ),
        ),
      ],
    );
  }

  // ── Announcement card ─────────────────────────────────────────────────

  Widget _buildAnnouncementCard(
    CourseAnnouncement announcement,
    ThemeData theme,
  ) {
    final isAuthor =
        announcement.authorUid ==
        (CourseAnnouncementsScreen.authorUidForTest ?? _authService.bitsDocId);
    final authorTier = _authorTiers[announcement.authorUid];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final corrected = announcement.isCorrectionAccepted;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TabulrSurface(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        [
                          announcement.courseCode,
                          if (announcement.isSectionSpecific)
                            announcement.sectionId,
                        ].join(' · '),
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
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
                      const SizedBox(height: 2),
                      Text(
                        [
                          _formatEventDate(announcement.eventDate),
                          if (announcement.hasTime)
                            _formatTimeRange(
                              announcement.startTime!,
                              announcement.endTime,
                            ),
                        ].join(', '),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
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
                          if (authorTier != null)
                            UserReputation.tierName(authorTier),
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
        ),
      ),
    );
  }

  Widget _buildCardMenu(CourseAnnouncement announcement, bool isAuthor) {
    final flagged = _userStates[announcement.id]?.flag != null;
    return PopupMenuButton<VoidCallback>(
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
            InkWell(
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
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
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
        a.isStale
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
    final id = announcement.id;
    final state = _userStates[id] ?? const AnnouncementUserState();
    final verdict = state.verification?.type;

    Widget verdictButton(
      VerificationType type,
      IconData icon,
      String label,
      int count,
      Color color,
    ) => _ReactionButton(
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
        _ReactionButton(
          icon: Icons.thumb_up_outlined,
          label: 'Helpful',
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

// ══════════════════════════════════════════════════════════════════════════
// Private widgets
// ══════════════════════════════════════════════════════════════════════════

class _ReactionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool isActive;
  final Color activeColor;
  final VoidCallback? onTap;

  const _ReactionButton({
    required this.icon,
    required this.label,
    required this.count,
    required this.isActive,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isActive ? activeColor : scheme.onSurfaceVariant;
    return Semantics(
      selected: isActive,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(count > 0 ? '$label $count' : label),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          disabledForegroundColor: color,
          backgroundColor:
              isActive ? activeColor.withValues(alpha: 0.12) : null,
          side: BorderSide(color: isActive ? activeColor : scheme.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 36),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// Post announcement dialog
// ══════════════════════════════════════════════════════════════════════════

class _PostAnnouncementDialog extends StatefulWidget {
  final Map<String, List<String>> courseSections;
  final Future<void> Function(
    String title,
    String description,
    String courseCode,
    String sectionId,
    DateTime eventDate,
    TimeOfDay? startTime,
    TimeOfDay? endTime,
    AnnouncementSource source,
    String confidence,
  )
  onPost;

  const _PostAnnouncementDialog({
    required this.courseSections,
    required this.onPost,
  });

  @override
  State<_PostAnnouncementDialog> createState() =>
      _PostAnnouncementDialogState();
}

class _PostAnnouncementDialogState extends State<_PostAnnouncementDialog> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _sourceUrlController = TextEditingController();
  String? _selectedCourse;
  String _selectedSection = '';
  DateTime? _selectedDate;
  TimeOfDay? _startTime;
  TimeOfDay? _endTime;
  SourceType _selectedSourceType = SourceType.none;
  String _confidence = 'fairly_sure';
  bool _isPosting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _sourceUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 7)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickStartTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime ?? const TimeOfDay(hour: 9, minute: 0),
    );
    if (picked != null) {
      setState(() {
        _startTime = picked;
        if (_endTime != null && _toMinutes(_endTime!) <= _toMinutes(picked)) {
          _endTime = null;
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          _endTime ??
          TimeOfDay(
            hour: (_startTime?.hour ?? 9) + 1,
            minute: _startTime?.minute ?? 0,
          ),
    );
    if (picked != null) setState(() => _endTime = picked);
  }

  int _toMinutes(TimeOfDay t) => t.hour * 60 + t.minute;

  String _fmtTime(TimeOfDay t) {
    final hour = t.hourOfPeriod == 0 ? 12 : t.hourOfPeriod;
    final min = t.minute.toString().padLeft(2, '0');
    final period = t.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$min $period';
  }

  bool get _canPost =>
      _titleController.text.trim().isNotEmpty &&
      _selectedCourse != null &&
      _selectedDate != null &&
      !_isPosting;

  Future<void> _post() async {
    if (!_canPost) return;
    setState(() => _isPosting = true);
    final url = _sourceUrlController.text.trim();
    final source = AnnouncementSource(
      type: _selectedSourceType,
      url: url.isNotEmpty ? url : null,
    );
    await widget.onPost(
      _titleController.text.trim(),
      _descriptionController.text.trim(),
      _selectedCourse!,
      _selectedSection,
      _selectedDate!,
      _startTime,
      _endTime,
      source,
      _confidence,
    );
  }

  static String _sourceTypeLabel(SourceType t) {
    switch (t) {
      case SourceType.none:
        return 'No source';
      case SourceType.officialLink:
        return 'Official link (website, notice)';
      case SourceType.emailScreenshot:
        return 'Email / notice screenshot';
      case SourceType.lmsLink:
        return 'LMS link';
      case SourceType.photo:
        return 'Photo evidence';
      case SourceType.crossReference:
        return 'Cross-referenced';
      case SourceType.secondhand:
        return 'Secondhand (heard from someone)';
    }
  }

  static bool _needsUrl(SourceType t) {
    return t != SourceType.none && t != SourceType.secondhand;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final courses = widget.courseSections.keys.toList()..sort();

    return Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DropdownButtonFormField<String>(
              borderRadius: AppDesign.cardBorderRadius(context),
              isExpanded: true,
              initialValue: _selectedCourse,
              decoration: AppDesign.inputDecoration(context, label: 'Course *'),
              items:
                  courses
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
              onChanged:
                  (v) => setState(() {
                    _selectedCourse = v;
                    _selectedSection = '';
                  }),
            ),
            if (_selectedCourse != null &&
                widget.courseSections[_selectedCourse]!.isNotEmpty) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                borderRadius: AppDesign.cardBorderRadius(context),
                isExpanded: true,
                initialValue:
                    _selectedSection.isEmpty ? null : _selectedSection,
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Section (optional)',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('All sections'),
                  ),
                  ...widget.courseSections[_selectedCourse]!.map(
                    (s) => DropdownMenuItem(value: s, child: Text(s)),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedSection = v ?? ''),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _titleController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Title *',
                hint: 'e.g. Quiz postponed to next week',
              ),
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _descriptionController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Description (optional)',
              ),
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today, size: 18),
              label: Text(
                _selectedDate != null
                    ? '${_selectedDate!.day}/${_selectedDate!.month}/${_selectedDate!.year}'
                    : 'Pick event date *',
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: AppDesign.buttonBorderRadius(context),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickStartTime,
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(
                      _startTime != null ? _fmtTime(_startTime!) : 'Start time',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.buttonBorderRadius(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _startTime != null ? _pickEndTime : null,
                    icon: const Icon(Icons.access_time, size: 18),
                    label: Text(
                      _endTime != null ? _fmtTime(_endTime!) : 'End time',
                    ),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: AppDesign.buttonBorderRadius(context),
                      ),
                    ),
                  ),
                ),
                if (_startTime != null)
                  IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed:
                        () => setState(() {
                          _startTime = null;
                          _endTime = null;
                        }),
                    tooltip: 'Clear times',
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Divider(
              color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 12),
            Text(
              'Source & Confidence',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<SourceType>(
              borderRadius: AppDesign.cardBorderRadius(context),
              isExpanded: true,
              initialValue: _selectedSourceType,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Source (optional)',
              ),
              items:
                  SourceType.values
                      .map(
                        (t) => DropdownMenuItem(
                          value: t,
                          child: Text(_sourceTypeLabel(t)),
                        ),
                      )
                      .toList(),
              onChanged:
                  (v) => setState(() {
                    _selectedSourceType = v ?? SourceType.none;
                    if (!_needsUrl(_selectedSourceType)) {
                      _sourceUrlController.clear();
                    }
                  }),
            ),
            if (_needsUrl(_selectedSourceType)) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _sourceUrlController,
                style: AppDesign.fieldText(context, size: 14),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Source URL',
                  hint: 'https://...',
                ),
                keyboardType: TextInputType.url,
              ),
            ],
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              borderRadius: AppDesign.cardBorderRadius(context),
              isExpanded: true,
              initialValue: _confidence,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'How sure are you?',
              ),
              items: const [
                DropdownMenuItem(value: 'certain', child: Text('Certain')),
                DropdownMenuItem(
                  value: 'fairly_sure',
                  child: Text('Fairly sure'),
                ),
                DropdownMenuItem(
                  value: 'speculative',
                  child: Text('Speculative'),
                ),
              ],
              onChanged:
                  (v) => setState(() => _confidence = v ?? 'fairly_sure'),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  compact: true,
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                AppButton(
                  label: 'Post',
                  compact: true,
                  isLoading: _isPosting,
                  onTap: _canPost ? _post : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// Flag dialog
// ══════════════════════════════════════════════════════════════════════════

class _FlagDialog extends StatefulWidget {
  final Future<void> Function(
    String reason,
    String? counterSourceUrl,
    String confidence,
  )
  onSubmit;

  const _FlagDialog({required this.onSubmit});

  @override
  State<_FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<_FlagDialog> {
  final _reasonController = TextEditingController();
  final _counterSourceController = TextEditingController();
  String _confidence = 'fairly_sure';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _reasonController.dispose();
    _counterSourceController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _reasonController.text.trim().length >= 20 && !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final counterSource = _counterSourceController.text.trim();
    await widget.onSubmit(
      _reasonController.text.trim(),
      counterSource.isNotEmpty ? counterSource : null,
      _confidence,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final charCount = _reasonController.text.trim().length;

    return Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Explain why this announcement is incorrect. Be specific.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _reasonController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Reason *',
                hint: 'Describe what is incorrect and why...',
              ).copyWith(
                helperText:
                    charCount < 20
                        ? '${20 - charCount} more characters needed'
                        : null,
              ),
              // Mirrors the bound submitFlag enforces (functions/index.js
              // LIMITS), so over-long text is stopped here, not by an error.
              maxLength: 500,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _counterSourceController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Counter-source URL (optional)',
                hint: 'Link to correct information...',
              ).copyWith(counterText: ''),
              maxLength: 500,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              borderRadius: AppDesign.cardBorderRadius(context),
              isExpanded: true,
              initialValue: _confidence,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'How sure are you?',
              ),
              items: const [
                DropdownMenuItem(value: 'certain', child: Text('Certain')),
                DropdownMenuItem(
                  value: 'fairly_sure',
                  child: Text('Fairly sure'),
                ),
              ],
              onChanged:
                  (v) => setState(() => _confidence = v ?? 'fairly_sure'),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  compact: true,
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                AppButton(
                  label: 'Submit Flag',
                  variant: AppButtonVariant.danger,
                  compact: true,
                  isLoading: _isSubmitting,
                  onTap: _canSubmit ? _submit : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════════════
// Accept correction dialog
// ══════════════════════════════════════════════════════════════════════════

class _AcceptCorrectionDialog extends StatefulWidget {
  final Future<void> Function(String correctionText, String? correctionSource)
  onSubmit;

  const _AcceptCorrectionDialog({required this.onSubmit});

  @override
  State<_AcceptCorrectionDialog> createState() =>
      _AcceptCorrectionDialogState();
}

class _AcceptCorrectionDialogState extends State<_AcceptCorrectionDialog> {
  final _correctionController = TextEditingController();
  final _sourceController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _correctionController.dispose();
    _sourceController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _correctionController.text.trim().isNotEmpty && !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final source = _sourceController.text.trim();
    await widget.onSubmit(
      _correctionController.text.trim(),
      source.isNotEmpty ? source : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Flexible(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Provide the correct information. This will be displayed alongside the original post.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.error.withValues(alpha: 0.05),
                borderRadius: AppDesign.cardBorderRadius(context),
              ),
              child: Text(
                'Accepting a correction applies a reputation penalty.',
                style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _correctionController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Correct information *',
                hint: 'What is the correct information?',
              ),
              maxLength: 2000,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sourceController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Source URL (optional)',
                hint: 'Link to correct source...',
              ).copyWith(counterText: ''),
              maxLength: 500,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  compact: true,
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 12),
                AppButton(
                  label: 'Accept Correction',
                  compact: true,
                  isLoading: _isSubmitting,
                  onTap: _canSubmit ? _submit : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

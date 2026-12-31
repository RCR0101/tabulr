import 'package:flutter/material.dart';

import '../utils/app_routes.dart';
import '../utils/design_constants.dart';
import '../utils/guide_content.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/app_tappable.dart';
import '../services/ui/toast_service.dart';
import '../widgets/app_tools.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/guide_visuals.dart';
import '../widgets/workspace_navigation_scope.dart';

class GuideScreen extends StatefulWidget {
  final String? initialAnchor;
  final bool embedded;

  /// The content shown. Defaults to the student guide; the admin handbook
  /// passes its own sections and title.
  final List<GuideSection>? sections;
  final String title;
  final String subtitle;

  /// Topic links point at the public /guide route, so only the student guide
  /// offers them.
  final bool linkable;

  const GuideScreen({
    super.key,
    this.initialAnchor,
    this.embedded = false,
    this.sections,
    this.title = 'Using Tabulr',
    this.subtitle = 'How to use each part of Tabulr',
    this.linkable = true,
  });

  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  static const double _railBreakpoint = 900;

  final TextEditingController _search = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<GuideSection> get _sections => widget.sections ?? guideSections;

  late final Map<String, GlobalKey> _keys = {
    for (final section in _sections)
      for (final topic in section.topics) topic.anchor: GlobalKey(),
  };

  late final _sectionKeys = {for (final s in _sections) s.anchor: GlobalKey()};

  String _query = '';

  late final _topicReady = {
    for (final (i, anchor) in _keys.keys.indexed) anchor: ValueNotifier(i < 3),
  };
  late final Future<void> _topicsShown;
  bool _isNavigating = false;
  int _navigationSequence = 0;

  late final ValueNotifier<String?> _current = ValueNotifier(
    _sections.first.topics.first.anchor,
  );

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_syncCurrent);
    final fragment = Uri.base.fragment;
    final anchor = widget.initialAnchor ?? (fragment.isEmpty ? null : fragment);
    _topicsShown = _showTopics();
    if (anchor != null) _jumpTo(anchor);
  }

  /// Two topics a frame: laying out all of them at once froze the page.
  Future<void> _showTopics() async {
    for (final (i, ready) in _topicReady.values.indexed) {
      if (i.isEven) await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      ready.value = true;
    }
    await WidgetsBinding.instance.endOfFrame;
  }

  @override
  void dispose() {
    _scroll.removeListener(_syncCurrent);
    _scroll.dispose();
    _search.dispose();
    _current.dispose();
    for (final ready in _topicReady.values) {
      ready.dispose();
    }
    super.dispose();
  }

  List<GuideSection> get _visible {
    if (_query.isEmpty) return _sections;
    return [
      for (final section in _sections)
        if (section.topics.any((t) => t.matches(_query)))
          GuideSection(
            title: section.title,
            anchor: section.anchor,
            icon: section.icon,
            blurb: section.blurb,
            topics: section.topics.where((t) => t.matches(_query)).toList(),
          ),
    ];
  }

  int get _resultCount =>
      _visible.fold<int>(0, (sum, s) => sum + s.topics.length);

  void _syncCurrent() {
    if (!mounted || _isNavigating) return;
    // Only the list beside the page shows where you are.
    if (MediaQuery.sizeOf(context).width < _railBreakpoint) return;
    String? top;
    double best = double.infinity;
    for (final entry in _keys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final y = box.localToGlobal(Offset.zero).dy;
      if (y < 160 && y > -box.size.height) {
        final distance = (y - 160).abs();
        if (distance < best) {
          best = distance;
          top = entry.key;
        }
      }
    }
    if (top != null) _current.value = top;
  }

  /// Scrolls to a topic, or to the title of its [section].
  Future<void> _jumpTo(String anchor, {GuideSection? section}) async {
    // Near the end there is nothing to scroll into until the rest is in place.
    await _topicsShown;
    if (!mounted) return;
    final target =
        (section == null ? _keys[anchor] : _sectionKeys[section.anchor])
            ?.currentContext;
    if (target == null || !target.mounted) return;

    final sequence = ++_navigationSequence;
    _isNavigating = true;
    _current.value = anchor;
    try {
      await Scrollable.ensureVisible(
        target,
        duration: AppDesign.motionStandard,
        curve: AppDesign.curveStandard,
        alignment: 0.02,
      );
    } finally {
      if (mounted && sequence == _navigationSequence) {
        _current.value = anchor;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && sequence == _navigationSequence) {
            _isNavigating = false;
          }
        });
      }
    }
  }

  Future<void> _copyLink(GuideTopic topic) async {
    final path = AppRoutes.pathForTool(AppTool.guide) ?? '/guide';
    await ToastService.copy(
      '${AppRoutes.origin}$path#${topic.anchor}',
      'Link to "${topic.title}" copied',
    );
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    final wide = MediaQuery.sizeOf(context).width >= _railBreakpoint;
    final workspace = WorkspaceNavigationScope.maybeOf(context);
    final hideAppBar = widget.embedded && workspace?.mobile != true;

    return Scaffold(
      appBar:
          hideAppBar
              ? null
              : AppDesign.appBar(
                context,
                titleWidget: AppDesign.iconTitle(
                  context,
                  icon: Icons.auto_stories_outlined,
                  title: widget.title,
                  subtitle: widget.subtitle,
                ),
                centerTitle: false,
              ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1140),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (wide) _rail(context),
              Expanded(
                child:
                    wide
                        ? Column(
                          children: [
                            _controls(context, true),
                            Expanded(child: _guideContent(visible)),
                          ],
                        )
                        : SingleChildScrollView(
                          controller: _scroll,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _controls(context, false),
                              if (visible.isEmpty)
                                SizedBox(
                                  height:
                                      MediaQuery.sizeOf(context).height * 0.45,
                                  child: _noResults(context),
                                )
                              else ...[
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: AppDesign.spacingMd,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final section in visible)
                                        _sectionBlock(context, section),
                                      _footer(context),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: AppDesign.spacingXxl),
                              ],
                            ],
                          ),
                        ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _guideContent(List<GuideSection> visible) {
    if (visible.isEmpty) return _noResults(context);
    return SingleChildScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        0,
        AppDesign.spacingMd,
        AppDesign.spacingXxl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final section in visible) _sectionBlock(context, section),
          _footer(context),
        ],
      ),
    );
  }

  Widget _rail(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 232,
      margin: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingMd,
        0,
        AppDesign.spacingMd,
      ),
      decoration: AppDesign.cardDecoration(context),
      child: ListView(
        padding: const EdgeInsets.all(AppDesign.spacingSm),
        children: [
          for (final (i, section) in _visible.indexed) ...[
            Padding(
              padding: EdgeInsets.fromLTRB(10, i == 0 ? 8 : 24, 8, 8),
              child: Row(
                children: [
                  Icon(section.icon, size: 18, color: scheme.primary),
                  const SizedBox(width: AppDesign.spacingSm),
                  Expanded(
                    child: Text(
                      section.title,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final topic in section.topics) _railItem(context, topic),
          ],
        ],
      ),
    );
  }

  Widget _railItem(BuildContext context, GuideTopic topic) {
    return ValueListenableBuilder<String?>(
      valueListenable: _current,
      builder:
          (context, current, _) =>
              _railTile(context, topic, current == topic.anchor),
    );
  }

  Widget _railTile(BuildContext context, GuideTopic topic, bool selected) {
    final scheme = Theme.of(context).colorScheme;
    final radius = AppDesign.innerBorderRadius(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: AppTappable(
        borderRadius: radius,
        onTap: () => _jumpTo(topic.anchor),
        child: Container(
          key: ValueKey('guide-rail-${topic.anchor}'),
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 7),
          decoration: BoxDecoration(
            color: selected ? scheme.primary : Colors.transparent,
            borderRadius: radius,
          ),
          child: Text(
            topic.title,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              color:
                  selected
                      ? scheme.onPrimary
                      : scheme.onSurface.withValues(alpha: 0.75),
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(BuildContext context, bool wide) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingMd,
        AppDesign.spacingMd,
        AppDesign.spacingSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            controller: _search,
            hint: 'Search: clash, share code, minors, exam seat…',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          if (!wide && _visible.isNotEmpty) ...[
            const SizedBox(height: AppDesign.spacingSm),
            SizedBox(
              height: 38,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final section in _visible)
                    Padding(
                      padding: const EdgeInsets.only(
                        right: AppDesign.spacingSm,
                      ),
                      child: ActionChip(
                        avatar: Icon(section.icon, size: 15),
                        label: Text(section.title),
                        onPressed:
                            () => _jumpTo(
                              section.topics.first.anchor,
                              section: section,
                            ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (_query.isNotEmpty) ...[
            const SizedBox(height: AppDesign.spacingSm),
            Text(
              '$_resultCount ${_resultCount == 1 ? 'topic' : 'topics'} for "$_query"',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sectionBlock(BuildContext context, GuideSection section) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          key: _sectionKeys[section.anchor],
          padding: const EdgeInsets.fromLTRB(
            AppDesign.spacingXs,
            AppDesign.spacingXl,
            0,
            AppDesign.spacingXs,
          ),
          child: Row(
            children: [
              Icon(section.icon, size: 20, color: scheme.primary),
              const SizedBox(width: AppDesign.spacingSm),
              Expanded(
                child: Text(
                  section.title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(
            left: AppDesign.spacingXs,
            bottom: AppDesign.spacingSm,
          ),
          child: Text(
            section.blurb,
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: AppDesign.muted(context),
            ),
          ),
        ),
        for (final topic in section.topics) _topicCard(context, topic),
      ],
    );
  }

  Widget _topicCard(BuildContext context, GuideTopic topic) {
    return Padding(
      key: _keys[topic.anchor],
      padding: const EdgeInsets.only(bottom: AppDesign.spacingMd),
      child: ValueListenableBuilder(
        valueListenable: _topicReady[topic.anchor]!,
        builder:
            (context, ready, _) =>
                ready
                    // Drawn once, then only moved as the page scrolls.
                    ? RepaintBoundary(child: _topicContent(context, topic))
                    : const SizedBox.shrink(),
      ),
    );
  }

  Widget _topicContent(BuildContext context, GuideTopic topic) {
    final phoneEditor =
        topic.anchor == 'the-editor' &&
        _query.isEmpty &&
        MediaQuery.sizeOf(context).width < 600;
    final reference = <Widget>[
      for (final (i, step) in topic.steps.indexed) _step(context, i + 1, step),
      if (topic.pageInfo != null) _features(context, topic.pageInfo!),
    ];
    final scheme = Theme.of(context).colorScheme;
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.10),
                  borderRadius: AppDesign.innerBorderRadius(context),
                ),
                child: Icon(topic.icon, size: 17, color: scheme.primary),
              ),
              const SizedBox(width: AppDesign.spacingSm + 2),
              Expanded(
                child: Text(
                  topic.title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (widget.linkable)
                IconButton(
                  icon: const Icon(Icons.link, size: 17),
                  tooltip: 'Copy link to this section',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _copyLink(topic),
                ),
            ],
          ),
          const SizedBox(height: AppDesign.spacingSm + 2),
          if (phoneEditor) ...[
            _step(
              context,
              1,
              'Open courses from the bottom bar. Search Catalog and add a course to My Plan.',
            ),
            _step(
              context,
              2,
              'Tap a free hour to find sections that fit, or press a class to see alternatives.',
            ),
            _step(
              context,
              3,
              'Save the week from the bottom bar. Use Register when you’re ready to track sections.',
            ),
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 10),
              title: const Text('All controls and keyboard shortcuts'),
              children: [
                Text(topic.lead),
                const SizedBox(height: 12),
                ...reference,
              ],
            ),
          ] else ...[
            Text(
              topic.lead,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.55,
                color: scheme.onSurface.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: AppDesign.spacingMd),
            ...reference,
          ],
          for (final visual in topic.visuals) GuideVisualFrame(visual: visual),
        ],
      ),
    );
  }

  Widget _step(BuildContext context, int number, String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: AppDesign.borderRadiusXs,
            ),
            child: Text(
              '$number',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm + 2),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                height: 1.45,
                color: scheme.onSurface.withValues(alpha: 0.8),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _features(BuildContext context, PageInfo info) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingMd),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppDesign.spacingMd,
          vertical: AppDesign.spacingSm,
        ),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.35),
          borderRadius: AppDesign.cardBorderRadius(context),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, feature) in info.features.indexed) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: scheme.outlineVariant.withValues(alpha: 0.3),
                ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: AppDesign.spacingSm,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      feature.icon,
                      size: 15,
                      color: scheme.primary.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: AppDesign.spacingSm + 2),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${feature.label}  ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            TextSpan(
                              text: feature.description,
                              style: TextStyle(
                                color: scheme.onSurface.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                        style: TextStyle(
                          fontSize: 12.5,
                          height: 1.4,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _noResults(BuildContext context) {
    return EmptyStateWidget(
      icon: Icons.search_off,
      title: 'Nothing matches "$_query"',
      subtitle:
          widget.sections == null
              ? 'Try a different word: "clash", "share", "minor", "seat".'
              : 'Try a different word.',
      actionLabel: 'Clear search',
      actionIcon: Icons.close,
      onAction:
          () => setState(() {
            _search.clear();
            _query = '';
          }),
    );
  }

  Widget _footer(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingLg),
      child: Text(
        'Is something here wrong or missing? Tell us in Report a Problem.',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: AppDesign.muted(context),
          height: 1.5,
        ),
      ),
    );
  }
}

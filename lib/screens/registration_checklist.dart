part of 'registration_screen.dart';

extension _RegistrationChecklist on _RegistrationState {
  Widget _refreshMenu() => PopupMenuButton<String>(
    tooltip: 'Shared availability and refresh',
    onSelected: (v) {
      if (v == 'refresh') {
        if (_availability.canRefresh) _availability.refresh();
      } else {
        _availability.setAutomatic(!_availability.automatic);
      }
    },
    itemBuilder:
        (_) => [
          PopupMenuItem(enabled: false, child: Text(_availability.message)),
          PopupMenuItem(
            value: 'refresh',
            enabled: _availability.canRefresh,
            child: const Text('Refresh now'),
          ),
          CheckedPopupMenuItem(
            value: 'auto',
            checked: _availability.automatic,
            child: const Text('Refresh every 15 minutes'),
          ),
        ],
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            _availability.automatic
                ? Icons.sync_rounded
                : Icons.sync_disabled_rounded,
            size: 17,
          ),
          const SizedBox(width: 4),
          Text(
            _availability.loading
                ? 'Checking…'
                : _availability.automatic
                ? 'Auto · 15 min'
                : 'Manual',
            style: Theme.of(context).textTheme.labelMedium,
          ),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
    ),
  );

  Widget _courseGroup(List<SelectedSection> items, Color accent) {
    final code = items.first.courseCode;
    final course =
        tt.availableCourses.where((c) => c.courseCode == code).firstOrNull;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final remaining =
        items
            .where((s) => !session.registered.contains(Registration.id(s)))
            .toList();
    final shown = _pendingOnly ? remaining : items;
    final count = items.length - remaining.length;
    final complete = remaining.isEmpty;
    final codes = items.map((s) => session.comCode(s, course)).toSet();
    final commonCode = codes.length == 1 ? codes.first : null;
    final backups = session.courseBackups[code] ?? const <String>[];
    final scaled = MediaQuery.textScalerOf(context).scale(1);
    final title = course?.courseTitle ?? '';
    return Material(
      key: ValueKey('registration-course-$code'),
      color: AppDesign.cardColor(context),
      borderRadius: AppDesign.cardBorderRadius(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ColoredBox(
            color: accent.withAlpha(23),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              child: LayoutBuilder(
                builder: (_, constraints) {
                  final stack = constraints.maxWidth < 485 * scaled;
                  // Reserve the same title lines before course data arrives.
                  // A late title must never move the next section under a tap.
                  final titleStyle = theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  );
                  final name = Stack(
                    children: [
                      if (stack)
                        ExcludeSemantics(child: Text('\n', style: titleStyle)),
                      Tooltip(
                        message: title,
                        excludeFromSemantics: true,
                        child: Text(
                          title,
                          maxLines: stack ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: titleStyle,
                        ),
                      ),
                    ],
                  );
                  return Row(
                    children: [
                      Container(
                        width: 4,
                        height: stack ? 34 : 21,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: AppDesign.pillBorderRadius,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  flex: stack ? 1 : 0,
                                  child: Semantics(
                                    header: true,
                                    child: Text(
                                      code,
                                      style: theme.textTheme.titleMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                ),
                                if (!stack) ...[
                                  const SizedBox(width: 12),
                                  Expanded(child: name),
                                ],
                              ],
                            ),
                            if (stack) name,
                          ],
                        ),
                      ),
                      if (commonCode != null &&
                          constraints.maxWidth >= 300 * scaled)
                        _copyCom(commonCode),
                      const SizedBox(width: 10),
                      if (complete)
                        Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: AppDesign.success(context),
                        )
                      else
                        Text(
                          '$count/${items.length}',
                          semanticsLabel: '$count of ${items.length} on ERP',
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          if (backups.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
              child: Text(
                'Backups · ${backups.map((code) => code.replaceAll(' ', '\u00a0')).join(' → ')}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          for (final (index, item) in shown.indexed) ...[
            if (index != 0)
              Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: scheme.outlineVariant.withAlpha(120),
              ),
            ColoredBox(
              key: _rows.putIfAbsent(Registration.id(item), () => GlobalKey()),
              color:
                  _cursor == Registration.id(item)
                      ? scheme.primary.withAlpha(36)
                      : Colors.transparent,
              child: _section(item, course, commonCode),
            ),
          ],
        ],
      ),
    );
  }

  Widget _copyCom(int code) => Tooltip(
    message: 'Copy COM $code',
    child: InkWell(
      onTap: () => ToastService.copy('$code', 'Copied COM $code'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('COM $code', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 5),
            const Icon(Icons.copy_rounded, size: 14),
          ],
        ),
      ),
    ),
  );

  Widget _section(SelectedSection item, Course? course, int? commonCode) {
    final id = Registration.id(item);
    final locked = session.registered.contains(id);
    final full = session.closed.contains(id);
    final practice = session.simulate.contains(id);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final code = session.comCode(item, course);
    final time = TimeSlotInfo.compactSchedule(
      item.section.schedule,
      longDays: MediaQuery.sizeOf(context).width >= 500,
    ).replaceAll(' AM', '\u00a0AM').replaceAll(' PM', '\u00a0PM');
    final kind =
        item.sectionId == Section.unlistedId
            ? 'Unlisted'
            : switch (item.section.type) {
              SectionType.L => 'Lecture',
              SectionType.T => 'Tutorial',
              SectionType.P => 'Lab',
            };
    final chain = session.chain(item);
    final secondary = theme.textTheme.bodySmall?.copyWith(
      color: scheme.onSurfaceVariant,
    );
    final status =
        locked
            ? 'Tabulr won’t move this'
            : full
            ? 'Marked full'
            : practice
            ? 'Rehearsal'
            : flexibility[id] ??
                (_noCourses
                    ? 'Loading sections…'
                    : working
                    ? 'Checking backups…'
                    : null);
    final statusColor =
        locked
            ? AppDesign.success(context)
            : full
            ? scheme.error
            : practice
            ? scheme.primary
            : scheme.onSurfaceVariant;

    final copyButton = IconButton(
      visualDensity: VisualDensity.compact,
      icon: const Icon(Icons.copy_rounded, size: 18),
      tooltip: 'Copy $id',
      onPressed: () => copy(line(item)),
    );
    // Off until the course list is here, but in its place: nothing moves then.
    final rank = IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: 'Rank backups for $id',
      onPressed: course == null ? null : () => _backups(item),
      icon: const Icon(Icons.low_priority_rounded, size: 20),
    );
    final statusLine = Visibility.maintain(
      visible: status != null && status != 'No backup found',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            locked
                ? Icons.lock_outline_rounded
                : full
                ? Icons.block
                : practice
                ? Icons.science_outlined
                : Icons.alt_route_rounded,
            size: 14,
            color: statusColor,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              status ?? '',
              style: secondary?.copyWith(color: statusColor),
            ),
          ),
        ],
      ),
    );
    return LayoutBuilder(
      key: ValueKey(id),
      builder: (_, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final inline =
            constraints.maxWidth >= (_availability.enabled ? 705 : 615) * scale;
        final compact = constraints.maxWidth < 420 * scale;
        final number = Text(
          item.sectionId,
          semanticsLabel: '$id ${course?.courseTitle ?? ""} $kind',
          style: theme.textTheme.titleMedium?.copyWith(
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        );
        final identity = SizedBox(
          width: 72 * scale,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [number, Text(kind, style: secondary)],
          ),
        );
        final info = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (time.isNotEmpty)
              Text(
                time,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            if (_availability.enabled)
              Text(
                switch (_labels[id]) {
                  null => _availability.loading ? 'Checking…' : 'Unverified',
                  final label when label.startsWith('Out of date') => label,
                  final label => 'Reported $label',
                },
                style: theme.textTheme.labelLarge?.copyWith(
                  color: switch (_labels[id]?.split(' · ').first) {
                    'Open' => AppDesign.success(context),
                    'Closed' => scheme.error,
                    'Wait List' || 'Out of date' => AppDesign.warning(context),
                    _ => scheme.onSurfaceVariant,
                  },
                ),
              ),
            if (item.section.instructor.isNotEmpty)
              Text(
                item.section.instructor,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            if (code != null &&
                (commonCode == null || constraints.maxWidth - 28 < 300 * scale))
              _copyCom(code),
            if (chain.isNotEmpty)
              Text(
                'Backups · ${chain.map((s) => session.closed.contains("${item.courseCode} $s") ? "$s (full)" : s).join(" → ")}',
                style: secondary,
              ),
            statusLine,
          ],
        );
        final marks = Wrap(
          spacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _mark(
              'Got it on ERP',
              locked,
              AppDesign.success(context),
              locked
                  ? Icons.check_box_rounded
                  : Icons.check_box_outline_blank_rounded,
              () => update(id, locked ? 'open' : 'registered'),
            ),
            if (!locked)
              _mark(
                _availability.enabled && !full ? 'Mark full' : 'Full',
                full,
                scheme.error,
                Icons.block,
                () => update(id, full ? 'open' : 'full'),
              ),
            if (!locked && !full)
              TextButton(
                onPressed:
                    status == 'No backup found'
                        ? () => _backups(item)
                        : () => update(id, 'test'),
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  backgroundColor:
                      practice ? scheme.primary.withAlpha(24) : null,
                ),
                child: Text(
                  status == 'No backup found' ? 'Find backup' : 'What if full?',
                ),
              ),
          ],
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (!compact) identity,
                  Expanded(
                    child:
                        compact
                            ? Wrap(
                              spacing: 8,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                number,
                                // Its course is often scrolled away by now.
                                Text('$kind · ${item.courseCode}', style: secondary),
                              ],
                            )
                            : info,
                  ),
                  if (inline) ...[
                    const SizedBox(width: 6),
                    SizedBox(
                      width: (_availability.enabled ? 380 : 300) * scale,
                      child: marks,
                    ),
                  ],
                  rank,
                  copyButton,
                ],
              ),
              if (compact) info,
              if (!inline) ...[const SizedBox(height: 4), marks],
            ],
          ),
        );
      },
    );
  }

  Widget _mark(
    String label,
    bool active,
    Color color,
    IconData icon,
    VoidCallback tap,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: active,
      child: OutlinedButton.icon(
        onPressed: tap,
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          minimumSize: const Size(0, 36),
          foregroundColor: active ? color : scheme.onSurface,
          backgroundColor: active ? color.withAlpha(22) : null,
          side: BorderSide(
            color: active ? color : scheme.outline.withAlpha(94),
          ),
        ),
        icon:
            _availability.enabled &&
                    MediaQuery.sizeOf(context).width < 500 &&
                    !active
                ? null
                : Icon(icon, size: 16),
        label: Text(label),
      ),
    );
  }
}

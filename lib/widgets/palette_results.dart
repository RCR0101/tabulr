part of 'command_palette.dart';

extension _PaletteResults on _CommandPaletteState {
  Widget _buildResults(ColorScheme scheme) {
    if (_filtered.isEmpty) {
      final index = switch (_controller.text.trim().toLowerCase()) {
        final q when q.startsWith('minor ') => 'minors',
        final q when RegExp(r'^(prof|faculty|chamber) ').hasMatch(q) =>
          'faculty',
        _ when _effectiveScope == PaletteScope.plansAndCourses =>
          _loading.firstOrNull ?? _failed.firstOrNull ?? 'courses',
        _ when _loading.contains('faculty') => 'faculty',
        _ => 'courses',
      };
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.search_off_rounded,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                _loading.contains(index)
                    ? 'Searching $index…'
                    : 'Nothing matches "${_controller.text}"',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
              ),
              if (_failed.contains(index))
                TextButton(
                  onPressed: () => _retryIndex(index),
                  child: Text('Retry loading $index'),
                ),
              const SizedBox(height: 4),
              Text(
                'Try a course code, a plan name or a page.',
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
              TextButton.icon(
                icon: const Icon(Icons.lightbulb_outline_rounded, size: 18),
                label: const Text('Try search examples'),
                onPressed: () => _tryQuery('examples'),
              ),
            ],
          ),
        ),
      );
    }

    final entries = _filtered;
    final categoryCounts = <CommandCategory, int>{};
    for (final e in entries) {
      categoryCounts[_group(e)] = (categoryCounts[_group(e)] ?? 0) + 1;
    }
    final extents = List<double>.generate(entries.length, _rowExtent);
    var totalExtent = _CommandPaletteState._listPadding * 2;
    for (final h in extents) {
      totalExtent += h;
    }
    return SizedBox(
      height: totalExtent,
      child: Scrollbar(
        controller: _scrollController,
        child: ListView.custom(
          controller: _scrollController,
          padding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: _CommandPaletteState._listPadding,
          ),
          itemExtentBuilder:
              (index, _) => index < extents.length ? extents[index] : null,
          childrenDelegate: _PaletteRows(
            childCount: entries.length,
            totalExtent: totalExtent,
            (context, index) {
              final entry = entries[index];
              final headerExtent = _headerExtent(index);
              final group = _group(entry);

              return Column(
                key: ValueKey(
                  'palette-row-${entry.category.name}-${entry.label}-$index',
                ),
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (headerExtent > 0)
                    Container(
                      height: headerExtent,
                      alignment: Alignment.bottomLeft,
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                      child: Row(
                        children: [
                          Icon(
                            group.icon,
                            size: 13,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              '${group.label.toUpperCase()} · ${categoryCounts[group] ?? 0}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppDesign.tabular(
                                Theme.of(
                                      context,
                                    ).textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 1.05,
                                    ) ??
                                    const TextStyle(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: ValueListenableBuilder<int>(
                      valueListenable: _selectedIndexNotifier,
                      builder: (context, selectedIdx, _) {
                        final isSelected = index == selectedIdx;
                        return Semantics(
                          selected: isSelected,
                          button: true,
                          // Only a pointer that moves selects, and never mid-scroll.
                          child: MouseRegion(
                            onHover: (_) {
                              if (_scrollController.hasClients &&
                                  _scrollController
                                      .position
                                      .isScrollingNotifier
                                      .value) {
                                return;
                              }
                              if (_selectedIndex != index) {
                                _selectionMoved = true;
                                _selectedIndex = index;
                              }
                            },
                            child: InkWell(
                              onTap: () {
                                _selectedIndex = index;
                                _selectCurrent();
                              },
                              hoverColor: Colors.transparent,
                              borderRadius: AppDesign.cardBorderRadius(context),
                              child: Container(
                                margin: const EdgeInsets.symmetric(vertical: 2),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 9,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      isSelected
                                          ? scheme.primary.withValues(
                                            alpha: 0.095,
                                          )
                                          : Colors.transparent,
                                  borderRadius: AppDesign.cardBorderRadius(
                                    context,
                                  ),
                                  border: Border.all(
                                    color:
                                        isSelected
                                            ? scheme.primary.withValues(
                                              alpha: 0.16,
                                            )
                                            : Colors.transparent,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color:
                                            isSelected
                                                ? scheme.primary
                                                : scheme
                                                    .surfaceContainerHighest,
                                        borderRadius:
                                            AppDesign.cardBorderRadius(context),
                                      ),
                                      child: Icon(
                                        entry.icon,
                                        size: 18,
                                        color:
                                            isSelected
                                                ? scheme.onPrimary
                                                : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            entry.label,
                                            maxLines: _wrapPreview(entry) ? 2 : 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleSmall?.copyWith(
                                              fontFamily: 'SpaceGrotesk',
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (entry.subtitle != null) ...[
                                            const SizedBox(height: 1),
                                            Text(
                                              entry.subtitle!,
                                              maxLines:
                                                  _wrapNavigation(entry) || _wrapPreview(entry)
                                                      ? 2
                                                      : 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodySmall?.copyWith(
                                                color: scheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (CommandPaletteActions.canPin(entry))
                                      IconButton(
                                        tooltip:
                                            CommandPaletteActions._pins
                                                    .contains(entry.identity)
                                                ? 'Unpin ${entry.label}'
                                                : 'Pin ${entry.label}',
                                        iconSize: 17,
                                        icon: Icon(
                                          CommandPaletteActions._pins.contains(
                                                entry.identity,
                                              )
                                              ? Icons.push_pin
                                              : Icons.push_pin_outlined,
                                        ),
                                        onPressed: () async {
                                          await CommandPaletteActions.pin(
                                            entry.identity,
                                          );
                                          if (!mounted) return;
                                          _allEntries = _buildEntries();
                                          _applyFilter(_controller.text);
                                          _focusNode.requestFocus();
                                        },
                                      ),
                                    if (entry.preview case final sections?
                                        when sections.isNotEmpty &&
                                            MediaQuery.sizeOf(context).width >=
                                                MediaQuery.textScalerOf(
                                                  context,
                                                ).scale(340)) ...[
                                      const SizedBox(width: 8),
                                      WeekPrint(
                                        sections: sections,
                                        tile: const Size(7, 3),
                                      ),
                                    ] else if (MediaQuery.sizeOf(
                                          context,
                                        ).width >=
                                        600) ...[
                                      if (entry.shortcut != null)
                                        _keycap(scheme, entry.shortcut!),
                                      const SizedBox(width: 10),
                                      Icon(
                                        Icons.keyboard_return_rounded,
                                        size: 16,
                                        color:
                                            isSelected
                                                ? scheme.primary
                                                : Colors.transparent,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

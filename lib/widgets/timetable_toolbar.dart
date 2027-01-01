part of 'timetable_widget.dart';

/// What the week's toolbar does, beside how it is shown.
extension _ToolbarActions on _TimetableWidgetState {
  Widget _buildOverflowMenu() {
    if (widget.isForExport) return const SizedBox.shrink();
    final hasAutoLoad = widget.onAutoLoadCDCs != null;
    final hasStats =
        widget.onShowStats != null && widget.timetableSlots.isNotEmpty;
    if (!hasAutoLoad && !hasStats) {
      return const SizedBox.shrink();
    }
    return PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      icon: const Icon(Icons.more_horiz_rounded),
      tooltip: 'Timetable actions',
      onSelected: (value) {
        switch (value) {
          case 'auto_load':
            ResponsiveService.triggerLightFeedback(context);
            widget.onAutoLoadCDCs?.call();
            break;
          case 'stats':
            widget.onShowStats?.call();
            break;
          case 'clear':
            widget.onClear?.call();
        }
      },
      itemBuilder:
          (context) => [
            if (hasAutoLoad)
              const PopupMenuItem(
                value: 'auto_load',
                child: ListTile(
                  leading: Icon(Icons.school_outlined),
                  title: Text('Add compulsory courses'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            if (hasStats)
              const PopupMenuItem(
                value: 'stats',
                child: ListTile(
                  leading: Icon(Icons.insights_outlined),
                  title: Text('Timetable stats'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            if (_canClear)
              const PopupMenuItem(
                value: 'clear',
                child: ListTile(
                  leading: Icon(Icons.clear_all_rounded),
                  title: Text('Clear timetable'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
          ],
    );
  }

  bool get _canClear => widget.onClear != null && widget.timetableSlots.isNotEmpty;

  /// In words, beside the controls: as icons at the far end they were missed.
  List<Widget> _buildDirectActions() {
    final scheme = Theme.of(context).colorScheme;
    final style = OutlinedButton.styleFrom(
      minimumSize: Size(0, ResponsiveService.getTouchTargetSize(context)),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(color: scheme.outline.withValues(alpha: 0.3)),
      textStyle: Theme.of(context).textTheme.labelLarge,
    );
    final stats = widget.onShowStats != null && widget.timetableSlots.isNotEmpty;
    return [
      if (widget.onAutoLoadCDCs != null || stats)
        SizedBox(
          height: 26,
          child: VerticalDivider(
            width: 1,
            color: scheme.outline.withValues(alpha: 0.3),
          ),
        ),
      if (widget.onAutoLoadCDCs != null)
        OutlinedButton.icon(
          onPressed: () {
            ResponsiveService.triggerLightFeedback(context);
            widget.onAutoLoadCDCs!();
          },
          style: style,
          icon: const Icon(Icons.school_outlined, size: 18),
          label: const Text('Add compulsory courses'),
        ),
      if (stats)
        OutlinedButton.icon(
          onPressed: widget.onShowStats,
          style: style,
          icon: const Icon(Icons.insights_outlined, size: 18),
          label: const Text('Stats'),
        ),
      if (_canClear)
        OutlinedButton.icon(
          onPressed: widget.onClear,
          style: style.copyWith(
            foregroundColor: WidgetStatePropertyAll(scheme.error),
          ),
          icon: const Icon(Icons.clear_all_rounded, size: 18),
          label: const Text('Clear'),
        ),
    ];
  }
}

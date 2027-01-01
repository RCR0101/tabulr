part of 'command_palette.dart';

typedef RepairTarget = ({String code, String id});

class CommandPaletteEntry {
  final String? id;
  String get identity => id ?? '${category.name}/$label';
  final String label;
  final double? score;
  final List<SelectedSection>? preview;
  final String? subtitle;
  final IconData icon;
  final CommandCategory category;
  final VoidCallback onSelect;
  final String? shortcut;
  final List<String> keywords;

  const CommandPaletteEntry({
    this.id,
    this.score,
    this.preview,
    required this.label,
    this.subtitle,
    required this.icon,
    required this.category,
    required this.onSelect,
    this.shortcut,
    this.keywords = const [],
  });
}

enum CommandCategory {
  example('Try a search', Icons.lightbulb_outline_rounded),
  pinned('Pinned', Icons.push_pin),
  recent('Recent', Icons.history),
  viewed('Recently viewed courses', Icons.history_edu_rounded),
  context('This Page', Icons.push_pin_outlined),
  plan('Saved Plans', Icons.view_week_outlined),
  course('Courses', Icons.menu_book_outlined),
  professor('Faculty', Icons.person_search_outlined),
  minor('Minors', Icons.workspace_premium_outlined),
  navigation('Navigate', Icons.navigation),
  action('Actions', Icons.bolt),
  guide('Guide & FAQ', Icons.auto_stories_outlined);

  final String label;
  final IconData icon;
  const CommandCategory(this.label, this.icon);
}

enum PaletteScope {
  all('All', null),
  actions('Actions', '>'),
  guides('Guides', '?'),
  plansAndCourses('Plans & Courses', '@');

  final String label;
  final String? prefix;
  const PaletteScope(this.label, this.prefix);
}

class SavedTimetablePaletteItem {
  final String id;
  final String name;
  final String subtitle;
  final void Function(NavigatorState navigator) onOpen;
  final Timetable? timetable;
  final void Function(NavigatorState, RepairTarget)? onRepair;
  final void Function(NavigatorState, WeekHour)? onFreeHour;

  const SavedTimetablePaletteItem({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.onOpen,
    this.timetable,
    this.onRepair,
    this.onFreeHour,
  });
}

/// Reports the list's real length. Flutter otherwise guesses it from the rows
/// on screen, so the scrollbar changed size as section headers came and went.
class _PaletteRows extends SliverChildBuilderDelegate {
  const _PaletteRows(
    super.builder, {
    required super.childCount,
    required this.totalExtent,
  });

  final double totalExtent;

  @override
  double? estimateMaxScrollOffset(
    int firstIndex,
    int lastIndex,
    double leadingScrollOffset,
    double trailingScrollOffset,
  ) => totalExtent;
}

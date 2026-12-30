import 'package:flutter/material.dart';

import '../models/app_theme.dart';
import '../widgets/app_workspaces.dart';

/// Tells the page below which area of the app it is in, so its header and
/// empty states take that area's colour.
class AreaAccent extends InheritedWidget {
  const AreaAccent({super.key, required this.workspace, required super.child});

  final AppWorkspace? workspace;

  static Color of(BuildContext context) => colorFor(
    context,
    context.dependOnInheritedWidgetOfExactType<AreaAccent>()?.workspace,
  );

  /// Timetables, Help and Admin use the theme's main colour.
  static Color colorFor(BuildContext context, AppWorkspace? workspace) {
    final theme = Theme.of(context);
    final areas = theme.extension<TimetableTheme>()?.areas;
    return switch (workspace) {
          AppWorkspace.degree => areas?.degree,
          AppWorkspace.calendar => areas?.calendar,
          AppWorkspace.papers || AppWorkspace.courses => areas?.explore,
          _ => null,
        } ??
        theme.colorScheme.primary;
  }

  @override
  bool updateShouldNotify(AreaAccent old) => workspace != old.workspace;
}

import 'dart:async' show scheduleMicrotask;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture, kIsWeb;

import '../widgets/app_destinations.dart';
import '../widgets/app_shell.dart';
import '../widgets/app_tools.dart';
import '../widgets/app_workspaces.dart';
import 'area_accent.dart';
import '../screens/guide_screen.dart';
import 'page_transitions.dart';

/// Maps between browser URLs and what the app is showing. Shell tabs are
/// projected from [DrawerScreen]; screens in [AppTools] with a `segment` are
/// named routes. The editor has no URL on purpose, since one could bypass its
/// unsaved-changes guard.
abstract final class AppRoutes {
  /// `tabulr.net/s/<code>` — a shared timetable, or the picks themselves in a
  /// link from the MCP server (TimetableSharingService.sharedFromPicks).
  static const String shareSegment = 's';

  /// Where `/` lands, and where any path this app doesn't recognise lands.
  static const DrawerScreen defaultScreen = DrawerScreen.timetables;

  static const String _fallbackOrigin = 'https://tabulr.net';

  /// The app's one Navigator, so URL changes arriving from the browser can pop
  /// and push without a [BuildContext].
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  /// Tracks the topmost route's name, which is the only way to tell "the
  /// profile page is open" from "the editor is open" when reconciling a URL.
  static final AppRouteHistory history = AppRouteHistory();

  /// Set when the app was opened on a `/s/<code>` link, cleared by whoever acts
  /// on it. Static because the shell is built long after the URL is read.
  static String? pendingAvailability;
  static String? pendingShareCode;

  static String pathFor(DrawerScreen screen) =>
      '/${AppDestinations.of(screen).slug}';

  /// The URL of a pushed screen, e.g. `/electives`. Null for a tool that has no
  /// segment — it is a shell tab, or cannot be rebuilt from a path.
  static String? pathForTool(AppTool tool) => AppTools.of(tool).path;

  /// The pushed screen [uri] names, or null if it names something else or the
  /// current user can't open it.
  static AppToolInfo? pageIn(Uri uri) => uri.pathSegments.length == 1
      ? AppTools.byPath('/${uri.pathSegments.first}')
      : null;

  /// The pushed screen a launch URL names and that isn't open yet, or null.
  /// Public screens are already on the stack; gated ones aren't, as auth hadn't
  /// been restored.
  static String? launchPageToOpen(Uri uri, String? topRouteName) {
    final path = pagePathIn(uri);
    return path == null || path == topRouteName ? null : path;
  }

  static String? pagePathIn(Uri uri) {
    final info = pageIn(uri);
    if (info == null) return null;
    return Uri(
      path: info.path,
      fragment: info.tool == AppTool.guide && uri.fragment.isNotEmpty
          ? uri.fragment
          : null,
    ).toString();
  }

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final uri = Uri.tryParse(settings.name ?? '');
    final info = uri == null ? null : pageIn(uri);
    if (info == null) return null;
    // No selection link: a path cannot carry one, so these always open in their
    // standalone mode.
    return FadeSlidePageRoute<void>(
      page: AreaAccent(
        workspace: AppWorkspaces.forTool(info.tool)?.workspace,
        child: info.tool == AppTool.guide
            ? GuideScreen(
                initialAnchor: uri!.fragment.isEmpty ? null : uri.fragment,
              )
            : info.build(null),
      ),
      settings: settings,
    );
  }

  static String get origin => kIsWeb ? Uri.base.origin : _fallbackOrigin;

  /// Absolute, because this is meant to be pasted into a chat.
  static String shareUrl(String code) => '$origin/$shareSegment/$code';

  /// The screen [uri] names, or null if there is none or the user can't reach
  /// it.
  static DrawerScreen? screenIn(Uri uri) {
    final screen = screenNamedIn(uri);
    if (screen == null) return null;
    return AppDestinations.of(screen).isVisible ? screen : null;
  }

  /// The screen [uri] names by slug, whether or not this user can open it.
  ///
  /// One segment, except `/acad-drives/<code>`, which names a course too.
  static DrawerScreen? screenNamedIn(Uri uri) {
    final segments = uri.pathSegments;
    if (acadDrivesCourseIn(uri) != null) return DrawerScreen.acadDrives;
    if (segments.length != 1) return null;
    for (final destination in AppDestinations.all) {
      if (destination.slug == segments.first) return destination.screen;
    }
    return null;
  }

  /// The course in `/acad-drives/<code>` (`/acad-drives/CS%20F111`), or null.
  static String? acadDrivesCourseIn(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.length != 2 ||
        segments.first != AppDestinations.of(DrawerScreen.acadDrives).slug) {
      return null;
    }
    final code = segments[1].trim();
    return code.isEmpty ? null : code;
  }

  /// The share code in [uri] (`/s/<code>`), or null.
  static String? shareCodeIn(Uri uri) {
    final segments = uri.pathSegments;
    if (segments.length != 2 || segments.first != shareSegment) return null;
    final code = segments[1].trim();
    return code.isEmpty ? null : code;
  }

  /// The share code in whatever a user pasted, a full link or a bare code, or
  /// null.
  static String? shareCodeInText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri != null && uri.pathSegments.length > 1) return shareCodeIn(uri);
    return trimmed;
  }

  /// What the address bar should say: the pushed screen, else the tab under it.
  /// Before a shell exists it is the live URL, so signing in doesn't lose the
  /// link.
  static Uri get currentUri {
    final page = history.addressablePath;
    if (page != null) return Uri.parse(page);
    final tool = AppShell.currentTool;
    if (tool != null) {
      final path = pathForTool(tool);
      if (path != null) {
        return Uri(
          path: path,
          fragment: tool == AppTool.guide ? AppShell.guideAnchor : null,
        );
      }
    }
    final screen = AppShell.currentScreen;
    if (screen != null) return Uri.parse(pathFor(screen));
    return kIsWeb ? Uri(path: Uri.base.path) : Uri(path: '/');
  }

  /// The one router delegate, built around [home] the first time it is asked
  /// for. `MaterialApp` rebuilds on every theme change; the delegate must not.
  static AppRouterDelegate delegateFor(Widget home) =>
      _delegate ??= AppRouterDelegate(home: home);
  static AppRouterDelegate? _delegate;

  static bool _refreshScheduled = false;

  /// Tells the Router to re-read [currentUri]. In a microtask because callers
  /// run mid-frame, and coalesced because one gesture can move several things.
  static void refresh() {
    if (_refreshScheduled || _delegate == null) return;
    _refreshScheduled = true;
    scheduleMicrotask(() {
      _refreshScheduled = false;
      _delegate?.refresh();
    });
  }

  /// Makes the app match [uri] after a back or forward press. Must not write
  /// the URL back.
  static Future<void> applyUrl(Uri uri) async {
    final navigator = navigatorKey.currentState;
    final page = pageIn(uri);

    if (navigator != null &&
        navigator.canPop() &&
        // Null is the editor or a pop-up. A tab's page path is null too, so
        // comparing the two alone would leave the pop-up open.
        (history.topRouteName == null ||
            history.topRouteName != pagePathIn(uri))) {
      // A pushed screen is open, so Back only closes that and leaves the tab
      // alone.
      if (history.isShowingPage) {
        navigator.pop();
      } else if (!await navigator.maybePop()) {
        // maybePop, so the unsaved-changes prompt can refuse. If it does, put
        // the address bar back.
        refresh();
      }
      return;
    }

    if (page != null) {
      if (AppShell.isMounted &&
          navigator?.canPop() != true &&
          AppShell.openTool(
            page.tool,
            guideAnchor: uri.fragment.isEmpty ? null : uri.fragment,
          )) {
        return;
      }
      final path = pagePathIn(uri);
      if (path != null && history.topRouteName != path) {
        navigator?.pushNamed(path);
      }
      // The URL names a pushed screen, not a tab: leave the shell on whatever
      // it was showing, so closing that screen reveals where the user came from.
      return;
    }

    // An unrecognised path means Back reached `/` or a share link.
    AppShell.goTo(screenIn(uri) ?? defaultScreen);
  }
}

/// Turns route information into a plain [Uri] and back. This app's URLs are
/// paths, so there is nothing else to parse.
class AppRouteInformationParser extends RouteInformationParser<Uri> {
  const AppRouteInformationParser();

  @override
  Future<Uri> parseRouteInformation(RouteInformation routeInformation) =>
      SynchronousFuture<Uri>(routeInformation.uri);

  @override
  RouteInformation restoreRouteInformation(Uri configuration) =>
      RouteInformation(uri: configuration);
}

/// Owns the Navigator and reports where it is to the browser. A plain
/// `MaterialApp(home:)` keeps a single history entry, so Back would leave the
/// site; [Router] is the only way to get several. Screens are still pushed
/// imperatively.
class AppRouterDelegate extends RouterDelegate<Uri>
    with ChangeNotifier, PopNavigatorRouterDelegateMixin<Uri> {
  AppRouterDelegate({required this.home});

  final Widget home;

  @override
  GlobalKey<NavigatorState> get navigatorKey => AppRoutes.navigatorKey;

  @override
  Uri get currentConfiguration => AppRoutes.currentUri;

  void refresh() => notifyListeners();

  @override
  Widget build(BuildContext context) => Navigator(
        key: navigatorKey,
        initialRoute: Navigator.defaultRouteName,
        observers: [AppRoutes.history],
        onGenerateRoute: (settings) =>
            settings.name == Navigator.defaultRouteName
                ? MaterialPageRoute<void>(
                    builder: (_) => home,
                    settings: settings,
                  )
                : AppRoutes.onGenerateRoute(settings),
      );

  @override
  Future<void> setNewRoutePath(Uri configuration) =>
      AppRoutes.applyUrl(configuration);

  @override
  Future<void> setInitialRoutePath(Uri configuration) async {
    // After the frame: the Navigator this wants to push onto is built by the
    // very first call to [build], which has not happened yet.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => AppRoutes.applyUrl(configuration),
    );
  }
}

/// Tracks the Navigator's whole stack: Back concerns the top route, but the
/// address bar needs the top route that has an address, which may be under a
/// dialog.
class AppRouteHistory extends NavigatorObserver {
  final List<Route<dynamic>> _stack = [];

  /// The topmost route's name: a screen's path, `'/'` for the shell, or null
  /// for the editor, dialogs and menus.
  String? get topRouteName => _stack.isEmpty ? null : _stack.last.settings.name;

  /// The path of the nearest route to the top that has one, or null when only
  /// the shell and unaddressable routes are open.
  String? get addressablePath {
    for (final route in _stack.reversed) {
      final name = route.settings.name;
      if (isAddressable(name)) return name;
    }
    return null;
  }

  /// Whether [name] belongs to a route this app gave a URL to, whoever can open
  /// it.
  static bool isAddressable(String? name) =>
      name != null &&
      AppTools.all.any(
        (info) => info.path != null && info.path == Uri.tryParse(name)?.path,
      );

  /// True when the topmost route is one [AppRoutes] put there, and so is safe
  /// to close without asking. Anything else may carry a `PopScope` guard.
  bool get isShowingPage => isAddressable(topRouteName);

  void _changed() => AppRoutes.refresh();

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    _stack.add(route);
    _changed();
  }

  void _drop(Route<dynamic> route) {
    _stack.remove(route);
    _changed();
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _drop(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _drop(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final at = oldRoute == null ? -1 : _stack.indexOf(oldRoute);
    if (at < 0) return;
    if (newRoute == null) {
      _stack.removeAt(at);
    } else {
      _stack[at] = newRoute;
    }
    _changed();
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable_maker/utils/area_accent.dart';
import 'package:timetable_maker/utils/app_routes.dart';
import 'package:timetable_maker/widgets/app_destinations.dart';
import 'package:timetable_maker/widgets/app_tools.dart';
import 'package:timetable_maker/screens/guide_screen.dart';
import 'package:timetable_maker/utils/page_transitions.dart';

void main() {
  test('guide anchors survive route generation and browser history', () {
    final uri = Uri.parse('/guide#degree-audit');
    expect(AppRoutes.pagePathIn(uri), '/guide#degree-audit');
    expect(AppRoutes.launchPageToOpen(uri, '/'), '/guide#degree-audit');
    expect(AppRoutes.launchPageToOpen(uri, '/guide#degree-audit'), isNull);
    expect(AppRouteHistory.isAddressable('/guide#degree-audit'), isTrue);
    expect(AppRouteHistory.isAddressable('http://['), isFalse);
    final route = AppRoutes.onGenerateRoute(
      const RouteSettings(name: '/guide#degree-audit'),
    ) as FadeSlidePageRoute<void>;
    expect(((route.page as AreaAccent).child as GuideScreen).initialAnchor, 'degree-audit');
  });

  group('AppRoutes.screenIn', () {
    test('resolves a public destination by its slug', () {
      expect(
        AppRoutes.screenIn(Uri.parse('https://tabulr.net/timetables')),
        DrawerScreen.timetables,
      );
    });

    test('a guest cannot open a signed-in screen by its slug', () {
      expect(AppRoutes.screenIn(Uri.parse('/exam-seating')), isNull);
      expect(AppRoutes.screenIn(Uri.parse('/minors')), isNull);
    });

    test('ignores a destination the current user cannot reach', () {
      // Without Firebase every signed-in screen is unreachable, as for a guest.
      expect(AppRoutes.screenIn(Uri.parse('/cgpa')), isNull);
      expect(AppRoutes.screenIn(Uri.parse('/admin')), isNull);
    });

    test('ignores the root, unknown slugs and deeper paths', () {
      expect(AppRoutes.screenIn(Uri.parse('/')), isNull);
      expect(AppRoutes.screenIn(Uri.parse('/not-a-screen')), isNull);
      expect(AppRoutes.screenIn(Uri.parse('/minors/cs')), isNull);
    });

    test('/acad-drives/<code> opens Acad Drives on that course', () {
      final uri = Uri.parse('https://tabulr.net/acad-drives/CS%20F111');
      // screenNamedIn: Acad Drives is signed-in only, and a unit test is not.
      expect(AppRoutes.screenNamedIn(uri), DrawerScreen.acadDrives);
      expect(AppRoutes.acadDrivesCourseIn(uri), 'CS F111');
      expect(AppRoutes.acadDrivesCourseIn(Uri.parse('/acad-drives')), isNull);
      expect(AppRoutes.acadDrivesCourseIn(Uri.parse('/acad-drives/')), isNull);
      expect(AppRoutes.acadDrivesCourseIn(Uri.parse('/minors/cs')), isNull);
      expect(AppRoutes.screenNamedIn(Uri.parse('/acad-drives/a/b')), isNull);
    });

    test('round-trips every destination through its own path', () {
      for (final destination in AppDestinations.all) {
        final uri = Uri.parse(AppRoutes.pathFor(destination.screen));
        expect(uri.pathSegments, [destination.slug]);
      }
    });

    test('slugs are unique and URL-safe', () {
      final slugs = AppDestinations.all.map((d) => d.slug).toList();
      expect(slugs.toSet(), hasLength(slugs.length));
      for (final slug in slugs) {
        expect(
          slug,
          matches(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$')),
          reason: slug,
        );
      }
    });
  });

  group('AppRoutes.currentUri', () {
    // What the Router reads to decide what the address bar should say, and
    // whether the move deserves a history entry.
    final history = AppRoutes.history;
    final shell = _FakeRoute(const RouteSettings(name: '/'), isFirst: true);

    setUp(() => history.didPush(shell, null));
    tearDown(() => history.didPop(shell, null));

    Route<dynamic> route(String? name) =>
        _FakeRoute(RouteSettings(name: name), isFirst: false);

    test('names the pushed screen the user is looking at', () {
      final credits = route('/credits');
      history.didPush(credits, shell);
      expect(AppRoutes.currentUri.path, '/credits');
      history.didPop(credits, shell);
    });

    test('a dialog over a screen does not change the URL', () {
      // A menu or dialog has no route name and must not change the address bar.
      final credits = route('/credits');
      final dialog = route(null);
      history.didPush(credits, shell);
      history.didPush(dialog, credits);

      expect(AppRoutes.currentUri.path, '/credits');
      // …while Back still belongs to the dialog, which may refuse to close.
      expect(history.isShowingPage, isFalse);

      history.didPop(dialog, credits);
      history.didPop(credits, shell);
    });

    test('stops naming a screen once it closes', () {
      final credits = route('/credits');
      history.didPush(credits, shell);
      history.didPop(credits, shell);
      // No shell mounted in a unit test, and not web, so this is the root.
      expect(AppRoutes.currentUri.path, '/');
    });

    test('a screen replaced by another names the newcomer', () {
      final credits = route('/credits');
      final profile = route('/profile');
      history.didPush(credits, shell);
      history.didReplace(newRoute: profile, oldRoute: credits);
      expect(AppRoutes.currentUri.path, '/profile');
      history.didRemove(profile, shell);
      expect(AppRoutes.currentUri.path, '/');
    });
  });

  group('AppRoutes pushed-screen routes', () {
    // Without Firebase every signed-in screen is unreachable, as for a guest.
    test('a signed-out visitor cannot reach a signed-in-only screen', () {
      expect(AppTools.of(AppTool.profile).signedInOnly, isTrue);
      expect(AppRoutes.pageIn(Uri.parse('/profile')), isNull);
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: '/profile')),
        isNull,
        reason: 'an ungenerated initial route is what makes Flutter fall back '
            'to the app instead of showing an empty profile form',
      );
      // The tools reached from the timetable list are gated the same way.
      for (final tool in [AppTool.courseCatalog, AppTool.degreeAudit]) {
        expect(AppRoutes.pathForTool(tool), isNotNull, reason: tool.name);
        expect(
          AppRoutes.pageIn(Uri.parse(AppRoutes.pathForTool(tool)!)),
          isNull,
          reason: tool.name,
        );
      }
    });

    test('resolves a public screen by path', () {
      expect(AppRoutes.pageIn(Uri.parse('/credits'))?.tool, AppTool.credits);
      expect(AppRoutes.pageIn(Uri.parse('/credits/extra')), isNull);
      expect(AppRoutes.pageIn(Uri.parse('/')), isNull);
    });

    test('builds the expected absolute paths', () {
      expect(AppRoutes.pathForTool(AppTool.profile), '/profile');
      expect(AppRoutes.pathForTool(AppTool.electives), '/electives');
      expect(AppRoutes.pathForTool(AppTool.courseCatalog), '/catalog');
      expect(AppRoutes.pathForTool(AppTool.courseGuide), '/course-guide');
    });

    test('links to pages that were merged open the page that took over', () {
      for (final old in ['/prerequisites', '/course-history']) {
        expect(
          AppTools.currentPath(old),
          AppRoutes.pathForTool(AppTool.courseCatalog),
        );
      }
    });

    test('a tool that is already a shell tab gets no second URL', () {
      // These are destinations too, and one screen should have one URL.
      for (final tool in [AppTool.minors, AppTool.profChambers]) {
        final info = AppTools.of(tool);
        expect(info.screen, isNotNull, reason: tool.name);
        expect(info.segment, isNull, reason: tool.name);
      }
    });

    test('creates a named route for a reachable screen, and nothing else', () {
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: '/credits')),
        isNotNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: '/missing')),
        isNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: null)),
        isNull,
      );
    });

    test('the generated route keeps its name, so Back can identify it', () {
      // AppRoutes.applyUrl tells a registered screen from the editor by this
      // name alone.
      final route = AppRoutes.onGenerateRoute(
        const RouteSettings(name: '/credits'),
      );
      expect(route!.settings.name, '/credits');
      expect(AppRoutes.history.isShowingPage, isFalse);
    });

    test('segments never collide with a tab slug or each other', () {
      // Both registries share one URL space, so slugs must not collide.
      final slugs = AppDestinations.all.map((d) => d.slug).toSet();
      final segments = [
        for (final info in AppTools.all)
          if (info.segment != null) info.segment!,
      ];
      expect(segments.toSet(), hasLength(segments.length));
      for (final segment in segments) {
        expect(slugs, isNot(contains(segment)), reason: segment);
        expect(segment, isNot(AppRoutes.shareSegment));
        expect(segment, matches(RegExp(r'^[a-z0-9]+(-[a-z0-9]+)*$')));
      }
    });
  });

  group('AppRoutes.launchPageToOpen', () {
    test('opens the screen a launch URL names', () {
      expect(
        AppRoutes.launchPageToOpen(Uri.parse('/credits'), '/'),
        '/credits',
      );
    });

    test('does not re-open one Flutter already stacked', () {
      // Already on the stack, so pushing it again would open it twice.
      expect(
        AppRoutes.launchPageToOpen(Uri.parse('/credits'), '/credits'),
        isNull,
      );
    });

    test('ignores tabs and unknown paths', () {
      expect(AppRoutes.launchPageToOpen(Uri.parse('/timetables'), '/'), isNull);
      expect(AppRoutes.launchPageToOpen(Uri.parse('/nope'), '/'), isNull);
      expect(AppRoutes.launchPageToOpen(Uri.parse('/'), '/'), isNull);
    });

    test('still respects the gate', () {
      // Signed out here, as during MaterialApp's first build — which is the
      // whole reason the shell asks again once auth has resolved.
      expect(
        AppRoutes.launchPageToOpen(Uri.parse('/prerequisites'), '/'),
        isNull,
      );
      expect(AppRoutes.launchPageToOpen(Uri.parse('/profile'), '/'), isNull);
    });
  });

  group('AppRouteHistory', () {
    test('menus and dialogs own no address', () {
      expect(AppRouteHistory.isAddressable(null), isFalse);
      expect(AppRouteHistory.isAddressable('/not-a-screen'), isFalse);
    });

    test('a timetable has an address, but is never closed without asking', () {
      final history = AppRoutes.history;
      final shell = _FakeRoute(const RouteSettings(name: '/'), isFirst: true);
      final course = _FakeRoute(RouteSettings(name: AppRoutes.coursePath('CS F211')), isFirst: false);
      final week = _FakeRoute(RouteSettings(name: AppRoutes.timetablePath('17')), isFirst: false);
      history.didPush(shell, null);
      history.didPush(course, shell);
      expect(history.isShowingPage, isTrue); // nothing on a course page to lose
      history.didPush(week, course);
      expect(AppRoutes.currentUri.path, '/timetables/17');
      expect(history.isShowingPage, isFalse);
      expect(history.hasTimetable, isTrue);
      for (final route in [week, course, shell]) {
        history.didPop(route, null);
      }
      expect(history.hasTimetable, isFalse);
    });

    test('an addressable path stays addressable when its gate closes', () {
      // Asks whether the route had an address, not whether this user may open
      // it.
      expect(AppRouteHistory.isAddressable('/profile'), isTrue);
      expect(AppRoutes.pageIn(Uri.parse('/profile')), isNull);
    });
  });

  group('timetable and course addresses', () {
    test('read back what they were made from', () {
      for (final id in ['1798510959423', 't1', 'a b/c']) {
        expect(AppRoutes.timetableIn(Uri.parse(AppRoutes.timetablePath(id))), (id: id, register: false));
        expect(AppRoutes.timetableIn(Uri.parse(AppRoutes.registrationPath(id))), (id: id, register: true));
      }
      for (final code in ['CS F211', 'BITS F421T', 'ME U103']) {
        expect(AppRoutes.courseIn(Uri.parse(AppRoutes.coursePath(code))), code);
      }
      expect(AppRoutes.courseIn(Uri.parse('/course/cs_f211')), 'CS F211');
    });

    test('are not mistaken for anything else', () {
      for (final path in ['/timetables', '/timetables/', '/timetables/1/other', '/course', '/courses/CS_F211', '/s/abc', '/']) {
        final uri = Uri.parse(path);
        expect(AppRoutes.timetableIn(uri), isNull, reason: path);
        expect(AppRoutes.courseIn(uri), isNull, reason: path);
      }
      // Tabs keep their own address.
      expect(AppRoutes.screenIn(Uri.parse('/timetables')), DrawerScreen.timetables);
      expect(AppRoutes.screenIn(Uri.parse('/timetables/17')), isNull);
    });

    test('wait for the app: before sign-in there is nothing to open them on', () {
      expect(AppRoutes.launchPageToOpen(Uri.parse('/timetables/17'), '/'), isNull);
      expect(AppRoutes.launchPageToOpen(Uri.parse('/course/CS_F211'), '/'), isNull);
    });
  });

  testWidgets('Back asks before closing a timetable with unsaved changes', (tester) async {
    await tester.pumpWidget(MaterialApp.router(
      routeInformationParser: const AppRouteInformationParser(),
      routerDelegate: AppRouterDelegate(home: const Scaffold(body: Text('shell'))),
    ));
    await tester.pumpAndSettle();
    var unsaved = true, asked = 0;
    AppRoutes.navigatorKey.currentState!.push(MaterialPageRoute<void>(
      settings: RouteSettings(name: AppRoutes.timetablePath('17')),
      builder: (_) => StatefulBuilder(builder: (context, _) => PopScope(
        canPop: !unsaved,
        onPopInvokedWithResult: (popped, _) { if (!popped) asked++; },
        child: const Scaffold(body: Text('editor')),
      )),
    ));
    await tester.pumpAndSettle();
    await AppRoutes.applyUrl(Uri.parse('/timetables'));
    await tester.pumpAndSettle();
    expect((asked, find.text('editor').evaluate().length), (1, 1));
    expect(AppRoutes.currentUri.path, '/timetables/17');

    unsaved = false;
    AppRoutes.navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
  });

  group('AppRoutes share links', () {
    test('reads the code out of a /s/<code> url', () {
      expect(
        AppRoutes.shareCodeIn(Uri.parse('https://tabulr.net/s/abc-123')),
        'abc-123',
      );
    });

    test('is not fooled by other two-segment paths', () {
      expect(AppRoutes.shareCodeIn(Uri.parse('/courses/cs-f211')), isNull);
      expect(AppRoutes.shareCodeIn(Uri.parse('/s')), isNull);
      expect(AppRoutes.shareCodeIn(Uri.parse('/s/')), isNull);
    });

    test('accepts a pasted link or a bare code', () {
      const code = '5f2c9b1a-0000-4000-8000-abcdefabcdef';
      expect(AppRoutes.shareCodeInText('  https://tabulr.net/s/$code '), code);
      expect(AppRoutes.shareCodeInText(' $code '), code);
      expect(AppRoutes.shareCodeInText('   '), isNull);
    });
  });

  // A launch path with no route must leave the user on the shell.
  testWidgets('Back to a tab closes an open pop-up first', (tester) async {
    await tester.pumpWidget(MaterialApp.router(
      routeInformationParser: const AppRouteInformationParser(),
      routerDelegate: AppRouterDelegate(home: const Scaffold(body: Text('shell'))),
    ));
    await tester.pumpAndSettle();
    showDialog<void>(
      context: AppRoutes.navigatorKey.currentContext!,
      builder: (_) => const AlertDialog(title: Text('pop-up')),
    );
    await tester.pumpAndSettle();
    expect(find.text('pop-up'), findsOneWidget);
    await AppRoutes.applyUrl(Uri.parse('/timetables'));
    await tester.pumpAndSettle();
    expect(find.text('pop-up'), findsNothing);
    expect(find.text('shell'), findsOneWidget);
  });

  testWidgets('an unopenable launch path lands on the shell', (tester) async {
    await tester.pumpWidget(
      MaterialApp.router(
        routeInformationParser: const AppRouteInformationParser(),
        routerDelegate: AppRouterDelegate(home: const Text('shell')),
        routeInformationProvider: PlatformRouteInformationProvider(
          initialRouteInformation: RouteInformation(uri: Uri.parse('/profile')),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('shell'), findsOneWidget);
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isFalse,
    );
  });
}

/// Minimal stand-in: the history stack reads only `settings.name`.
class _FakeRoute extends Route<dynamic> {
  _FakeRoute(this._settings, {required this.isFirst});

  final RouteSettings _settings;

  @override
  final bool isFirst;

  @override
  RouteSettings get settings => _settings;
}

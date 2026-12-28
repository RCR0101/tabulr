import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timetable_maker/services/data/campus_service.dart';
import 'package:timetable_maker/services/ui/theme_service.dart';
import 'package:timetable_maker/widgets/campus_selector_widget.dart';
import 'package:timetable_maker/widgets/common/app_menu_choice.dart';

import '../helpers/preview_harness.dart';

void main() {
  setUpAll(loadPreviewFont);

  testWidgets('campus picker in the phone overflow supports large text and cancellable switches', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await CampusService.setCampus(Campus.hyderabad);
    usePreviewSurface(tester, const Size(640, 1200));
    var asked = false;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeService().getDarkThemeData(AppTheme.tabulr),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(1.5)),
        child: child!,
      ),
      home: Scaffold(body: Center(child: PopupMenuButton<String>(
        tooltip: 'More',
        itemBuilder: (context) => [CampusSelectorWidget.menuEntry<String>(context,
          confirmSwitch: () async { asked = true; return false; })],
      ))),
    ));
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Select campus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pilani'));
    await tester.pumpAndSettle();
    expect(asked, isTrue);
    expect(CampusService.currentCampus, Campus.hyderabad);
    expect(find.byType(CampusSelectorWidget), findsOneWidget);
  });

  for (final (name, theme) in [
    ('light', ThemeService().getLightThemeData(AppTheme.tabulr)),
    ('dark', ThemeService().getDarkThemeData(AppTheme.catppuccinDark)),
  ]) {
    testWidgets('campus selection and hover stay inside the menu in $name mode', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await CampusService.setCampus(Campus.hyderabad);
      addTearDown(() => CampusService.setCampus(Campus.hyderabad));
      usePreviewSurface(tester, const Size(660, 590));
      const frame = Key('campus-menu');
      Campus? picked;
      await tester.pumpWidget(RepaintBoundary(
        key: frame,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Scaffold(body: Padding(
            padding: const EdgeInsets.all(24),
            child: CampusSelectorWidget(onCampusChanged: (campus) => picked = campus),
          )),
        ),
      ));
      final shadows = debugDisableShadows;
      try {
        debugDisableShadows = false;
        await tester.tap(find.byTooltip('Select campus'));
        await tester.pumpAndSettle();
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: tester.getCenter(find.text('Goa')));
        addTearDown(mouse.removePointer);
        await tester.pumpAndSettle();
        await capturePreview(tester, 'campus_menu_$name', boundaryFinder: find.byKey(frame));
      } finally {
        debugDisableShadows = shadows;
      }
      final menu = tester.widget<PopupMenuButton<Campus>>(find.byType(PopupMenuButton<Campus>));
      expect(menu.clipBehavior, Clip.antiAlias);
      expect(menu.initialValue, isNull);
      final choices = find.byType(AppMenuChoice<Campus>);
      expect(tester.widgetList<AppMenuChoice<Campus>>(choices).where((c) => c.selected).single.value,
          Campus.hyderabad);
      final materials = find.descendant(of: choices, matching: find.byType(Material));
      expect(materials, findsNWidgets(Campus.values.length));
      for (final row in tester.widgetList<Material>(materials)) {
        expect(row.clipBehavior, Clip.antiAlias);
        expect(row.borderRadius, isNotNull);
      }
      await tester.tap(find.text('Goa'));
      await tester.pumpAndSettle();
      expect(picked, Campus.goa);
      expect(find.text('Goa'), findsOneWidget);
    });
  }
}

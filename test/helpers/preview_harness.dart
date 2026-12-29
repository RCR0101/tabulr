/// Shared by preview-only captures and checked visual regressions.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> loadPreviewFont() async {
  final data = File('assets/fonts/Inter.ttf').readAsBytesSync();
  final loader = FontLoader('Inter')
    ..addFont(Future.value(ByteData.view(data.buffer)));
  await loader.load();
  final headingData = File('assets/fonts/SpaceGrotesk.ttf').readAsBytesSync();
  await (FontLoader('SpaceGrotesk')
    ..addFont(Future.value(ByteData.view(headingData.buffer)))).load();
  await _loadMaterialIcons();
}

Future<void> _loadMaterialIcons() async {
  const relative =
      'bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
  for (
    var dir = File(Platform.resolvedExecutable).parent;
    dir.path != dir.parent.path;
    dir = dir.parent
  ) {
    final font = File('${dir.path}/$relative');
    if (!font.existsSync()) continue;
    final loader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.view(font.readAsBytesSync().buffer)));
    return loader.load();
  }
}

/// The light/dark pair every preview renders.
const previewBrightnesses = <(String, Brightness)>[
  ('light', Brightness.light),
  ('dark', Brightness.dark),
];

ThemeData previewTheme(Brightness brightness) => ThemeData(
  useMaterial3: true,
  fontFamily: 'Inter',
  brightness: brightness,
  colorSchemeSeed: const Color(0xFF58A6FF),
);

/// Sizes the surface in *physical* pixels. 820 at a device pixel ratio of 2.0
/// is 410 logical — a phone, the tightest case worth previewing.
void usePreviewSurface(WidgetTester tester, Size physicalSize) {
  tester.view.physicalSize = physicalSize;
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

/// Writes a 2x inspection copy. Checked frames also have a 1x reference
/// updated only by flutter test --update-goldens.
Future<void> capturePreview(
  WidgetTester tester,
  String name, {
  Finder? boundaryFinder,
  bool verify = false,
}) {
  return tester.runAsync(() async {
    final boundary = tester.firstRenderObject<RenderRepaintBoundary>(
      boundaryFinder ?? find.byType(RepaintBoundary),
    );
    Future<Uint8List> png(double scale) async {
      final image = await boundary.toImage(pixelRatio: scale);
      try {
        final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
        return bytes!.buffer.asUint8List();
      } finally {
        image.dispose();
      }
    }

    File('test/goldens/$name.png').writeAsBytesSync(await png(2));
    // The references were drawn on a Mac; Linux smooths text differently.
    if (!verify || !Platform.isMacOS) return;
    final comparator = LocalFileComparator(
      File('test/goldens/$name.png').absolute.uri,
    );
    final reference = Uri.parse('baselines/$name.png');
    final actual = await png(1);
    if (autoUpdateGoldenFiles) {
      await comparator.update(reference, actual);
    } else {
      expect(await comparator.compare(actual, reference), isTrue);
    }
  });
}

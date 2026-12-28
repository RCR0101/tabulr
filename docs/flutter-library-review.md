# Flutter recommendations for Tabulr

The [pinned Flutter SDK](../.fvmrc) now provides the [integration harness](../integration_test/registration_test.dart). The palette uses a cached index and [fuzzy](https://pub.dev/packages/fuzzy) for missed title searches. Take Lite uses Flutter’s built-in painting and animation APIs.

## 1. Profile a registration session

The [offline flow](../test/helpers/registration_flow.dart) uses a disposable timetable, guest account and 2,801 local course entries. It runs as a phone-sized widget test in CI. For a [device profile](https://docs.flutter.dev/cookbook/testing/integration/profiling) from the project root, run

```sh
flutter drive -d macos --profile \
  --dart-define=INTEGRATION_TEST_SHOULD_REPORT_RESULTS_TO_NATIVE=false \
  --driver=test_driver/integration_test.dart \
  --target=integration_test/registration_test.dart
```

Flutter writes `build/integration_response_data.json`. Run `dart tool/frame_budget.dart build/integration_response_data.json` to check the 95th percentile of build and raster times separately for palette search, repair, registration rehearsal, the Take Lite intro, the week grid and each campus minute. Each stage gets a 16.67 ms budget for a 60 Hz display. The command also fails on missing scenarios or fewer than ten samples.

The [planning profile](../test/helpers/planning_profile.dart) records five elapsed generator times in microseconds under `generator_us` for six courses with four sections each. It renders 24 generated weeks, then samples the first three seconds and return transition of each campus minute.

A local macOS profile run with live frame scheduling yielded the timings below in milliseconds. The driver reported that it could not bring the app to the foreground. Treat these numbers as a local check and repeat on an active target device before setting a baseline. Build and raster each stayed within 16.67 ms at the 95th percentile. The final column counts frames where either phase exceeded that threshold.

| Flow | Frames | Build median / p95 | Raster median / p95 | Frames over budget |
| --- | ---: | ---: | ---: | ---: |
| Palette | 66 | 0.18 / 3.08 | 0.90 / 6.27 | 1 |
| Repair | 152 | 0.52 / 3.30 | 0.94 / 4.49 | 1 |
| Registration | 349 | 0.52 / 1.88 | 1.06 / 1.96 | 0 |
| Take Lite intro and replay | 1,623 | 2.92 / 3.15 | 0.72 / 1.67 | 1 |
| Timetable grid | 106 | 0.09 / 4.46 | 0.71 / 1.47 | 0 |
| Hyderabad minute | 467 | 2.11 / 2.73 | 7.74 / 10.15 | 0 |
| Pilani minute | 496 | 0.76 / 1.67 | 7.23 / 8.53 | 0 |
| Goa minute | 494 | 0.88 / 1.28 | 2.78 / 3.53 | 0 |

The generator took 17.44 ms on the first run. The median across five runs was 12.27 ms. This measures elapsed solver time separately from the time Flutter spends drawing a frame.

The [Flutter integration tests](https://docs.flutter.dev/testing/integration-tests) record frame timings. Use the following checks for end-to-end input latency and follow-up measurements on target hardware.

| Interaction | Measure | Preserve |
| --- | --- | --- |
| Open the palette and type `dbms`, `dbms pyq` and a full course code | Time from each key to the first frame showing updated results | Correct first result, even after switching campus |
| Enter `dbms p1 full`, preview a repair, apply and undo | Time to first option and longest stalled frame | Escape cancels the preview and Undo restores the original selections |
| Run `take lite`, replay and dismiss | Build and raster durations during both transitions | No edits, no recent entry and a static scene with reduced motion |

Report the median and 95th percentile across repeated runs, plus missed frames. Compare each [frame stage](https://docs.flutter.dev/tools/devtools/performance) against the display interval, about 16.7 ms at 60 Hz or 8.3 ms at 120 Hz. Keep Playwright for web correctness. For browser timing, record the same flows in [Chrome DevTools](https://docs.flutter.dev/perf/web-performance) using `flutter run -d chrome --profile`. Flutter’s integration timeline recording is unavailable on web.

## 2. Search the catalogue

The [catalogue service](../lib/services/data/courses_master_service.dart) lazily builds a [search index](../lib/services/core/course_search_index.dart) and invalidates it on refresh or clear. Each lookup keeps the best eight results with stable course-code tie breaking. Only plain title queries of 5–30 characters without a normal match, code or recognised alias reach the typo fallback. The [palette](../lib/widgets/palette_search.dart) labels these suggestions **Similar title**. They link to course information. They cannot execute an edit.

Run `dart run tool/palette_benchmark.dart` to compare searches across 1,960 [bulletin entries](../scripts/acad-drives/bulletin-titles.json). In one local run the shortlist put the expected course first on all ten specific typo queries. Its median lookup took 1.54 ms and its 95th percentile was 2.24 ms. Searching all titles took 13.65 ms at the median and 25.45 ms at the 95th percentile, with eight correct first results. The exact search group took 0.23 ms at the median. These figures cover lookup only.

The fixture now tests `fluid mecanics and machines` for AN F211. It reports `fluid mecanics` separately because three departments offer Fluid Mechanics. Earlier versions scored that ambiguous query against AN F211, so the two accuracy counts cannot establish a ranking improvement.

Keep [flutter_typeahead](https://pub.dev/packages/flutter_typeahead) for the generator and exam seating fields. [SearchAnchor](https://api.flutter.dev/flutter/material/SearchAnchor-class.html) provides a suggestion route, but Tabulr still needs scoped commands and repair previews. [Actions and Shortcuts](https://docs.flutter.dev/ui/interactivity/actions-and-shortcuts) could let toolbar, keyboard and palette share one Save command and its enabled state. Preserve the top-route check for ⌘K and Ctrl+K, including when focus leaves the editor.

## 3. Keep motion and scheduling specific to Tabulr

The [Take Lite painter](../lib/widgets/take_lite_painter.dart) animates the real logo tiles into a different week for each student. [CustomPainter](https://api.flutter.dev/flutter/rendering/CustomPainter-class.html) listens to the animation directly so ticks can skip widget build and layout. The scene respects [reduced motion](https://api.flutter.dev/flutter/widgets/MediaQuery/disableAnimationsOf.html) and has [accessibility checks](../test/widgets/take_lite_test.dart) for labels, contrast and tap targets using [Flutter’s guidelines](https://docs.flutter.dev/ui/accessibility/accessibility-testing).

Keep [flutter_animate](https://pub.dev/packages/flutter_animate) for existing fades. Revisit [Rive](https://pub.dev/packages/rive) for interactive designer-authored assets or [Lottie](https://pub.dev/packages/lottie) for exported motion graphics. Neither removes the need to calculate this student’s timetable geometry.

The [repair search](../lib/services/core/timetable_repair_service.dart) is bounded but synchronous. If it stalls, try yielding between batches as the [generator](../lib/services/core/timetable_generator.dart) already does. Flutter’s [compute](https://api.flutter.dev/flutter/foundation/compute.html) can move work to another isolate on native platforms, but runs on the current event loop on web.

## When to revisit other packages

| Candidate | Decision |
| --- | --- |
| [two_dimensional_scrollables](https://pub.dev/packages/two_dimensional_scrollables) | Consider lazy cells for a large admin spreadsheet. The six-day [timetable](../lib/widgets/timetable/timetable_grid.dart) already handles overlapping classes and drag feedback. |
| [go_router](https://pub.dev/packages/go_router) | Reconsider if nested navigation grows. First cover shared links, browser Back and the [unsaved editor guard](../lib/utils/app_routes.dart) with end-to-end tests. |
| [Patrol](https://pub.dev/packages/patrol) | Consider when a native file picker or permission prompt must be exercised in CI. |
| [cupertino_icons](https://pub.dev/packages/cupertino_icons) | No direct Dart references found. Check indirect font usage and compare [release size](https://docs.flutter.dev/perf/app-size) before removing it. |

## 4. Verify link previews

The [preview renderer](../tool/link_previews.dart) runs after the release web build. [Firebase Hosting rewrites](https://firebase.google.com/docs/hosting/full-config) serve the same Flutter app with route-specific [Open Graph metadata](https://ogp.me/) in the HTML. Keep the calendar feed first and the catch-all last. Public course pages retain individual titles and descriptions with catalogue artwork. Shared links use generic copy and never embed a share token or a student's data.

To reproduce the release step locally after a web build, run `TABULR_WEB_DIR=build/web flutter test --no-pub test/tool/link_previews_test.dart`. The normal test suite checks coverage without writing web artifacts. Add an entry to `previews` and a matching rewrite in `firebase.json` whenever a new route is introduced. Verify the raw HTML for the exact URL before checking a messaging client. Fragments such as guide anchors share a page’s preview.

# Tabulr interaction diagnostics

Run from the project root with the project's Flutter dependencies and Playwright browsers installed. The drivers exercise local fixtures. Keep these separate from regression tests because they record some Flutter errors and continue. Look for OVERFLOW, ASSERTION, LAYOUT, MOVED and CAPTURE. Verify clipping in the images because ellipses can be intentional or behind another route.

```sh
mkdir -p build/interaction-audit/assistant
python3 tool/interaction_audit/prepare_ops.py
flutter test --no-pub -r expanded --coverage --coverage-path=build/interaction-audit/own.info tool/interaction_audit/core_test.dart tool/interaction_audit/navigation_test.dart tool/interaction_audit/registration_test.dart
flutter test --no-pub -r expanded --coverage --coverage-path=build/interaction-audit/team.info tool/interaction_audit/timetable_test.dart tool/interaction_audit/academic_test.dart build/interaction-audit/ops_test.dart
PREVIEW=1 flutter test --no-pub -r expanded test/widgets/connect_ai_dialog_test.dart
cp test/goldens/connect_ai*.png build/interaction-audit/assistant/
node tool/interaction_audit/companion.cjs
(cd e2e && node_modules/.bin/playwright test tests/registration-companion.spec.ts --reporter=list --output=../build/interaction-audit/browser-results)
flutter test --no-pub -j 3 -r expanded --coverage --coverage-path=build/interaction-audit/ui.info test/screens test/widgets
python3 tool/interaction_audit/inventory.py
```

The default inventory reads the three LCOV outputs above. Use explicit inputs and a new destination to keep a previous review intact. Take a copy of the previous PNG folders before reusing them. The campus and timetable follow-up drivers write to new folders.

```sh
python3 tool/interaction_audit/inventory.py --output build/interaction-followup/current.csv build/interaction-audit/{core-after,academic-after,academic-cgpa-after,timetable-after,ops-end,full-after}.info
```

A hit means the source line executed. It does not establish that a control was activated. A direct invocation, a locally generated copy or a consolidated dialog can give visual evidence for a previously unhit location without hitting its original line. Use the [follow-up ledger](../../docs/interaction-followup.md) to check those cases. The companion diagnostic now fails when a checklist is clipped or a keyboard selection moves out of view.

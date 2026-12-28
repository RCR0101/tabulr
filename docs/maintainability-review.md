# Tabulr maintainability and mobile test review

The scan covered 384 Dart files in `lib`, the architecture tests, the Firestore rules and the browser workflows. It compared repeated sequences of ten substantive lines and reviewed the surrounding code for shared responsibilities. File length flags places to investigate. It does not establish a defect.

## What changed

| Area | Common implementation | Behaviour protected |
| --- | --- | --- |
| Keyboard handling | `CommandPaletteActions.handleKey` | The shell and editor route Cmd/Ctrl K, slash and question mark through one handler. A covered route cannot steal a shortcut. |
| Course and section controls | `SectionFacts`, `SectionPinButton`, `CopyFactButton` | The course browser, details and replacement previews share pin state and individually copyable facts. The timetable inspector uses the same pin and copy buttons. |
| Timetable views | `SwapHighlight` | Grid, day and agenda use one change detector and one timer. Exported images and read-only comparisons stay static. |
| Generator | `GeneratorPreset` and the controller's `_applyPreferences` | Reset and preset application use the same preference fields. Changing presets keeps the course list, optional target and credit basis. |
| Sharing | `SharedLink` and the existing share services | Account-scoped listing and URL handling stay out of the screen. Replacing a timetable link retires the old one and publishes the new snapshot in one write batch. |

The palette entry types and grid geometry live in their own files. All Dart files under `lib` now share one 1,400-line limit. The editor toolbar, Academic Drives browser, calendar week, palette results, generator results and grid card have their own files. Their parent screens still own controllers, subscriptions and mutable state.

## Follow-up cleanup

The [widget guide](widget-system.md) covers the consumer inventory, component variants, edit locations, remaining exceptions and visual tests. Run `node tool/widget_inventory.mjs` to repeat the scan.

| Area | Shared implementation | Regression coverage |
| --- | --- | --- |
| Admin editors | AdminEdits, AdminEditGuard and AdminSaveAction handle edits, duplicate saves, stale load results and leave warnings in the academic calendar, branch group and course guide screens. | [Admin tests](../test/widgets/admin_edits_test.dart) cover editing during save, switching A → B → A, failure and disposal with another editor open. |
| Registration | Registration.companionData serializes the checklist. The browser ignores detached row controls and removes an undo target when that section disappears. | [Dart](../test/services/registration_companion_test.dart) and [Playwright](../e2e/tests/registration-companion.spec.ts) use the same fixture. Checks include late updates, busy state, replacement and closing the window. |
| Academic Drives | Search and sorting moved into acad_drive_search.dart. DriveDownload coordinates progress, cancellation and failed files. Manual retry creates a separate ZIP with original paths and only transient failures. The screen ceiling dropped from 2,017 to 1,730 lines. | [ZIP tests](../test/services/drive_zip_test.dart) check archive contents, retry eligibility, daily limits, cancellation and token changes. |
| Storage | DevicePreferences and PalettePreferences keep previous names and value types. The palette captures campus and account before asynchronous reads. The remaining ten direct SharedPreferences imports are in services. | [Preference tests](../test/services/device_preferences_test.dart) check guests, accounts, campuses, existing keys and typed round trips. Existing local settings retain their previous sync behaviour. |

The second widget pass brought the course management editor below the 1,400-line threshold. It now uses the same compact day and hour choices and the same removal controls as related editors. The [button, row and geometry audit](widget-system.md#follow-up-audit-of-buttons-rows-and-geometry) records which controls stay specialised and why.

## Visual checks

The visual tests check 12 frames against [reference images](../test/goldens/baselines). They cover the palette before and after a query at two widths, the light and dark clash grid at a fixed time, and phone and wide layouts for each campus minute. Run them with the pinned Flutter SDK from the repository root.

```sh
flutter test --no-pub test/goldens/clash_grid_preview_test.dart test/goldens/command_palette_preview_test.dart test/widgets/take_lite_test.dart
```

The normal test run writes 2× previews to `test/goldens` and compares 1× frames pixel by pixel. Check `test/goldens/failures` or the failed shard's visual diff artifact for mismatches. After reviewing an intentional change, rerun the affected test with `--update-goldens` and inspect the changed references before committing.

## Mobile coverage and cost

The compatibility matrix already includes Android, iPhone, iPad, WhatsApp and Instagram emulation on the Firebase emulator build. The separate release smoke job now also exercises Pixel 7 Chromium and iPhone 14 WebKit on the release artifact. It reuses the existing container, browser binaries and build. The production rollback workflow is unchanged.

One local run took 4.9 seconds for the Pixel and 2.6 seconds for the iPhone. The two phone checks plus seven applicable registration companion checks took 14.7 seconds total with one worker. These are local measurements. Hosted runner timing can differ. The phone tests check startup, viewport rotation, horizontal overflow and whether the guest button can receive touch. They do not sign in. See [browser test instructions](../e2e/README.md) for the compatibility suite and the quick release checks.

## Release order

Deploy the updated Firestore rules before the new client. The link manager needs owner-filtered queries. A revoked timetable URL retains only a revocation marker so a stale editor cannot reuse it. Existing downloaded or imported copies remain with their recipients.

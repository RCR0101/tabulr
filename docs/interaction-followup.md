# Tabulr interaction follow-up

31 December 2026 · Local Flutter fixtures and browser tests against emulators

All **72 previously unvisited modal locations** have a corresponding rendered check. They map to 70 distinct example images because the calendar, image and timetable export success dialogs now use one component. The [72-row ledger](interaction-modal-ledger.csv) records each original file, line, control, entry method and screenshot.

| Area | Original locations | Detailed checks |
| --- | ---: | --- |
| Campus tools and administration | 38 | [Archive, uploads, calendars, updates, exam seating, drives and notices](interaction-ops-followup.md) |
| Timetables | 19 | [Editor, generator, samples, imports, history, free time, exports and sharing](interaction-timetables-followup.md) |
| Academics | 10 | [CGPA, planning, faculty, electives, requirements and minors](interaction-academic-followup.md) |
| Account and help | 5 | [Topics, sign-out, loading, revocation and installation](#account-and-help) |

**How to read the ledger.** Screen means the fixture drove the UI or parent state. Direct means a production widget or presentation method received local data. Some fixtures call an existing handler from a generated copy with the service replaced. Of the 72 original locations, 26 used copied handlers and another four opened a production dialog from a copied host. No permission checks or production data were changed to render those fixtures. A rendered prompt establishes what the student or admin sees. It cannot establish that the corresponding server action succeeded.

## Registration and publishing

- In the [companion](../build/interaction-audit/companion/chromium_summary.png), groups retain their height. The nine-section case has zero clipped rows in Focus, All and Summary in Chromium, WebKit and Firefox. Keyboard movement follows the active section. Summary leaves single-key marking shortcuts inactive because there is no visible selection. The 320 × 150 compact strip intentionally hides the list. [Measured results](../build/interaction-followup/companion-metrics.txt)
- The first three Selected targets stay in place as [catalog data loads](../build/interaction-audit/registration/load_large.png) and [titles arrive](../build/interaction-audit/registration/loaded_large.png). Unknown units show a dash. **Find backup** opens the [section and course picker](../build/interaction-audit/registration/find_backup_large.png). **Use this week** sits above the [preview](../build/interaction-audit/registration/alternatives_large.png). [Practice actions](../build/interaction-audit/detail/practice_large.png) stack at large text sizes. The [review](../build/interaction-audit/registration/review_large.png) and the guard against applying a plan with missing sections remain in place.
- Admins can check a [40-course selection](../build/interaction-audit/core/list_large.png) by subject or [search for a code](../build/interaction-audit/core/filtered_courses_large.png). The [assignment](../build/interaction-audit/core/assign_large.png) and [roster](../build/interaction-audit/core/roster_large.png) show up to four codes inline. Larger lists use a count button. [Confirmation](../build/interaction-audit/core/confirm_large.png) includes campus, term, email, count, duration from approval and the effect on prior assignments.
- Both counts can stay empty. If supplied, each must be a whole number from zero through 100,000, with available seats at most capacity. [Field errors](../build/interaction-audit/core/invalid_large.png) explain disabled publishing. [Expired access](../build/interaction-audit/core/expired_large.png) closes the recording form and stays visible even halfway down a list. The [reader disclosure](../build/interaction-audit/navigation/reader_setup_large.png) precedes setup instructions.

## Account and help

| Original location | What was exercised |
| --- | --- |
| `lib/screens/faq_screen.dart:184` | Opened [topics](../build/interaction-audit/detail/topics_large.png), selected a topic and restored All topics on both phone sizes. |
| `lib/widgets/app_shell.dart:279` | Opened Account in the signed-in shell with a mock user. Cancelled [sign-out with unsaved work](../build/interaction-audit/detail/unsaved_large.png) and verified the dirty state remained. |
| `lib/widgets/common/app_loading_overlay.dart:11` | Opened the [loading overlay](../build/interaction-audit/detail/loading_large.png), attempted back navigation and dismissed it from its owner. |
| `lib/widgets/shared_links.dart:35` | Repeated a failed lookup, recovered a seeded list, cancelled [revoke](../build/interaction-audit/detail/links_revoke_large.png) and checked the list disappeared after [account change](../build/interaction-audit/detail/links_changed_large.png). |
| `lib/widgets/workspace_frame.dart:157` | Invoked and dismissed the production [Apple installation instructions](../build/interaction-audit/detail/apple_install_large.png) directly. The platform offer and native installation remain untested. |

The footer measures actual buttons with their icons. All 39 help dialogs opened and closed at each of three sizes with no clipped guide action. The dock grows with text scaling. [Sign-in](../build/interaction-audit/navigation/signing_in_large.png), [theme channels](../build/interaction-audit/core/theme_accent_large.png) and [search results](../build/interaction-audit/core/search_slot_large.png) have more space for their labels. Long course titles and secondary theme descriptions may still use ellipses.

## What was verified outside the fixtures

The WebAssembly test build uses synthetic campus and student data. Chrome exercised registration repair, a subsequent visit, a course swap, companion marks and swaps, guest persistence, backup import, PNG and timetable downloads, and calendar event creation and deletion. The sync test now opens Week options or Calendar options when the inline action moves there. Chrome and Android emulation created and revoked calendar feeds in the local Firebase emulator.

Chromium and WebKit checked normal boots and recovery with seeded corrupt storage, a guest timetable key and a pending grade draft key. The latter two keys survived. Pixel and iPhone emulation checked rotation and reachability of guest entry. These checks use browser profiles created for the tests.

The [original inventory](../build/interaction-followup/baseline.csv) and [new inventory](../build/interaction-followup/current.csv) are lexical scans matched to instrumented runs. The follow-up instrumented runs hit 154 of 180 modal-opening lines. The remaining 26 correspond to the copied handlers in the ledger. Source lines move and fixture copies do not contribute to the original file's line counters. The ledger is the record of the follow-up. No claim is made that every individual control, option or gesture was activated. [Reproduction](../tool/interaction_audit/README.md)

No production write, deployment, real ERP pairing, native calendar authorization, device share sheet, real grade PDF processing or live destructive admin operation was performed. Browser emulation cannot establish physical device or screen-reader behavior.

## Final checks

- Flutter analysis passed. The full test run passed 2,231 cases, with 20 optional previews skipped. The assistant suite passed all 30 cases when previews were enabled, including those 20. A drive test tapped a dropdown label instead of its control and logged a Flutter warning. After retargeting that tap, all nine drive tests passed without a missed tap.
- The shared and registration driver passed 68 cases. The original registration stability test also passed. The linked reports give the timetable, academic and campus results. These totals overlap with some of the regular regression tests.
- The registration companion suite passed 10 cases. Two floating-window cases were skipped on unsupported browser projects. Both mobile orientation checks and all four recovery checks passed on their intended engines.
- All 112 Firebase rules assertions and 61 backend tests passed with the Firestore and Storage emulators, including the previously skipped availability transaction and revocation test. A separate local port was used because port 8080 was occupied.
- The WebAssembly release build passed with the E2E flag. No changes were deployed.

# Student tools

## Quick tour

| Where | What to try |
| --- | --- |
| Editor → Registration (Register on mobile) | Filter to remaining sections. Tap Selected once ERP gives you a section, and it stays in place. Use What if full? on one or two sections. Compare backups without changing the week. Mark a real closure full to apply a repair. Shared availability is advisory. Only your own actions change your marks. |
| Editor → Versions & changes | Name a checkpoint, recover a draft, inspect official schedule changes or restore a separate copy. |
| My timetables | Open Import for a code, screenshot (web) or text. Use the menu beside sorting for deleted plans, conflicts and clearing plans. On web, this menu also offers one offline snapshot on a private browser. Refresh it by choosing the week again. |
| Editor grid | Tap a free hour to search matching sections, mark it as preferred free or add a weekly event when signed in. Choose a branch to filter by HUEL, DEL, OPEL or CDC. Counts are courses. Check the meeting days before adding or swapping a section. Drag over an alternative to check the entire proposed week. Review other moves before applying. |
| Week preferences | Paint hours to avoid and choose course colours. New courses use an unused colour. A conflicting preference is adjusted for that timetable only. The generator treats avoidance as a preference. Copying the hours as MCP blocked times makes them exclusions. |
| Degree → Semester planner | Arrange courses, review core coverage, prerequisite order and credit totals. Earlier planned courses count as passed for this forecast only. Verify eligibility and future offerings with the department. |
| Share your week | Choose availability for selected days or deliberately share the full plan. Use My Timetables → More timetable actions → Manage shared links to copy and revoke availability, full-week and calendar links on any signed-in device. Revoking cannot remove copies already imported. |
| Free Time → Study groups | Combine schedules, save a group of references and share a proposed meeting time. Reopening a group checks its availability links again. |
| Help & support → Service status | Retry campus checks and copy a diagnostic summary. The report leaves out account details. |
| Search | Pin a tool or course. Press ? outside text fields for shortcuts and optional slash activation. Type `take lite`, then tap the landmark for a minute off. The selected campus sets the scene, with the Pilani clock tower, Goa’s B-Dome lawns or Hyderabad’s Rock Garden. The break picker skips Saturdays. |

## Working with alternatives

- **Duplicate and edit** opens a separate copy from the timetable card. The original retains its share link.
- The editor keeps the course query, filters and scroll position when you return. Undo restores cleared filters. The command palette keeps the five most recently opened courses separately from general actions.
- Pin sections in the course list, details or Add / Replace. Pins are bookmarks for this device, campus, account and term. They sort first within a course without locking registration. Tap individual instructors, rooms and exam dates to copy them.
- **Generator presets** save timing, free-day, instructor and ranking preferences on this device for the account and campus. Applying a preset keeps the current courses, optional target and credit basis. Generate again to see new results.
- **Compare Timetables** counts adjacent exams on the same or next day. A direct backup keeps all other sections fixed and checks the published schedule. No live seat data is used.
- During a Take Lite minute, tap the landscape to fade the timer out or bring it back. The clock keeps running and the completion controls return automatically.

## Registration beside ERP

Each course shows its selected count, then its lectures, tutorials and practicals together. Tap a COM number to copy it. **Remaining** hides selected rows. **Fewest backups first** puts the most constrained courses first. Use ↑ and ↓ to navigate, S for Selected, F for Full, R to reopen, and Ctrl/⌘ Z to undo a mark. The companion also supports ← and →. These keys act only in the focused Tabulr window.

Open **Registration → Use beside ERP** on the web. On supported desktop browsers, drag the floating checklist to a free corner. Choose the split icon to tile a separate window instead. Browsers without Document Picture-in-Picture try the separate window automatically. Allow pop-ups for Tabulr if prompted. Leave the original Registration screen open.

Pick any section from the menu or step through with the arrows. For **MATH F112**, tap **F112** to copy just that part. The COM button copies the number separately when available. **Selected** locks that section and advances to the next pending one. Revisit a section to undo it. **Full** offers a way back to repairs. Confirm a replacement in Tabulr and the checklist follows the edited week. Save the plan separately. Closing the small window leaves marks intact.

When enabled, verified campus accounts see shared availability for their timetable and backups on phones and desktops. No extension or ERP login is needed to view it. Refresh runs every 15 minutes while the page is visible. Turn off automatic refresh to check manually when the countdown ends. A refresh reads Tabulr’s latest observations. It cannot force an ERP check. **Unverified** means no matching result. **Out of date** means the observation is at least 15 minutes old. A missing count is unknown. Always confirm in the official portal.

## From planning to exams

Use **Build this semester** in the semester planner. Review each exclusion and choose units or credit hours. Signed-in students can save a new week. Guests can copy sections. Search by department and title, such as `ME fluid mechanics`, to resolve similar names. Open a class to check the next published exam or open past papers. Signed-in students can go to Exam Seating. Tap an exam in the week statistics to open its course papers.

## Data and rollout

Signed-in students sync drafts, named checkpoints, registration marks, semester plans, week preferences and study groups across devices. Each campus has separate records under `users/{owner}/student_plans`. Registration marks also belong to a specific timetable and term. Test closures stay in the current session. Each screen shows the sync status and offers Retry when a connection fails. Offline changes queue locally for the same account. Wait for Synced before clearing browser storage or switching devices.

Changes to different courses and sections merge. If two devices change the same course or mark, the last transaction wins. Versions & changes keeps up to five concurrent drafts per timetable for review. Saving or discarding an edit clears its own draft. Opening another device never applies a draft automatically. Existing signed-in local plans and marks seed empty accounts on first use. An existing cloud record takes priority over that initial import, including a reset.

Each timetable keeps the eight most recent named checkpoints. Legacy entries marked `Before save` or `Conflicting edits` stay local. Independently changed course colours and hours to avoid merge, including changes made while a preferences dialog is open. Study groups sync names and references only. Opening a group rechecks access to each linked schedule. Forgetting a group removes it from your account.

Guest data, automatic backups, deleted or conflicting copies (up to ten per campus and account) and the opt-in offline snapshot stay on this device. Clearing browser or device storage removes them. Normal signed-in timetable saves use Firestore transactions. Older open clients may still use the previous write path.

The opt-in offline page shows a read-only snapshot of class times, rooms and published exam dates. Anyone with this browser can see it. Signing out or switching campus clears the snapshot. It excludes personal events, seating and individual cancellations. No Flutter app files are cached by the fallback.

Availability links use six busy-hour masks, an opaque owner UID for revocation and an expiry timestamp. They omit names, courses, instructors and rooms. Hidden days are blocked. Rules deny reads on expiry. Expiry does not delete the document or retract copies already viewed. Full timetable links retain their existing lifecycle.

Release the Firestore rules before enabling availability links on the hosted app. The calendar feed function must also be released for class cancellations to appear on the next subscription refresh. Standalone ICS downloads use the original class schedule.

## Local checks

Run `flutter analyze --no-pub` and `PREVIEW=1 flutter test --no-pub -r expanded`. For the release build and browser-only OCR assets, run

```sh
flutter build web --no-pub --release --wasm
npm ci --prefix tool/ocr --ignore-scripts
node tool/ocr/stage.mjs build/web
TABULR_WEB_DIR=build/web flutter test --no-pub test/tool/link_previews_test.dart
```

The English OCR engine loads on demand. Students can paste text on all platforms. Check the recognised codes against the source image before importing. Recognition requires course and section IDs together.

Run `e2e/tests/student-tools.spec.ts` with Playwright against the local release. Run `npm --prefix test/rules test` for the Firebase emulator checks and `node --test functions/test/*.test.js` for calendars and Functions. See the [profiler](../e2e/README.md) for where the time goes.

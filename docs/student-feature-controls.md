# Student feature controls

In **Admin → Student features**, choose a switch, read what will stay available and confirm the pause. Changes are saved to the configured Firebase project. A localhost build connected to production changes the same settings as the live app. Use the emulator for isolated testing.

All nine controls below default to on. The student settings are independent of the current admin's own view. Admins can still test ordinary paused features within their existing permissions. The two emergency switches, **Hosted link access** and **File delivery**, apply to everyone.

## All campuses

| Switch | When off | What stays available |
| --- | --- | --- |
| New shares and updates | Pause publishing and updating timetable and Free Time links. | Existing links, owner revocation, private plans, local exports and calculator tools. |
| Hosted link access | Suspend opening hosted timetable and Free Time links. Also pause publishing, preserving the separate publishing setting. | Owners can still list and revoke their links under My timetables. Calendar feeds and plans embedded directly in an assistant URL are separate. |
| Bulk ZIP downloads | Hide ZIP actions and stop active ZIP preparation in updated Tabulr clients. | Individual files, browsing, bookmarks, reporting and search. |
| File delivery | Pause file access, existing signed links, full-text search, assistant file tools and ZIP preparation. Keep the ZIP preference for later. | File listings, bookmarks and problem reports. |
| Drive submissions | Pause new folder submissions. | Admin review, existing materials and file reports. |
| Chamber corrections | Pause new faculty room suggestions. | Faculty directory and the review queue. |

## Selected campus

Choose **Hyderabad**, **Pilani** or **Goa** in Campus settings. This selection only changes the scope of the following three switches. It does not switch the rest of the app to that campus.

| Switch | When off | What stays available |
| --- | --- | --- |
| Exam seating | Withhold the campus's current room list on the seating page, from calendar views and feeds, and from assistant lookups. | Exam dates and times. Students are directed to the official notice. The campus has one published list at a time. |
| Course Updates participation | Pause posts, votes and verifications for users of the chosen BITS campus. Changing the displayed timetable does not change account campus. | Reading, reporting, deleting one's own posts and handling corrections. |
| Degree Audit | Hide degree conclusions, related elective progress and semester projections for that campus. Pause the corresponding assistant tool. | Academic records, curriculum reference, manual plans and grade calculations. |

Before restoring seating, verify the corrected list as an admin. Allow the assistant's campus snapshot to refresh after an upload. Switching a feature on restores access to the data available at that time. The switch does not trigger a new upload or rebuild.

## Existing switches

Registration mode defaults to on and Connect to ERP defaults to off. Hiding Registration also stops student ERP checks when the app receives the change, preserving the ERP setting. Admins keep access to both on supported devices. Live Calendar Links affects all subscribers at their next refresh. Connect AI has its own admin exception.

## Release and verification

- Deploy Firestore rules, Node functions, the Acad Drives and Tabulr MCP Workers, then the web client. No backfill is required. The [dashboard controls](../lib/widgets/admin/student_feature_switches.dart) write one field at a time on the existing public configuration document. Keep private information out of that document.
- The [client](../lib/services/data/student_features.dart) listens for changes. [Firestore rules](../firestore.rules) protect hosted shares, seating, posts and submissions. [Cloud Functions](../functions/index.js) also check reactions. [Worker settings](../workers/student-features.mjs) can take about a minute to refresh. Calendar requests check settings on a 30-second cache. External calendar clients have their own refresh intervals.
- A ZIP is assembled by the browser from individual files. Pausing ZIPs only changes that workflow. To suspend individual files too, use File delivery. Neither control revokes access granted directly by an external Drive owner. Previously downloaded or imported data, earlier calendar copies and offline clients can retain information.
- Test each pause on another student account and an already open session. Verify a direct link, an unrelated campus and owner revocation. Restore the setting and check that saved plans and submissions remain intact. Keep Report a Problem and Service status available during incidents.

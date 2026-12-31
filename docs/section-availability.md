# Shared section availability

## Operating a campus

In **Admin → Student features**, choose the campus and open **Section availability**. Check its current term and timetable. A missing or outdated bundle must be republished before starting. Registration can stay closed during preparation.

1. Select up to 40 courses and choose **Assign courses**. Enter the Google email of an existing verified Tabulr account. Choose a 1, 4, 12 or 24 hour assignment. This replaces the recipient's previous assignment across campuses. Revoke a grant before transferring its courses to another updater.
2. The updater reloads Tabulr and chooses **Account → Section availability**. Admins can use the same page. Open a course to record a just-verified observation manually, or use the [desktop reader](../extensions/erp-reader/README.md). Only publish data authorised for campus students. Reader sessions last up to an hour and end earlier if the assignment expires. A new publishing session replaces the previous one for that account and campus.
3. Reload coverage and select a course to preview results. Filter by **Missing** or **Stale** to find sections to verify. On phones the settings icon beside coverage opens publishing controls and the updater list. The activity indicator means a recent publication or session check-in. Use **Show section availability** when ready. Registration must also be on for students. No student installs the reader.
4. **Pause publishing** blocks new writes, including admin submissions. **Withdraw all results** invalidates campus results and active sessions. This withdraws the data from view immediately. The underlying course records are replaced on the next publication for each course, and the private audit log is retained. Revoke access to stop one updater. Revoking a grant does not withdraw already published observations. Hide student results for an immediate visibility pause.

## Data and freshness

Verified BITS Google accounts can read their own campus during the active term. The server validates the campus and term of a saved timetable when available. Students can have unsaved changes and backups, so they may request a bounded selection of course codes. This is not proof of enrolment. The per-account window freezes each course on first request, with up to 40 distinct codes per 15 minutes across tabs and devices. Reopening or switching tabs returns the same results. New codes can be added within the budget. Selected courses take priority over backups. Reaching the limit leaves previously fetched sections visible until they expire. Sections on a batch-specific timetable are withheld until mapped to the common timetable.

A status expires 15 minutes after observation even when fetched later. A fresh status clears an older count. Counts require Class Details or a manual observation. Skips and partial scans never imply Closed. No availability result can change a personal mark, timetable or backup order. A publisher is trusted to report actual observations. Validation cannot certify ERP origin or ensure coverage if updaters stop.

## Release and verification

Deploy the Node functions including checkAdminStatus and registrationAvailability. Existing Firestore rules deny direct client access. Apply the `availability_windows.expiresAt` TTL policy from [the index configuration](../firestore.indexes.json) separately to remove expired refresh caches. The backend rules deployment does not apply indexes. The server enforces expiry independently of physical deletion. The private registration_availability collection contains courses and sessions. The private availability_updaters and availability_audit collections hold grants and publisher actions. The public app configuration only receives switches and a withdrawal counter. Keep erp_enabled false for old apps.

Run the **Release ERP Reader Extension** workflow, verify both checksums and publish the draft matching the app version before using the download buttons. Test the web client with one admin, an assigned updater and a separate verified student before enabling a campus. The reader runs only while the authorised user has an active paired browser session. Normal localhost builds can use production Firebase. Use the emulator suite for isolated backend tests.

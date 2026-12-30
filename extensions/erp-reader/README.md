# Tabulr ERP reader

This experimental desktop extension pairs one Registration page with one BITS course catalog tab. It checks visible sections by campus and semester. Registration, swaps and all enrollment decisions remain in ERP.

## Testing on localhost

Run `node tool/build_local_erp_reader.mjs` from the repository root. Load **build/erp-reader-local** as the unpacked extension in the browser profile you use for testing. This development copy accepts only `http://localhost:8080`. If the app is not already running, use `flutter run -d web-server --web-hostname localhost --web-port 8080`. Open that address in the same profile. The normal Flutter configuration still connects to the configured Firebase project.

The development copy and production reader share an extension ID. Load one at a time. After changing the extension, regenerate the local copy and reload it in Manage extensions. Remove the development copy when finished.

## Availability

Under **Admin → Student features**, Registration mode starts on and Connect to ERP starts off for students. Admin accounts can use both on supported devices. Turning off Registration hides both for students and keeps the ERP setting for later. The switches control the Tabulr interface. They cannot revoke access to BITS or uninstall a reader.

## Pair the reader

1. Once per Chrome or Edge profile, open **Extensions → Manage extensions**. Turn on **Developer mode**, choose **Load unpacked**, and select the generated localhost folder or the extracted production folder containing this README. The production package accepts only https://tabulr.net. If upgrading an unpacked copy in place, choose **Reload** and refresh Tabulr.
2. In a timetable with sections, choose **Registration → Connect to ERP**. Check the campus, semester and number of courses. Choose **Open ERP** to open a sign-in tab or **Use open tab** if you already have a separate ERP tab in the same profile.
3. Sign in yourself. In the dedicated tab, go to **NavBar → Navigator → Self Service → Class Search / Browse Catalog → Browse Course Catalog**. Choose **Birla Institute of Tech & Sci**. At the subject list, open **Extensions → Tabulr ERP reader** within ten minutes. The popup tells you if the page is ready.
4. Choose **Back to Tabulr** and leave both tabs open. Use a different tab for registration. The reader checks your timetable and ranked course backups. Expand **Sections** for the results by course. **Unverified** can mean a missing term, ambiguous course or no matching campus. An open section does not guarantee enrollment.
5. For a seat count, refresh a matching **Class Details** page in another ERP tab and click the reader there. The popup confirms whether the course, section, class number, campus, status and term match. Counts clear on the next catalog scan.
6. Use **Disconnect from ERP** in Tabulr or **Disconnect** in the popup. Reopening the popup alone keeps checks running. Interacting with the paired catalog or leaving Registration also ends the check. Disconnecting clears results and leaves ERP signed in.

## Semester selection

The confirmation shows the saved timetable’s semester, or the current Tabulr term when the timetable has none. The reader selects the matching text in ERP’s **Terms Offered** and uses ERP’s own option value for **Show Sections**. A missing semester is unverified. The reader never substitutes the first available option.

## Boundaries

- The Tabulr website only sends course codes, term and campus to the extension. No ERP address, session identifier, password, page HTML or class number is sent back to the app. It does not save availability to Firestore, analytics, local storage, or the usual registration checklist.
- The worker allows only the top-level Tabulr document that started pairing. The toolbar action grants temporary access to the chosen tab. The extension has no persistent site access or cookie permission. Session storage contains temporary browser routing IDs, a pairing key, expiry and status. Course data is held in memory in the paired documents.
- The extension uses visible catalog controls. The browser user can inspect the extension, ERP pages and their own network requests. The website and extension are separate builds. Do not put the extension in the public web directory. The public manifest key stabilizes the extension ID and grants no ERP access.
- Refresh targets 15 minutes between starts with no overlapping scans. A slow scan gets at least a minute of rest. Pausing a tab, signing out, a navigation, an unexpected screen, or three minutes without a local check-in can end the connection. Reopen the catalog and reconnect. A request already sent may finish.
- Up to 40 distinct conventional course codes and first or second semester timetables are supported. Nonstandard and ambiguous records need manual review. A separate detail click is required for counts because the list only supplies status. Avoid sharing the catalog tab with an enrollment workflow.

## Verification

The repository tests use a temporary extension and local fixtures with no live ERP access. Run `node --test e2e/erp-reader.test.mjs` with the e2e Playwright dependencies installed. The Flutter tests in `test/services/erp_availability_test.dart` cover scope and stale results.

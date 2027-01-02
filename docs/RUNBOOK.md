# Running Tabulr

For whoever keeps Tabulr current after its original maintainer graduates.
Code setup is in `ENVIRONMENT_SETUP.md`. This file covers **keeping the data
right** and **what you need access to**.

For day-to-day admin work, the in-app **Admin handbook** explains every card and section; open it from the Handbook button on the admin dashboard (`lib/utils/admin_guide_content.dart`). This runbook covers what happens outside the app.

Start each visit at **Admin → Data freshness**:

- **Green:** refreshed this term.
- **Amber:** left over from last term.
- **Red:** never uploaded.

**Admin → Upstream changes** lists what the watcher found upstream that nobody has handled yet.

## Every semester

GitHub turns the scheduled workflows off after 60 days without a commit. Turn them on again:

```sh
gh workflow enable "Acad Drives sync"; gh workflow enable "Watch crashes"
```

The booklets come out in July (odd semester) and December (even semester).
In this order:

1. **Timetable.** Get the booklet PDF from the Timetable Division. Upload it in
   Admin → Timetable Upload, once per campus.
   - Set **page ranges**. The whole-booklet path imports page furniture.
   - Set the **exam year**: the calendar year the exams fall in. It defaults correctly.
   - Set the **semester**.
   - Fill the calendar page range too, and the academic calendar comes along.
   - The preview shows the diff before anything is written.
   - An upload that keeps less than 80% of the live courses is refused. Only tick
     "force" if the new booklet really is smaller.
2. **Professor schedules** (Hyderabad) **rebuild themselves** whenever the timetable
   changes: an upload, or an admin editing a section (`onTimetableChanged`).
   The rebuild keeps the chambers and emails already on file, and reports
   any name it matched only by spelling. New faculty only appear after a fresh roster:
   a weekly check (`check_faculty_roster`) compares the BITS faculty
   directory with Tabulr and posts new faculty under Upstream changes; Apply adds
   them. By hand: `python3 functions-python/faculty.py hyderabad > profs.json`,
   then upload it with the rebuild. The faculty site publishes **no chambers**: edit those in
   Admin → Professor Chambers.
3. **Archive** last term's timetables (Admin → Archive Timetables).
4. **Acad Drives.** Approve new links in Admin → Drive Submissions. The
   `Acad Drives sync` GitHub Action runs every Monday (03:00 IST) and can be run
   by hand from the Actions tab. It needs three repo secrets:
   `ACAD_DRIVES_ENV` (the crawler's `.env`), `ACAD_DRIVES_SERVICE_ACCOUNT` and
   `ACAD_DRIVES_GDRIVE_TOKEN`. The Google OAuth app must be **in production,
   not testing**, or its refresh token expires after 7 days. To run it locally:
   ```bash
   cd scripts/acad-drives && node acad-drive-master.js upload          # read the dry run
   node acad-drive-master.js upload --apply
   ```
   See `scripts/acad-drives/README.md`.

   **Before releasing the file and MCP workers with publication checks**, rebuild
   the index with the updated crawler. In **Acad Drives sync**, run `review-index`,
   check the totals and pending deletions, then run `publish-index` on the same
   revision. These modes skip the Google Drive sync. Verify that both private manifests exist
   and that the published course and file counts look right. The workers refuse
   downloads or text reads when their manifest is unavailable. See the
   [student data access review](student-data-access.md) for release checks.

## During the semester

- **Student features.** [How to pause and restore features](student-feature-controls.md) covers sharing, downloads, submissions and the campus controls for seating, Updates and Degree Audit. A localhost admin session using the normal Firebase configuration can change the live settings.
- **Registration and section availability.** Under **Admin → Student features**, Registration defaults to on. [Shared section availability](section-availability.md) defaults to off per campus. Admins and assigned updaters can prepare results while Registration is closed. Students can refresh every 15 minutes without ERP access. Marks and backups remain saved when results are hidden.

- **Timetable changes.** The Timetable Division posts "Timetable changes-N" PDFs
  on the LMS front page. `poll_upstream` checks every Monday (or now, via **Check now** on Data freshness) and queues them
  under Upstream changes.
  - Press **Review**: `functions-python/changes.py` reads the PDF and judges each row against the
    live timetable (Ready / Check / Already in / Add by hand / Not found). Tick and **Apply**.
    Applying re-reads the PDF and the timetable first, and records each edit on the notice
    (`appliedChanges`). New courses with several sections on one hours line go in by hand in
    Course Management.
  - If the PDF layout changes, `functions-python/test_changes.py` is the check: put the PDFs in
    the repo root as `timetable-changes-N.pdf` and run it with the functions venv.
  - Students' saved timetables pick the change up on next open, with a "What changed" notice.
  - Mark the notice **Done**.
- **Exam seating** (Hyderabad): seating posted on the LMS front page is read by
  `poll_upstream` and appears under Upstream changes with a summary; **Apply**
  writes it (`apply_seating_notice`). Otherwise upload in Admin → Exam Seating.

## Every year

**A new Bulletin.** Upstream changes flags it when it appears at
`bits-goa.ac.in/files/Bulletin/`. Then:

- **Prerequisites:**
  ```bash
  python3 scripts/extract-bulletin-prereqs.py Bulletin.pdf --pages <first>-<last>
  node scripts/apply-bulletin-prereqs.mjs        # dry run, then --apply
  ```
  The page range is the course-description section, which moves every edition.
  AUGSD's requisite CSV goes through `scripts/upload-prerequisites.js`.
- **Minors.** Admin → Minor Programmes. Check the "Needs review" filter.
- **New batch CDCs.** Admin → Branch Groups for first year, Admin → Course Guide for the rest.
  Those edit the chart's `cdcs`: first year for 2026 onwards, later years for 2025 and earlier.
  Where a batch differs, pick **Joined …** at the top of Course Guide: its semesters replace the
  shared ones (`by_batch`: `2024` = that and earlier, `2025`, `2026` = that and later). The 2026
  batch's years 2 to 4 are empty there until departments publish them. `scripts/upload-branch-structure.js` **replaces every branch chart**: use it
  only to rebuild them all from scratch, and read its dry run first.

## The AI assistant server

`workers/tabulr-mcp` lets students use Tabulr from Claude, ChatGPT and other assistants (MCP).
Students connect it themselves with **Connect AI** on My timetables.

- **Data:** it never reads Firestore while answering. Every hour (at :17) it copies what changed
  into R2 (`mcp/*.json`), so a data fix can take an hour or two to reach assistants.
  Signed-in-only data comes through the `mcpData` function in `functions/mcp.js`.
- **Switch it off:** Admin dashboard → Claude and ChatGPT Access. Takes effect within a minute.
- **Limits** per student and for everyone are in `src/limits.js`. The account is on Cloudflare's
  free plan, which all the Workers share.
- **Generator:** it runs the app's own timetable generator, compiled from `tool/mcp_generator.dart`.
  Deploying rebuilds it; deploy after changing the generator in the app.
- **Deploy order:** `scripts/deploy-backend.sh functions-node`, then `acad-drives`, then `tabulr-mcp`.
  `npm test` in `workers/tabulr-mcp` runs its checks.
- **Secrets** are listed at the top of `wrangler.toml`. `MCP_CHECK_SECRET` must match the one in
  Firebase, and `FILE_SECRET` the one in `acad-drives`: change both sides together.

## Costs and upkeep

- **Loading the timetable** reads one document, `campuses/<campus>/catalog/timetable`, instead of
  every course. An admin's app writes it after any timetable change, the first time an admin opens
  the app on that campus. Until then students read every course, which works but costs more reads:
  after an upload, open the app once on each campus.
- **Prerequisites, faculty, branches, minors and exam seating** are each kept as one document too, in
  `bundles/`. `functions/bundles.js` rebuilds one whenever that list's "last changed" marker moves, so
  nothing needs doing after an edit, an upload or a script. If one is missing or behind, students read
  the list row by row: right, but hundreds of reads (`load_shared` with `source: scan` in the logs).
  `node scripts/publish-bundles.mjs` says which are behind; `--apply` publishes them.
- **Repeat visits** depend on the cache headers in `firebase.json`. Files marked `public` are
  re-checked and answered with a short "not changed"; `no-cache` made Firebase send them whole.
- **Backups.** Firestore is backed up daily and each backup is kept 7 days (set 25 Dec 2026; no restore
  tested yet). Check with `gcloud firestore backups schedules list --database="(default)"`. A restore makes
  a new database, and is useless without `ENCRYPTION_SECRET`, which is not in the backup.
- **Downtime alerts.** Google Cloud Monitoring checks the site and both Workers every 5 minutes and emails
  the "Tabulr owner" channel when one stays down. Change that address when you hand over.
- **Firestore reads.** `node scripts/firebase-usage.mjs` shows each day's use. Students stay under the free
  50,000 a day. The Acad Drives scripts keep a copy of their 122,000 file records in R2
  (`tabulr_private/files.ndjson.gz`, `scripts/acad-drives/records.js`) and read only what changed. They
  read everything about once a month, when the copy doesn't add up, and with `--full`. Anything else that
  writes to `acad_drives_files` must set `updatedAt`, or the scripts won't see it until then.
- **Indexes.** `deploy-backend.sh` leaves them out. After editing `firestore.indexes.json`:
  `firebase deploy --only firestore:indexes`.
- **Drives sync.** GitHub sometimes stops the weekly run; `retry-drives-sync.yml` starts it again once.
- **Test browsers.** The image version in `ci.yml` (twice) and `deploy-production.yml` (twice) must match
  `@playwright/test` in `e2e/package.json`.
- **Budget alert.** Set one in Google Cloud Billing; it warns, it does not stop anything.
- **Acad Drives sync:** a green run can still hold errors, so read its last lines.
- **Logs** in the R2 bucket `tabulr-test-logs` are deleted after 90 days by a rule on the bucket. Check it
  with `npx wrangler r2 bucket lifecycle list tabulr-test-logs`.

## Ground rules

- **Every script dry-runs unless given `--apply` or `--commit`.** Read the whole dry run before applying.
- **Fix data at the source**, not in the display.
- **Re-uploading course data never deletes a student's timetable.** Selections
  carry their own section copy. Keep it that way.
- **Maintenance mode** is `maintenance: true` on `reference/app_config`.
  Admins can still write while it is on.

## Access to hand over

Without these, the app keeps running but cannot be updated.

| What | Where | Notes |
|---|---|---|
| Admin role | Firestore `admin_emails/<email>` | Create the doc for each new admin. Lower-case the email. |
| Firebase project `timetable-maker-3c8e0` | Firebase console → Users and permissions | Add the successor as **Owner**. |
| GitHub repo + Actions secrets | `RCR0101/tabulr` | `FIREBASE_OPTIONS_DART`, `FIREBASE_SERVICE_ACCOUNT`, `LOGGER_API_KEY` (see `ENVIRONMENT_SETUP.md`), and the three `ACAD_DRIVES_*` ones above. The successor should edit the `cron` line of both scheduled workflows once, as GitHub emails failures to whoever last did. |
| Domain `tabulr.net` | Registrar + Firebase Hosting | Note the renewal date. |
| Cloudflare: R2 buckets + Workers | Account behind `*.dalmia-aryan.workers.dev` | Source in `workers/`. Move the Workers to a shared account, or add the successor. |
| **`ENCRYPTION_SECRET`** | `cgpa-encryption` Worker secret | **If lost, every student's encrypted CGPA data is unreadable.** Keep a copy somewhere the successor can reach. |
| Google Drive OAuth client | `.env` in `scripts/acad-drives/` | Read-only Drive scope, for the crawler. |
| Service account key | Firebase console → Service accounts | Generate a new one rather than passing a file around. |

Deploys:

- **Web:** push to `main` deploys to preview; run "Deploy Production" to promote it. It refuses
  unless every CI job passed, including the browser tests. Afterwards it opens tabulr.net in two
  browsers, and puts the previous version back if the new one does not start.
  By hand, `firebase hosting:clone timetable-maker-3c8e0:previous timetable-maker-3c8e0:live` puts it
  back too. That copy can expire within a week; after that use Firebase Console → Hosting → release
  history. Rolling back the site does not roll back anything below.
- **Everything else:** `scripts/deploy-backend.sh <name>`, where the name is `rules` (Firestore and
  Storage), `functions-node`, `functions-python`, `acad-drives`, `tabulr-mcp`, `cgpa-encryption` or
  `test-logger`. It only deploys the latest `main`, once CI has passed, and marks what is live with a
  `live/<name>` tag. `scripts/deploy-backend.sh check` lists what is behind; Deploy Production
  shows the same list as warnings. Storage rules have no tests.
- **Order:** open tabs keep running the old app, so rules and Functions must work with both. Loosen
  rules before the web release and tighten them after it.
- The scheduled `poll_upstream` needs the Cloud Scheduler API enabled once.

## Crashes

```sh
node --env-file=<file with the CLOUDFLARE_R2_* keys> scripts/crashes.mjs --days 2
```

Lists each crash with its version, page, Dart lines and what the student did just before, and the
share of visits that crashed per version. It needs `gh` signed in: CI keeps the source maps that
decode a release for 90 days. A build made on your own machine has no maps there.

"Watch crashes" runs the same check twice a day and fails when the newest version crashes on
more than 3% of visits, or on more than 1% and twice as often as the one before. GitHub emails whoever last edited
its schedule.

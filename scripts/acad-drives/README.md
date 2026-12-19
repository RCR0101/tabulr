# Acad Drives sync

Copies students' Google Drive folders into R2 and records every file in Firestore
(`acad_drives_files`). It then builds what the app reads, all on R2:
`tabulr_meta/acad-drives-index.json` (every course with its file and drive counts) and one
shard per course, `tabulr_meta/acad-drives/files/<CODE>.json`, holding its files and drive links.
Opening a course is one CDN read; the app never queries `acad_drives_files` except for bookmarks.

```bash
cd scripts/acad-drives && npm ci
node classify.js                         # resource-type self-check, no network
node --test build-index.test.js match.test.js   # index builder and course matching, no network
node acad-drive-master.js upload         # dry run: lists every file it would upload (+)
node acad-drive-master.js upload --apply # sync new files, then rebuild the index
```

**Every command is a dry run unless you pass `--apply`.** That includes `purge-*` and `full-sync`.
Read the dry run first: it is the approval step.

## Where drives come from

The registry is the `acad_drives_sources` collection. It is admin-only, so contributors'
links stay out of this public repo. Each doc has `{name, driveLink, contributor, courseCode?, pins?, disabled?}`.

- **New drives:** students submit a link in the app. An admin approves it in
  Admin → Drive submissions, which writes the source doc. The next `upload --apply` syncs it.
- **`courseCode`** is the drive's course when a file's own path names none (see below).
- **`pins`** (`{"<folder path>": "CODE"}`) put everything under a folder in one course, above any
  other rule. Set them with `pin`, not by hand.
- **`disabled: true`** skips a drive without deleting what it already synced.
- **Sources with `driveLink: "NA"`** are local folders under `downloads/<name>/`
  (or `$DOWNLOADS_DIR/<name>/`).

## Resource types

`classify.js` gives every file a `resource_type`:

```
pyq · solutions · lectures · notes · books · assignments · handout · other
```

It adds `exam` (midsem / compre / quiz / test) and `year` where the path says so. It reads the file
name first, then its folders, nearest first.

Papers and solutions also get the term they were set in, the way the paper prints it:
`acad_year` (the start year, 2022 for 2022-23) and `semester` (1, 2 or `summer`). The app shows
"2022-23 · Sem 2" and falls back to the bare `year`. A nearer bare year that falls outside the
term wins, so an old paper kept in a new drive's term folder is not redated.

`enrich.js` reads page one of a course's papers and proposes exam, term and "is this a paper at
all" from the printed header, with a local vision model (Ollama) for scans. It is a dry run;
`enrich-eval/` holds hand labels for CS F211 and a scorer.

After changing it:

```bash
node acad-drive-master.js reclassify > /tmp/reclassify.txt   # every change, uncapped
node acad-drive-master.js reclassify --apply   # rebuilds the index and shards itself
```

## Corrections from the app

An admin can fix one file from its menu in Acad Drives (**Edit tags**): type, exam, year, semester,
courses and free tags. That writes `acad_drives_overrides/<file id>`, and `build-index` lays it over
the crawler's values, so `reclassify` and `rescore` never undo it. The admin sees the change at once;
students see it after the next index build. Deleting the doc puts the crawler's values back. To fix a
whole folder, use `pin` instead.

## Course matching

`match.js` decides each file's course; the crawl and `rescore` both call it. The most trusted
signal anywhere in the path wins, and within a level the shallowest folder that names exactly one
course:

1. **a pin** on the folder;
2. **a course code** in a folder or file name, however it is spaced (`CS F211`, `csf211`, `BIOF 213`, `CHE+C431`);
3. **a course name**: a `courses_master` title (cut-down titles like `DISCR STRUC FOR COMP SCI` match
   word prefixes, but only for current F/G courses), `reference/course_aliases`, `nicknames.json`,
   title initials (`DBS`, and with a numeral `PC-IV`, `OC1`), or a name **learned** from the drives:
   a folder called `CS F211 - Data Structures and Algorithms` teaches that name;
4. **a short form in context**: a folder such as `PE`, `VnC` or `Micro bio` that abbreviates exactly
   one course among those its parent folders allow, namely the CDCs of a semester folder (`3-2`, `2nd year`)
   across every branch, or every DEL/HUEL under a `DELs`/`HUELs` folder. Folders only, never file
   names. The branch structures come from `reference/branches/data`;
5. **the drive**: its `courseCode`, else a code or name in the drive's name.

Before matching, the matcher grades every name on the folders whose code is known. A title,
initials or learned name that points to a different course there gets dropped. An alias or
nickname stays in use, and `rescore` lists it for you to fix. Two codes count as one course if
`duplicate_courses` pairs them, or if they share a number and title (CS F303 / IS F303). A
file is filed under all of them when the index is built, so editing `duplicate_courses` needs
only `build-index`.

```bash
node acad-drive-master.js eval-matcher            # accuracy: right / wrong / unclassified, read-only
node acad-drive-master.js rescore > rescore.txt   # every course change, then the phrases to fix
node acad-drive-master.js rescore --apply
node acad-drive-master.js pin "Mech Drive" "3-1/AMP" "ME F315"           # dry run: what moves
node acad-drive-master.js pin "Mech Drive" "3-1/AMP" "ME F315" --apply   # none removes a pin
```

`eval-matcher` hides every code in the 39k files whose path names one. It learns names from half
the drives and checks how often the other half still lands on the right course. Run it before
and after any change to `match.js`. On 2026-11-30 the old score-based matcher got 53.3% right
and 11.8% wrong, against 60.6% and 3.0% for this one. Of what it left unclassified, 63% was
folders that name nothing but the code, which can't be recovered without it. On 2026-12-15 the
context tier raised it to 62.0% right at the same 2.8% wrong, and placed 461 of the 1,558 files
stored as unclassified (141 without it).

The usual reason a real file stays unclassified is a short form that no folder anywhere pairs
with a code ("SnS", "EIIT", "KRD"). Add it to `nicknames.json`, or pin the folder.

`rescore` never clears a course. A file that no longer matches anything keeps its course and
is listed, so you can pin its folder. It doesn't move R2 objects either: the app builds URLs
from `storagePath`, so the key doesn't need to name the course.

Every command that writes (`upload`, `purge-junk`, `rescore`, `pin`, `reclassify`, `dedup`)
rebuilds the index and shards when run with `--apply`. Only shards whose content changed are
rewritten, so a quiet week writes almost nothing.

To use credentials kept in another folder, without copying them here:

```bash
export SERVICE_ACCOUNT_PATH=…/serviceAccountKey.json GDRIVE_TOKEN_PATH=…/gdrive-token.json DOTENV_CONFIG_PATH=…/.env
node -r dotenv/config acad-drive-master.js upload
```

## Credentials (all gitignored)

| What | Where |
|---|---|
| Firebase Admin | `serviceAccountKey.json` here, or `SERVICE_ACCOUNT_PATH` |
| Drive OAuth token | `gdrive-token.json` here, or `GDRIVE_TOKEN_PATH` |
| R2 | `.env`: `CLOUDFLARE_ACCOUNT_ID`, `CLOUDFLARE_R2_ACCESS_KEY_ID`, `CLOUDFLARE_R2_SECRET_ACCESS_KEY`, `CLOUDFLARE_R2_BUCKET_NAME`, `CLOUDFLARE_R2_ENDPOINT`, `CLOUDFLARE_R2_PUBLIC_URL`, `CLOUDFLARE_R2_CUSTOM_DOMAIN` |
| Google Drive | `.env`: `GOOGLE_DRIVE_CLIENT_ID`, `GOOGLE_DRIVE_CLIENT_SECRET`. The first run asks you to authorise and writes `gdrive-token.json`. |

## Other commands

| Command | What it does |
|---|---|
| `purge-junk` | Deletes code-environment folders (`.venv`, `.git`, `node_modules`, …) and build artefacts. |
| `purge-orphans` | Deletes R2 files under `tabulr_drives/` that no Firestore doc points at. |
| `dedup` | Removes R2 duplicates by content hash. |
| `build-index` | Rebuilds the R2 index and the changed course shards; deletes shards of courses that no longer exist. |

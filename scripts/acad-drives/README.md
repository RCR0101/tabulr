# Acad Drives sync

Copies students' Google Drive folders into R2 and records every file in Firestore
(`acad_drives_files`). It then builds what the app reads, all on R2:
`tabulr_meta/acad-drives-index.json` (every course with its file and drive counts) and one
shard per course, `tabulr_meta/acad-drives/files/<CODE>.json`, holding its files and drive links.
Opening a course is one CDN read; the app never queries `acad_drives_files` except for bookmarks.

```bash
cd scripts/acad-drives && npm ci
node classify.js                         # resource-type self-check, no network
node --test *.test.js                    # everything offline, no network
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

To read what a file's name doesn't say, see [Reading pages](#reading-pages).

After changing `classify.js`:

```bash
node acad-drive-master.js reclassify > /tmp/reclassify.txt   # every change, uncapped
node acad-drive-master.js reclassify --apply   # rebuilds the index and shards itself
```

## Reading pages

`enrich.js` runs on a Mac with Ollama. It reads page one of papers, solutions, "other" files and files
with no course, and proposes the exam, the term and what the file really is. Printed headers are read
first; the local vision model gets everything else.

```bash
node -r dotenv/config enrich.js --all --firestore           # dry run; only files not read before
node -r dotenv/config enrich.js --all --firestore --apply   # then build-index to publish
node -r dotenv/config enrich.js --all --firestore --redo --no-model --sample 300   # check the filing, no model
node -r dotenv/config enrich.js --handouts                  # learn course topics from handouts, no model
node -r dotenv/config enrich.js --papers                    # and from papers and slides in folders with a code
node -r dotenv/config enrich.js --unsorted --firestore --pick   # place files with no course
```

Each part is one file in `enrich/` and can be changed or tested alone:

| File | Job | Needs |
|---|---|---|
| `page-rules.js` | exam, term and collection from a page's words | nothing |
| `course.js` | the course a page names, folder votes, the filing score | nothing |
| `topics.js` | the courses whose handouts and papers read most like a page | nothing |
| `decide.js` | what should change on the file | nothing |
| `model.js` | prompts and what answers mean; `ask` is passed in | Ollama, only in `ask` |
| `files.js` | R2 downloads, page text and pictures | R2, poppler |
| `store.js` | saved answers and the review list | disk |
| `run.js` | the steps in order, with all of the above passed in | nothing |

`node --test enrich.test.js` covers whole runs with made-up pages and answers.

- **Courses are only suggested, never changed.** `enrich-review-<date>.csv` lists files whose page names
  another course (`renumbered` when it is an old or new code, often the same course), and unsorted files with a suggestion: the page's own code, else what the rest of the
  folder says, else the five closest courses by topic (one, if `--pick` lets the model choose).
  The run ends with a `pin` command for each folder whose files agree.
- **Two scores need no hand labels.** Codes printed on pages show how well files are filed, by
  department. Hiding those codes shows how often the topic shortlist would have
  found the course. Half the pages that print a code teach it; only the other half test it.
- `enrich-answers.jsonl` keeps every page and raw answer, so a stopped run resumes and a rule change
  replays in seconds. A new prompt or model asks again. `enrich-handouts.jsonl` keeps what handouts say.
- **Speed.** Files are fetched and read 12 at a time, so runs without the model are limited by the
  download. With the model, its answers (about 4 s each) are nearly all the time. Tried and
  dropped on 2026-12-23: sending the instructions as a system message with one field fewer. It was no
  faster, and it filled in terms the page doesn't print.
- A file holding papers from several terms is a collection and gets no term.
- `enrich-eval/` holds hand labels for CS F211 and a scorer. Rerun it after changing the prompt.

## Placing files by what they say

`courses.js` learns every course's words from the files in `enrich-library.jsonl` whose folder prints a
course code, then reads the files with no course, and the ones filed only by a folder's name.

```
node -r dotenv/config library.js --scans         # read scans and photos first (macOS text recognition, no model)
node -r dotenv/config courses.js --vectors       # optional: read passages for meaning too (needs Ollama and qwen3-embedding:0.6b)
node -r dotenv/config courses.js --check         # score it on drives it has not seen; add --fold 1 to 4 for others
node -r dotenv/config courses.js                 # write enrich-review-places-<date>.csv
```

- It writes nothing online. Each sure suggestion comes with a `pin` command to run after a look.
- A code printed on at least half of a folder's files wins. It counts as sure when the words point to the same
  course, or when 3 or more files print it and the folder's own name doesn't give the course it is filed under.
- Otherwise the whole folder votes, because one file alone is right only about half the time. "Sure" then needs 5
  or more files that mostly agree. Check these by eye: a new course can look like the one it replaced.
- The same course under its old or new number (EEE F111, EEE U111) is not reported.
- A file in a folder of mixed courses gets a pin of its own, so its neighbours stay where they are.
- Marks and student lists never teach it.
- `enrich/passage.js` picks the 220 words of a file that say most about its subject, skipping covers and lines many
  courses share. The meaning model reads only that passage. `--words-only` leaves it out, to compare scores.
- `enrich/learn.js` is the learner. It takes text and gives probabilities, with no files or network.

## Searching inside files, and private files

`library.js` reads the text of every file up to 10 MB once, into `enrich-library.jsonl` (gitignored: it holds
students' names). Stop and rerun it freely; it only reads what it hasn't.

```
node -r dotenv/config library.js                      # read what is new
node library.js --privacy                             # list files with student IDs, marks or contacts
node -r dotenv/config library.js --words              # one word list per course, for search in the app
node -r dotenv/config library.js --publish            # what would be uploaded; add --apply to upload
```

Files on the privacy list are left out of both uploads. The list only points at files; a person decides
what to hide. The app reads `tabulr_meta/acad-drives/words/<course>.json` when someone searches inside a
course, and the MCP Worker's `read_file` reads `tabulr_meta/acad-drives/text/<file id>.txt`. The weekly
sync doesn't make either, so new files are found by name until this is run again.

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
   Short forms mean what the drive's branch means by them (`BRANCH_WORDS`): `CN` is ECE F343 in an ECE
   drive and CS F303 in a CS one, and `F244 MnI` in a Maths drive is MATH F244. Full names still win;
4. **a short form in context**: a folder such as `PE`, `VnC` or `Micro bio` that abbreviates exactly
   one course among those its parent folders allow, namely the CDCs of a semester folder (`3-2`, `2nd year`)
   across every branch, or every DEL/HUEL under a `DELs`/`HUELs` folder. Folders only, never file
   names. The branch structures come from `reference/branches/data`;
5. **the drive**: its `courseCode`, else a code or name in the drive's name. If the drive is given
   to one course, this beats a guess from a file name.

A short form in a file's own name (`DSA-L24.pdf`) is right about 7 times in 10, so it never files
anything: `match()` returns it as `guess` and `review-courses` lists it.

**Renumbered courses.** `renumbered.json` maps old codes to a batch's new ones (`MATH F112` is `MATH U102`
from 2026). A name takes the new code if the nearest folder with a year, else the drive, says 2026-27 or
later or a 2026 batch, or if the drive's folders mostly print new codes. A bare `2026` doesn't count: it
may be January of 2025-26. Printed codes and pins are never changed. Add a block when a new batch is renumbered.

Before matching, the matcher grades every name on the folders whose code is known. A title,
initials, alias or learned name that points to a different course there gets dropped. A
nickname stays in use, and `rescore` lists it for you to fix. Two codes count as one course if
`duplicate_courses` pairs them, or if they share a number and title (CS F303 / IS F303). A
file is filed under all of them when the index is built, so editing `duplicate_courses` needs
only `build-index`.

```bash
node acad-drive-master.js eval-matcher            # accuracy, by rule, and the commonest mistakes, read-only
node acad-drive-master.js review-courses          # a CSV of doubtful files: same file elsewhere, or only a guess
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
stored as unclassified (141 without it). On 2026-12-23, over a larger set, splitting run-together
codes (`ECEEEEINSTR F243`, `CS F37677`) took it from 78.6% to 79.7% right and 2.5% to 2.1% wrong, and
placed 425 of the 1,560 stored as unclassified.

Hiding codes says little about the 19,000 files whose path has none. For those, codes printed on their
pages are the test. On 2026-12-23, reading short forms by the drive's branch took 269 unseen pages of
that kind from 71% to 84% right and 6% to 3% wrong. `rescore --apply` ran that day: 2,481 records moved.
Later that day, new-batch codes, dropped aliases and file-name guesses took the hidden-code check
to 80.2% right and 1.4% wrong; those rules have not been applied to stored files.

`enrich.js --papers` added 4,705 pages to the 3,414 handouts. On 374 pages from drives it had not learned from, with
code and title hidden, the right course came first 52% of the time (44% before) and in the top five 76% (66%).

The usual reason a real file stays unclassified is a short form that no folder anywhere pairs
with a code ("SnS", "EIIT", "KRD"). Add it to `nicknames.json`, or pin the folder.

`rescore` never clears a course. A file that no longer matches anything keeps its course and
is listed, so you can pin its folder. It doesn't move R2 objects either: the app builds URLs
from `storagePath`, so the key doesn't need to name the course.

The file records are read from a copy in R2 plus what changed since, so a command costs a few
hundred Firestore reads, not 122,000 (`records.js`). `--full` reads them all again. Writes to a
record go through `stamped()`; a test fails on one that doesn't.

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

## Taking down a private file

`node library.js --hide --apply`, then `node acad-drive-master.js build-index --apply`.
The first marks the files, so the app and the database rules stop showing them.
The second also tells both Workers which stored files and texts to refuse
(`tabulr_private/blocked.json`), so old links stop working too, and deletes the files' text.
A copy of a hidden file counts as hidden. The acad-drives Worker opens no file at all
without that list, so never delete it.

Course word lists keep a hidden file's words until `library.js --words`, then `--publish --apply`.
After `--unhide`, run `--publish --apply` as well to put the text back.

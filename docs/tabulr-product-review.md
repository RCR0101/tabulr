# Tabulr product review

**Recommendation** — Make Tabulr the place where a BITS student can see what a decision will do to their week before committing to it. Start with a full lab at registration. A student should be able to type three words, see exactly what has to move, and keep control of the change.

This is a review of revision `6d484fc` using local fixtures, Flutter widget runs and rendered screens. The priorities below are product judgments. There are no usage figures or student interviews behind them.

## Implementation notes

The observations below describe the earlier revision. The following changes are now in the working tree.

| Start here | Try it | Expected result |
| --- | --- | --- |
| Palette in a timetable | `dbms p1 full` | Select a repair, review Before and After, then use **Use this week**. Escape returns to search. Undo reverses the whole change. |
| Palette outside the editor | `@ morning`, `compare Plan A and Plan B` | Look up a saved plan or compare two named weeks on the same campus. |
| Course search | `lics`, `dbms prereq`, `pyq dbms`, `dbms pyq` | Search the shared nickname index and open the relevant course section or paper collection. Account access still applies. |
| Planning | `free thu 2pm`, `my 8ams`, `next exam`, `huel fits` | See class times and listed exams or open the appropriate elective pool. The editor passes its live selection to Electives. |
| Appearance | `Theme: Tabulr` | Switch to the light or dark Tabulr palette. Existing theme choices are preserved. |

### MCP examples

These are tool arguments for the local fixture. An assistant can use a single Tabulr link in `sections` or substitute `savedPlan` for the entire array when saved-plan access is enabled.

```json
{
  "course": "DBMS",
  "sections": ["DBMS L1", "DBMS P1", "OOP L1", "OOP P3", "LICS L1", "LICS T2"],
  "unavailable": ["P1"],
  "maxAdditionalChanges": 2
}
```

- Call `swap_section` with the object above. Removing `unavailable` and `maxAdditionalChanges` restores direct mode. Adding `"locked": ["OOP"]` returns zero options and an unlock suggestion. The suggestion comes from an independent search. Applying it needs a new request.
- Call `check_timetable` with `{"savedPlan":"Plan A","compareSaved":"Plan B"}` to compare, or with `sections`, `friends`, `duration: 2`, `from` and `before` to find common weekday study windows. Dates use YYYY-MM-DD in India and exclude the end date. The maximum window is 31 days. Personal events, holidays, exam days and cancellations need separate checks.
- For `generate_timetables`, `blockedLabs: ["T 7","T 8","T 9","T 10","T 11","T 12"]` excludes Tuesday practicals from 2 PM onward. Use `blockedTimes` for all class types. Slot 1 is 8 AM. `protectLunch` expresses a preference, `requireLunch` excludes noon to 2 PM and `maxCredits` uses the plan’s credit basis.
- `plan_minor` and `study_together` are prompts that guide a client through multiple tools. Offering history cannot confirm that a course will run. `change_history: "unavailable"` means there is no verified update record.
- Keep `clash_free` separate from `draft`. Two different picks of one type require clarification. Incomplete plans can be imported as drafts. A link opens a copy for review. The assistant has no authority to overwrite a saved plan or reserve a seat.

On the Hyderabad sample, the local median of 60 warm calls was 0.43 ms for direct lookup and 3.70 ms for repair. Their JSON results were 544 and 8,108 bytes respectively. A regular check fell from 2,540 to 1,980 bytes with `compact: true`. These measurements exclude network, assistant, Worker startup and snapshot loading costs. The same controlled schedule was exercised under all three campus clocks. Real campus registration data and student usability sessions remain rollout checks.

Run `dart run tool/course_nicknames.dart` after editing the shared nickname data. From `workers/tabulr-mcp`, `npm test` compiles the Dart planner before running the Worker tests. In the project root, `PREVIEW=1 flutter test` enables the optional preview tests too.

## The case that should drive the first release

Consider a student who says **“DBMS P1 full”**. I used the [Hyderabad sample](../workers/tabulr-mcp/test/fixtures/hyderabad-mini.json) for first semester 2026–27 with DBMS L1/P1, OOP L1/P3 and Logic in Computer Science L1/T2. The plan starts with 11 units and no class or exam overlaps. The student supplies the information that P1 is full. The sample has no seat inventory.

| Where the student asks | What happened locally | What Tabulr should do |
| --- | --- | --- |
| Command palette | Database Systems came first. A simulated signed-in student also got past papers. | Offer **Replace DBMS P1** in the open plan. If no plan is open, let the student pick one containing P1. |
| MCP `swap_section` | Zero direct fits. P2 overlaps OOP P3 on Thursday. P3 overlaps Logic L1 on Tuesday. | Keep the direct answer and offer the smallest additional change that works. |
| Flutter Quick Replace engine | Three valid plans. All move DBMS to P2 and OOP to P1, P2 or P5. Locking OOP leaves zero. | Use these exact choices in both entry points. Explain which lock blocks progress. |

OOP P1 keeps the original occupied hours and exchanges the two labs. P2 frees Tuesday afternoon and adds a Monday lab. P5 also frees Tuesday afternoon and extends Friday to 3 pm. Both labs change instructors in every option. Two midsems still fall on 7 October at different times. A green check alone would hide nearly everything a student has to decide.

The first response can be that short. **“DBMS P2 fits if you move OOP to Tuesday. Your hours stay the same. Both labs change instructors.”** Follow with **Compare 3 options**. If OOP is locked, show the two conflicting meetings and offer to unlock OOP. Never silently relax a lock.

## 1. Make the palette reliable enough to use without looking

The [palette](../lib/widgets/command_palette.dart) already has context commands, recents, shortcuts, guide search, saved plans, course aliases and keyboard navigation. Keep its local speed and the existing `>`, `?` and `@` shortcuts.

### Fix the first result

| Probe | Observed in the widget | Acceptance test |
| --- | --- | --- |
| `@ morning` | The seeded plan appeared under Recent and vanished under `@`. | A recent item stays searchable under its original scope. Two plans with identical names remain distinct. |
| `dbms pyq` and `pyq dbms` | In the signed-in test the first query ranked the course above papers. The reverse order returned no results. | Both put the DBMS paper collection first. Press Enter in the test and assert the course and file filter. Guests retain their access rules. |
| `lics` | The palette missed a seeded Logic in Computer Science course. MCP resolved CS F214. | Resolve the same course for the same campus and term. Show choices for genuinely ambiguous names. |
| `dbms prereq` | First result opened the generic course page. Past papers also matched when signed in. | On phones select Prerequisites. On a wide screen reveal and focus that section. |
| `dbms p1 full` | The queried section and problem vanished after course matching. | In the editor, carry course, section and reason into Quick Replace. Never offer a blind edit. |

Three implementation details explain much of this.

1. Recents currently replace the category and deduplicate by display label. Keep a stable identifier such as `plan/<id>` or `course/<campus>/<code>/papers`. Treat recent use as a ranking signal and a display group. Re-resolve only still-visible entries. Separate accounts and campuses, and rebuild dynamic course entries from IDs. Use one effective scope for the chip, prefix and Tab key.
2. Course matching narrows to eight candidates, discards the original scores, then scores the display strings again. An alias can inject the entire query into both the course and papers keywords. Parse action words and section IDs separately, match the remaining words in either order, then rank once. Prefer exact code plus action, unambiguous nickname plus action, course, keyword and finally fuzzy text. Avoid matching a short acronym as scattered letters across an entire FAQ answer. Break ties deterministically.
3. The [Worker](../workers/tabulr-mcp/src/names.js) uses [a richer nickname list](../scripts/acad-drives/nicknames.json). Generate a reviewed Flutter lookup from the same data. Preserve context, multiple codes, branch and title matching. A raw nickname-to-code map can give the wrong campus result. Run a shared set of example queries through both implementations.

### Make successful searches shorter

- **Empty search** should show the active plan, two or three relevant actions and recents. Keep the full index searchable. Put individual themes behind Appearance until the student types a theme name. Preserve existing screen and tool visibility checks.
- **Named results** should land on the item. Faculty and minors currently depend on session caches and open generic pages. Route faculty to [PersonScreen](../lib/screens/person_screen.dart) with the editor link. Focus the matched minor by ID. On a cold search, load only the relevant index on demand, show progress or retry, and retain the highlighted item by ID when results arrive.
- **Useful answers** can appear without a route change. Try `free thu 2`, `next exam`, `m3 prereq` and `my 8ams`. Spell out the interpretation of ambiguous times, the plan and any missing data. For a plain course query, show the course first and expose actions on that result. Avoid multiplying every course into six rows.
- **Edits** use Enter to review, then an explicit Apply action. Escape returns to the query. Keep Tab for scope. Do the expensive repair work only after a specific selection. Preserve undo and reject a stale preview if the active plan changes.

Use the existing [editor commands](../lib/screens/home_screen.dart), [selection link](../lib/models/timetable_selection_link.dart) and [Quick Replace view](../lib/widgets/quick_replace_view.dart). The first useful change is to let Quick Replace accept a preselected course and unavailable section. A second planner inside the palette would add upkeep. Ordinary searches should work without a connected assistant or a server call per keystroke.

## 2. Give MCP the planner's strongest abilities

The [Worker](../workers/tabulr-mcp/src/index.js) already exposes 18 tools, three prompts and a [timetable view](../workers/tabulr-mcp/src/view.js). It supports saved plans with permission, pasted links, friends, course history, degree progress, exams and study material. The following changes make those features work together.

### First, separate overlap checks from plan validity

In the sample, `check_timetable` with DBMS L1, P1 **and** P2 returned `clash_free: true`, no incomplete entries, a registration row with both practicals and an import link. Flutter's [add check](../lib/services/core/clash_detector.dart) permits one section per type. L1 alone also returns clash-free, correctly flags a missing practical and still offers a link.

Keep `clash_free` specific to overlaps. Add explicit duplicate-type, missing-type, missing-data and invalid-section results alongside it. Deduplicate identical picks. For two different practicals ask which to keep before generating a registration list or actionable import. A partial week can remain a clearly labelled draft. Apply the same validation to pasted links and proposed changes. Avoid implying that the registrar has verified eligibility or an available seat.

### Then extend the existing swap workflow

- Preserve the current direct mode. Add an optional repair mode with a target course, unavailable section IDs, locked courses and a bounded number of additional changes. Accept existing picks or a Tabulr link. A named saved plan must respect the existing opt-in, campus, semester and ambiguity checks.
- Reuse [TimetableRepairService](../lib/services/core/timetable_repair_service.dart) through the [Dart-to-JS bridge](../tool/mcp_generator.dart). First isolate the clash calculation from campus-specific message formatting. The clash detector imports CampusService, which pulls in Firestore and preferences. Keep the computation pure and pass campus information explicitly. Preserve the existing search bounds and report when the search stops early.
- Return the requested change, other necessary changes, reasons, instructor changes, gained or lost free time, exam warnings, and a complete validated option link. Distinguish “no direct fit” from “no solution found within two extra moves.” Do not claim a lock is necessary to release without testing that relaxation.
- Show the same options in chat and in the editor. The current tool groups equal-time sections and links only the first one. Let a student choose a specific instructor and verify the link contains that exact section. Include a compact text equivalent for clients without a visual view.
- Keep the final change in Tabulr. Initially use the existing import-as-copy path. A later **Review changes to this plan** flow can compare the source revision with the open plan, revalidate against the current catalogue and apply once through [sectionShuffle](../lib/services/core/timetable_editor_controller.dart). That method assumes checked inputs and handles caps and undo. Never pass it unchecked assistant data.

### What I would build next

| Priority | Student request | What to reuse and what to add |
| --- | --- | --- |
| Next | “Compare these plans. Which gives me fewer gaps and keeps my professor?” | Reuse [WeekShape and WeekWish](../lib/services/core/week_options.dart). Return changed sections and a few facts for the student's stated preferences. Allow a tie. Keep friend free-time comparison separate. |
| Next | “No Tuesday labs after 2, at most 20 units, keep lunch free if possible.” | Expose the [existing Dart constraints](../lib/models/timetable_constraints.dart) for lab avoidance, specific slots, load and lunch through the bridge. Mark preferences and requirements separately. Lab avoidance is currently a penalty. Add explicit enforcement before promising a hard exclusion. Preserve units versus credit hours. |
| Next | “Did the revised timetable break Plan A?” | Pair [saved plan checks](../workers/tabulr-mcp/src/planning.js) with [change history](../workers/tabulr-mcp/src/changes.js). Show the affected classes first, then offer a checked repair. Include campus, term, snapshot version and update time. Distinguish an unavailable history from a verified absence of changes. |
| Later | “Which DEL fits, counts toward my minor and unlocks something next term?” | Combine elective fit, prerequisites, minor groups, degree progress and past offerings. Start with a prompt that composes existing tools. Show confirmed rules separately from historical likelihood and unknown future offerings. |
| Later | “Find a two-hour study slot for us before the DBMS midsem.” | Extend existing group free time with duration and date constraints, using shared plans. Show common times and link to relevant papers. Mark cancellations, holidays or personal events as unknown when absent from the data. |

Keep replies economical. The three-course local check used 2,526 bytes of JSON before the Worker envelope. Omitting only the duplicate Markdown registration table would reduce it to 1,966 bytes in this sample. Offer a compact comparison result and retain full registration detail on demand. Test text-only clients before changing defaults. The current view reads JSON from text, so a second full copy would waste space.

## 3. Give Tabulr a recognizable default

**The most distinctive screen is the week while a student is moving a class.** The [mark](../lib/widgets/common/tabulr_mark.dart), [miniature week](../lib/widgets/week_print.dart), [day selector](../lib/widgets/day_tiles.dart) and [drag targets](../lib/widgets/timetable/timetable_ghosts.dart) already share a visual idea. A small group of tiles can be the logo, a real schedule, a selection or a proposed change. Keep that connection precise.

| Keep | Change |
| --- | --- |
| Lowercase wordmark, Space Grotesk headings, Inter for text and tabular numbers for times | Replace the palette's prominent lightning badge and duplicated title with a compact search row. Use the mark once where identity helps, especially in chat or a shared plan. |
| The existing four primary workspaces and named themes | Give new users a Tabulr light/dark default built around the mark's cobalt, quiet neutral surfaces and a restrained grid. The current default is GitHub. Keep explicit existing choices and avoid silently migrating them. |
| Real miniature weeks on saved plans, courses and suggestions | Carry the same geometry into palette previews, assistant results and exports. Use a shared course-to-colour assignment across the compared plans. Flutter and chat currently allocate by encounter order independently. |
| Matching tiles for a class across the week | In comparison mode mute unchanged classes, fill moved classes, hatch freed hours and give clashes a symbol plus text. Keep weekday order and time scale fixed through a comparison. Always say what moved in words. |
| Fast keyboard flow | On a 390-pixel phone with the keyboard simulated, the last scope was cut off and a single result appeared again in the footer between desktop key hints. Fold filters behind one scope control, remove hardware hints on touch, and use the space for the selected answer. |

**Use tiles for time and choice.** Keep long lists, paper titles and prerequisite explanations typographically quiet. In the generator, replace an unexplained “Fit 90%” as the main verdict with a concrete trade-off such as “Friday free · two 8 am starts.” Let students inspect the score if useful. In the palette, show a preview only when it adds a fact. An ordinary “Open settings” row needs no second copy.

Test recognition with the logo covered. Can students identify the same plan in the library, in a chat response and in a shared preview? Can they describe both changes without relying on colour? Those are stronger design checks than another theme count.

## Delivery order and evidence

1. **Correctness first.** Add regression tests for recent scope, duplicate labels, both orders of the papers query, the LICS alias and duplicate practicals. Assert the selected destination and exact picks, beyond checking that a row exists.
2. **Ship one complete in-app journey.** Prefill Quick Replace from the palette and reuse its results. Test an edited plan, a guest, a cold catalogue, a locked course, a stale preview and one-step undo. Check 320 and 390 pixel widths with the keyboard, large text and reduced motion.
3. **Bring that journey to MCP.** Run the same input through Flutter and the compiled Worker. Expect three repairs in this fixture, zero with OOP locked, no dropped sections, correct links and identical warnings. Add Pilani and Goa cases before rollout. Measure response time and size against the direct path.
4. **Extend the design to the next decisions.** Compare plans and handle official updates before expanding the tool list. In a short usability test, ask students to find papers, recover from a full lab and explain what changed. Track first-choice success, time to a correct preview, accidental edits and ability to name the other moved class. Record aggregate outcomes without storing raw student queries or plan contents.

**Checks run** — 86 Worker tests using the existing compiled generator and 21 existing Flutter tests covering the palette, repairs and week options passed. Temporary local probes tested both guest and mocked signed-in search, the three repairs and the locked case. The bundled web build was older than the checked-out source. UI findings use Flutter renders and widget tests. Production accounts, live enrolment data, connected assistant clients and the entire app test suite were outside this review.

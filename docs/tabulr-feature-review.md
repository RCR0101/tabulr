# Tabulr feature inventory and evaluation

**Lead with registration and timetable repair.** A student who finds a full lab has seconds to answer three questions. What still fits? Which other classes would move? Can I undo the change? Tabulr can answer all three in one workflow. That is the clearest reason to choose it before registration. The strongest reason to return is seeing how the same courses affect exams, prerequisites and the next semester.

This review covers the local 2.5.191 working tree for Pilani, Goa and Hyderabad. It draws on the Flutter app, its rendered screens, the MCP Worker, automated tests and a local search benchmark. It does not establish which changes are live, how often students use them, or how the service performs under registration traffic.

## What works particularly well

**A full lab is a better demonstration than an empty grid.** In the Hyderabad test case, DBMS P1 fills up. Both other practicals clash. Tabulr finds three alternatives by moving DBMS to P2 and changing the OOP lab. One option retains the same occupied hours. Locking OOP removes those options. The student can preview the two changes and undo them together. This is a concrete advantage over simply listing free sections. [Editor scenario](../test/widgets/timetable_editor_behaviour_test.dart) · [Repair service](../lib/services/core/timetable_repair_service.dart)

**The product remembers how the student recognises a week.** A class stays the same colour when a new class competes for its swatch. Section changes, saved plans, the calendar and PNG exports can carry the same assignment. Manual picks still work. A comparison uses a shared palette so the same course can be followed across both sides. [Colour tests](../test/widgets/course_palette_test.dart)

**Recovery fits the stakes.** A rehearsal, a reversible edit, a named checkpoint and a recoverable draft give students several ways to try a risky change. The remaining challenge is showing which copy is current when the connection or device changes. [Sync tests](../test/services/student_plan_sync_test.dart)

## Feature inventory

### Timetables and registration

| Feature | What students can do | Important detail |
| --- | --- | --- |
| Plan library | Create, rename, duplicate, reorder, compare, archive and set a default week. Inspect credits, gaps and a miniature grid. | Past terms remain available as records. |
| Starting a week | Start blank, try a branch sample, add compulsory courses for an odd or even term, or import a plan. | Branch, batch, campus and credit basis affect the choices. |
| Editor | Add and switch lectures, tutorials and practicals. Preview alternatives on the grid. Tap an empty hour to find a fit. Undo and redo edits. | Class clashes, exam clashes, incomplete selections and load limits are separate checks. |
| Week layouts | Switch between a week grid, day rows, agenda and phone day view. Set density, fit and visible details. | Phone layout can differ from desktop. |
| Course colours | Give each course a distinct swatch. Retain existing colours on addition, choose a custom swatch or reset it. | A new course uses a free colour if its preferred one is occupied. Busy weeks can use extra shades. |
| Generation | Specify courses, schedule limits and instructor preferences. Review ranked options, why they rank and constraints that could be relaxed. | Hours to avoid are preferences in the app. MCP blocked times are exclusions. |
| Stats and Trim to Fit | Inspect gaps, free days, daily load, exams and possible section moves. Protect essential courses while reducing excess load. | A preferred week depends on what the student values. |
| Registration | Copy section details, mark Selected or Full, show remaining sections, rehearse up to two closures and review backups. | Selected locks a section in Tabulr. Students still register through the official portal. |
| Quick Replace | Try a direct swap or a repair involving other sections. Review the before and after weeks, apply the changes and undo them together. | Search is bounded. A failed search does not prove that no timetable exists. |
| Comparison | Inspect changed sections, times, instructors and impact on the week. View two grids side by side with unchanged classes faded. | Comparing a pair can use different colours from viewing one plan alone. |
| Versions and recovery | Name checkpoints, recover a draft or a copy, review catalogue changes and retrieve deleted or conflicted plans. | Each timetable keeps eight named checkpoints. Automatic backups and deleted copies stay on the device. |

### Degree, grades and course discovery

| Feature | What students can do | Important detail |
| --- | --- | --- |
| Profile and curriculum | Set campus, student ID, batch, branch and dual-degree details. Inspect requirements by term. | The curriculum and the current offering list answer different questions. |
| Course catalogue | Search by code, title, topic or nickname. Open a course for prerequisite groups, what it unlocks, offering history and instructors. | A historical offering is evidence of a pattern, never a guarantee. |
| Degree audit | Check cleared and outstanding core requirements and elective progress against the academic record. | Results depend on the recorded courses and applicable branch rules. |
| Semester planner | Arrange courses across terms, review workload, remaining core coverage, repeats and prerequisite warnings. | Earlier planned courses are assumed passed. Same-term courses can satisfy co-requisites. |
| Electives and minors | Explore discipline, humanities and open electives, star and compare a shortlist, find combinations that fit and inspect minor requirements. | A timetable fit alone cannot establish eligibility. |
| SGPA and CGPA | Import a performance sheet, use timetable courses or enter grades. Track repeats and plot semester and cumulative results. | Grade records and plans serve different purposes. |
| Target CGPA | Model grades this term, next semester’s SGPA and possible retakes. | Verify retake eligibility separately. |

### Week, exams and campus

| Feature | What students can do | Important detail |
| --- | --- | --- |
| Calendar | Combine the selected week with exams, holidays, deadlines, meetings and personal events. Hide an individual cancelled class. | A dated cancellation leaves the recurring timetable intact. |
| Exam seating | Look up rooms using the default timetable and profile ID, or enter courses and an ID. Refresh published assignments. | A missing room needs verification with the department. |
| Free Time and study groups | Combine schedules or availability links, find a shared window, save group references and send a proposed time. | Reopening a group checks access again. Links can expire or be revoked. |
| Faculty | Browse teaching schedules, courses, contacts and chamber details where available. | A gap in the teaching schedule does not confirm office availability. |
| Updates | Follow course posts, inspect sources, confirm, flag or correct information. | Access depends on a supported campus account. Treat student reports separately from official notices. |
| Acad Drives | Find past papers, slides, notes and solutions. Bookmark, download, export a ZIP or submit a Drive link. | Coverage and file access vary. |
| Help and operations | Open page guides, tours, Academic Rules, the handbook, service checks and issue reporting. | A failed reachability check may reflect an access or connection problem. |
| Administration | Maintain campus data, course and prerequisite records, programmes, calendars, seating, faculty, submissions and issue reports. | These tools are restricted to maintainers. |

### Sharing, access and identity

| Feature | What students can do | Important detail |
| --- | --- | --- |
| Import and export | Import a share code, link, text or .tt backup. On web, recognise section codes from a screenshot. Export PNG, .tt and ICS or use a calendar subscription. | Check OCR matches. An ICS download is a snapshot. Subscription changes depend on refresh. |
| Sharing | Send a full plan copy or an availability-only snapshot. Hide days, choose an expiry of 24 hours, 7 days or 30 days, and manage full weeks, availability and calendar links across devices. | Availability omits course names and rooms. Hidden days appear busy. |
| Account sync | Resume saved weeks, drafts, checkpoints, registration marks, semester plans, week preferences and study groups on another device. | Use the same account and campus. Guest work stays local. |
| Offline access | Keep an opt-in read-only web snapshot of classes, rooms and published exams. Review pending writes and conflicts when back online. | The snapshot can be seen by others using that browser. Personal events and individual cancellations are excluded. |
| Command palette | Pin frequent results, revisit recent plans, search help and run context actions. Try `dbms p1 full`, `free thu 2pm`, `next exam`, `huel fits` and `@ morning`. | The active plan, sign-in state and search scope affect results. |
| Appearance | Choose from 17 themes with light, dark and system modes. Use paired course colours and preview themes on a miniature week. | Large plans have distinct shades, though similar shades can still be hard to distinguish. |
| Take Lite | Type `take lite` for a campus scene, a minute away or a playful class animation. | Pilani, Goa and Hyderabad have different landmarks. Reduced-motion support keeps the experience optional. |

### AI assistant and MCP

The [Worker](../workers/tabulr-mcp/src/index.js) declares **18 tools and five prompts**. A compatible client can show an interactive week. Saved-plan access requires opt-in. Suggested schedules open for review. The assistant cannot register a student or overwrite a saved week. Degree progress uses completed courses, without reading grades.

| Student goal | Tools |
| --- | --- |
| Find and understand courses | `search_courses`, `get_sections`, `get_prerequisites`, `course_history`, `find_professor` |
| Build, inspect or repair a week | `generate_timetables`, `check_timetable`, `swap_section`, `my_timetables` |
| Plan a degree | `core_courses`, `degree_progress`, `list_electives`, `minor_requirements` |
| Prepare for class and exams | `academic_calendar`, `exam_seating`, `find_past_papers`, `read_file` |
| Check usage | `usage_left` |

The prompts cover semester planning, exam preparation, minor planning, group study and choosing an elective. A text-only client should still explain affected sections and provide a link to the proposed plan. A scanned document may have no extractable text.

## Product assessment

| Area | Assessment | What I would change |
| --- | --- | --- |
| Registration and repair | Strongest workflow. The phone view gives Selected, Full and Test closure separate meanings. | When a section shows “No backup found”, explain the most useful blocker and let the student test one change without losing a lock. |
| Design and navigation | The miniature week, course stripes and before-and-after grids are a recognisable visual language. Two icon menus and a secondary toolbar compete for space on the phone editor. | Keep Register visible. Give the menus distinct purposes and test whether first-time users can find recovery and preferences. |
| Search and MCP | High value for students who know the vocabulary. Compact queries can start a full repair. | Show examples relevant to the current screen. Ask for a branch or course code when multiple departments teach the same title. |
| Degree planning | Strong individual tools. A future-term list still requires work to turn into a week with sections. | Offer “Build this semester” when offerings are published. Carry the list into generation and explain unavailable, ineligible or uncertain choices separately. |
| Trust and recovery | Checkpoints, concurrent drafts and scope-aware sync are valuable. It is possible to save a week built on stale source data. | Show catalogue age, status of the user’s save and the source of seat information separately at registration. |
| Everyday usefulness | Calendar, resources and seating make the app useful after registration. | Test the route from a class to its next exam, room and relevant paper. Keep it in the context of that course. |
| Accessibility | Strong theme coverage with contrast and colour separation tests. Dense controls and 10+ course weeks need human verification. | Test larger text, keyboard navigation and colour-vision differences on an actual phone. Keep the course code visible in every layout. |

### What the search benchmark actually says

The [benchmark](../tool/palette_benchmark.dart) now separates ambiguous titles from ten specific typo queries. The shortlist found the intended first result for all ten in a local run. See the [timings and fixture change](flutter-library-review.md#2-search-the-catalogue) before comparing runs.

For `fluid mecanics`, CE F231, CHE F212 and ME F212 all match the title. A department qualifier can distinguish them. The benchmark also checks `ce fluid mecanics` and the longer title `fluid mecanics and machines` independently.

## What to prioritise next

| Priority | Change | How to tell whether it worked |
| --- | --- | --- |
| P0 | Put campus, term and last verified catalogue update beside Registration. Separate “plan saved” from “data checked”. | On a slow or offline connection, a student can identify the last verified data and explain what must be checked on the portal. |
| P0 | Explain an unsuccessful repair. Name the blocking lock, exam, missing section or search limit when known. | With OOP locked, the student can explain why DBMS P1 cannot be repaired and rehearse an alternative without editing the saved week. |
| P1 | Carry a planned semester into generation. | Every planned course reaches the generator or has a visible reason for exclusion. The original plan survives cancellation. |
| P1 | Improve command discovery and ambiguous results. | Test course codes, nicknames, misspellings and multi-department titles separately. Track wrong-course openings alongside time to the first useful action. |
| P1 | Test recovery across two devices and a connection loss with real students. | An interrupted edit can be found and recovered without overwriting a newer saved copy. Students can identify which data remains local. |
| P2 | Refine recurring tasks and polish the existing identity. | Measure whether students can open a relevant paper from an exam and distinguish courses in a dense week without relying on colour alone. |

**Before expanding the navigation or adding more themes, measure the journeys above.** Run a small study on all three campuses with both new and returning students. Give each person a phone, a timetable with a full practical, a locked section and an interrupted save. Record completion without help, elapsed time, wrong-plan changes and whether they can explain what was saved. A wrong-plan overwrite or a mistaken belief that Tabulr booked a seat should block rollout of that workflow.

## Evidence and limits

The local verification run passed 1,961 Flutter tests and 97 MCP tests. Flutter analysis reported no issues. The suite covers collision handling, additions beyond ten courses, undo and redo, serialisation and the real editor callback. These checks cover regressions. Ease of use still needs student observation.

The inventory follows the [workspace registry](../lib/widgets/app_workspaces.dart), [handbook](../lib/utils/guide_content.dart), [registration screen](../lib/screens/registration_screen.dart), [semester forecast](../lib/services/core/semester_forecast.dart), [sync implementation](../lib/services/data/student_plan_sync.dart) and [student tools notes](student-tools.md). The [earlier review](tabulr-product-review.md) records the historical baseline. Several of its suggestions are now implemented.

The evaluation is a product judgement based on local evidence. No production analytics, live campus data checks, new device performance runs or student interviews were used. The proposed priorities and release checks are recommendations.

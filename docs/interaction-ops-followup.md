# Campus and administration follow-up

The [first pass](interaction-ops.md) identified six priority problems and seven additional layout or feedback issues. The follow-up ran 38 flows on each of three Tabulr surfaces. All 114 passed without framework assertions, layout overflows or missed taps. The [454 captures](../build/interaction-audit/ops-after/) include intermediate states. The surfaces were light 360 × 740, light 320 × 640 at 135% text, and dark 1030 × 710. These are Flutter widget renders with synthetic records. The checks did not use a live account, download a file, send a report, edit Firebase or deploy functions.

## Repairs

| Original location | Outcome |
| --- | --- |
| `lib/widgets/admin/archive_section.dart:61`, `functions/admin.js:704` | Nonconsecutive years and a rollover beyond four digits fail before the archive can run. The form defaults to the current term when known. The [invalid state](../build/interaction-audit/ops-after/archive_year_large.png) disables the action. The [confirmation](../build/interaction-audit/ops-after/archive_confirm_large.png) describes undated timetables, read-only access, and whether a rerun keeps the current term open. |
| `lib/screens/admin/prerequisites_management_screen.dart:433` | Each requirement keeps its remove button beside its heading, with its type on the next line. The fixture checks [two alternatives on requirement 10](../build/interaction-audit/ops-after/prereqsDense_tenth_large.png), [one remaining](../build/interaction-audit/ops-after/prereqsDense_removed_large.png), then [removal of the group](../build/interaction-audit/ops-after/prereqsDense_last_large.png). |
| `lib/screens/admin/course_management_screen.dart:635,763` | [Exam dates and times](../build/interaction-audit/ops-after/course_section_large.png) and [section ID and type](../build/interaction-audit/ops-after/course_fields_large.png) stack on narrow layouts. Existing dates outside the default picker range can open. |
| `lib/widgets/admin/timetable_upload_section.dart:154` | The [replacement warning and campus count](../build/interaction-audit/ops-after/upload_diff_large.png) stay above the comparison. Parser errors appear first. [Samples expand](../build/interaction-audit/ops-after/upload_expandedDiff_large.png) and the override gets its own row. |
| `lib/screens/service_status_screen.dart:125` | The retry callback returns void. The regression test verifies completion, progress on a second attempt and return to a timestamped result after unavailable checks. |
| `lib/widgets/acad_drives/file_info_dialog.dart:8` | [File details](../build/interaction-audit/ops-after/filename_long_large.png) use a short heading, selectable filename and scaled metadata labels. Long filenames scroll with the tag editor, report reasons and zip progress details. |
| `lib/screens/calendar_screen.dart:725,946`, `lib/widgets/calendar/calendar_day_tabs.dart:69` | Sync moves to [Week options](../build/interaction-audit/ops-after/agenda_menu_desktop.png) at constrained widths. [Today fits and banners coexist with “No classes”](../build/interaction-audit/ops-after/agenda_start_large.png). |
| `lib/screens/admin/branch_group_management_screen.dart:491` | [Branch count sits below the group name](../build/interaction-audit/ops-after/branch_start_large.png). Course titles yield space to the course code and remove action. |
| `lib/screens/admin/courses_master_management_screen.dart:320`, `lib/screens/admin/exam_seating_management_screen.dart:85`, `lib/screens/admin/minor_management_screen.dart:575` | [Course type](../build/interaction-audit/ops-after/master_editor_large.png) gets its own row. [Student count](../build/interaction-audit/ops-after/seating_room_large.png) has a persistent label. [Group name and required count](../build/interaction-audit/ops-after/minors_group_large.png) can stack. |
| `lib/widgets/common/app_dialog.dart:471`, `lib/widgets/common/app_button.dart:85` | Checked the shared action layout with [Approve selected](../build/interaction-audit/ops-after/queue_confirm_large.png), [Update draft](../build/interaction-audit/ops-after/calendar_edit_large.png), [Send report](../build/interaction-audit/ops-after/updates_flag_large.png) and [Retry 15 files](../build/interaction-audit/ops-after/drive_zip_large.png). |
| `lib/screens/exam_seating_screen.dart:754` | [Unmatched lookup](../build/interaction-audit/ops-after/exam_missing_large.png) identifies the searched ID and course count above the form. Editing the ID removes the previous result. |

## Original uncovered modal locations

The paths and lines below refer to the pre-change inventory. **Direct** means a production widget rendered with local data. **Copy** means the generator copied the screen or handler under build to replace a live dependency. **Trigger** marks entry through a test-only call to an existing handler. These distinctions matter because a generated copy does not produce a line hit in the original file. The links show selected enlarged-text frames. Every listed dialog rendered in the three sizes.

| Original file and line | Entry and observed state |
| --- | --- |
| `lib/screens/admin/academic_calendar_management_screen.dart:94` | Copy · [edit event](../build/interaction-audit/ops-after/calendar_edit_large.png), update draft and attempt a campus change |
| `lib/screens/admin/academic_calendar_management_screen.dart:345` | Copy · [event date picker](../build/interaction-audit/ops-after/calendar_picker_large.png) |
| `lib/screens/admin/branch_group_management_screen.dart:102` | Copy · [group deletion](../build/interaction-audit/ops-after/branch_delete_large.png) from the menu |
| `lib/screens/admin/branch_group_management_screen.dart:119` | Copy · [new group name](../build/interaction-audit/ops-after/branch_input_large.png) |
| `lib/screens/admin/branch_group_management_screen.dart:186` | Copy · [add branch](../build/interaction-audit/ops-after/branch_branch_large.png) |
| `lib/screens/admin/course_management_screen.dart:137` | Direct · select Joined 2026 onwards and [make a separate timetable](../build/interaction-audit/ops-after/semesterCourses_confirm_large.png) |
| `lib/screens/admin/course_management_screen.dart:641` | Direct · [exam date](../build/interaction-audit/ops-after/course_date_large.png) |
| `lib/screens/admin/drive_submissions_screen.dart:448` | Direct · [approval name](../build/interaction-audit/ops-after/queue_name_large.png) with a shorter public-name label |
| `lib/screens/admin/duplicate_courses_management_screen.dart:71` | Copy, trigger · add an equivalent, then [unsaved changes](../build/interaction-audit/ops-after/duplicates_discard_large.png) |
| `lib/screens/admin/exam_seating_management_screen.dart:50` | Copy · [new exam and two rooms](../build/interaction-audit/ops-after/seating_rooms_large.png) |
| `lib/screens/admin/exam_seating_management_screen.dart:239` | Copy, trigger · open an existing exam and [delete prompt](../build/interaction-audit/ops-after/removeSeating_delete_large.png) |
| `lib/screens/admin/minor_management_screen.dart:300` | Copy, trigger · [published minor deletion](../build/interaction-audit/ops-after/removeMinor_delete_large.png) |
| `lib/screens/admin/prerequisites_management_screen.dart:116` | Copy, trigger · [delete prerequisites](../build/interaction-audit/ops-after/removePrereq_delete_large.png) |
| `lib/screens/admin/professor_management_screen.dart:59` | Copy · [new professor](../build/interaction-audit/ops-after/professor_editor_large.png) |
| `lib/screens/admin/professor_management_screen.dart:144` | Copy, trigger · existing professor and [explicit Delete action](../build/interaction-audit/ops-after/removeProf_delete_large.png) |
| `lib/screens/admin_screen.dart:172` | Copy · [dashboard action with 31 codes](../build/interaction-audit/ops-after/todo_codes_large.png) in a minimal host |
| `lib/screens/calendar_screen.dart:133` | Copy, trigger · [Monday clash](../build/interaction-audit/ops-after/week_clash_large.png) |
| `lib/screens/calendar_screen.dart:202` | Copy, trigger · [student ID](../build/interaction-audit/ops-after/week_student_large.png) |
| `lib/screens/calendar_screen.dart:618` | Copy, trigger · [timetable picker](../build/interaction-audit/ops-after/week_picker_large.png) |
| `lib/screens/calendar_screen.dart:1092` | Copy, trigger · [day menu](../build/interaction-audit/ops-after/week_day_large.png) |
| `lib/screens/calendar_screen.dart:1121` | Copy, trigger · [slot cancellation actions](../build/interaction-audit/ops-after/week_slot_large.png) |
| `lib/screens/calendar_screen.dart:1179` | Copy, trigger · [class details](../build/interaction-audit/ops-after/week_detail_large.png) |
| `lib/screens/course_announcements_screen.dart:423` | Direct · author menu and [delete announcement](../build/interaction-audit/ops-after/ownPost_confirm_large.png) |
| `lib/screens/exam_seating_screen.dart:341` | Copy, trigger · [import course from a saved timetable](../build/interaction-audit/ops-after/exam_import_large.png) |
| `lib/widgets/acad_drives/drive_download.dart:43` | Copy · [zip progress](../build/interaction-audit/ops-after/progress_progress_large.png) and cancellation with token retrieval suspended |
| `lib/widgets/acad_tag_editor.dart:31` | Direct · [long filename and stacked choices](../build/interaction-audit/ops-after/tag_long_large.png), then [course picker](../build/interaction-audit/ops-after/tag_picker_large.png) |
| `lib/widgets/academic_calendar_list.dart:23` | Direct from copied calendar · [empty academic dates](../build/interaction-audit/ops-after/week_dates_large.png) |
| `lib/widgets/admin/semester_dates_section.dart:100` | Copy, trigger · [semester start picker](../build/interaction-audit/ops-after/semester_picker_large.png) with local defaults |
| `lib/widgets/admin/switch_section.dart:83` | Direct · [registration pause confirmation](../build/interaction-audit/ops-after/switch_confirm_large.png) |
| `lib/widgets/admin/timetable_changes_review.dart:270` | Direct from copied notices · [PDF snippet](../build/interaction-audit/ops-after/notices_source_large.png) |
| `lib/widgets/admin/timetable_upload_section.dart:170` | Copy, trigger · [three-campus comparison](../build/interaction-audit/ops-after/upload_diff_large.png) |
| `lib/widgets/admin/upstream_notices_panel.dart:36` | Copy · [roster application prompt](../build/interaction-audit/ops-after/notices_confirm_large.png) |
| `lib/widgets/admin/upstream_notices_panel.dart:56` | Copy · [synthetic spelling matches](../build/interaction-audit/ops-after/notices_spelling_large.png) after a stubbed response |
| `lib/widgets/admin/upstream_notices_panel.dart:99` | Copy · [review changes](../build/interaction-audit/ops-after/notices_changes_large.png) |
| `lib/widgets/announcements/post_announcement_dialog.dart:87` | Direct · [start time](../build/interaction-audit/ops-after/updates_startTime_large.png) after opening the [date picker](../build/interaction-audit/ops-after/updates_date_large.png) |
| `lib/widgets/announcements/post_announcement_dialog.dart:102` | Direct · [end time](../build/interaction-audit/ops-after/updates_endTime_large.png) after accepting a start time |
| `lib/widgets/calendar/add_event_dialog.dart:252` | Direct from copied calendar · [start time](../build/interaction-audit/ops-after/agenda_startTime_large.png) |
| `lib/widgets/calendar/add_event_dialog.dart:278` | Direct from copied calendar · [end time](../build/interaction-audit/ops-after/agenda_endTime_large.png) |

## Verification and remaining limits

Run from the root with Flutter dependencies installed. The [fixture generator](../tool/interaction_audit/prepare_ops.py) and [template](../tool/interaction_audit/ops_test.dart.in) reproduce local evidence. The runner records errors before failing a flow, so later states can still be diagnosed.

```sh
python3 tool/interaction_audit/prepare_ops.py
dart analyze build/interaction-audit/ops_test.dart
flutter test --no-pub -r expanded --coverage --coverage-path=build/interaction-audit/ops-after.info build/interaction-audit/ops_test.dart
node --test functions/test/*.test.js
```

The targeted Flutter suite passed 26 tests, including [archive and retry](../test/widgets/operations_regression_test.dart), [seating](../test/widgets/exam_seating_stale_results_test.dart) and [calendar](../test/screens/calendar_screen_test.dart). The functions suite passed 60 tests, including [archive validation](../functions/test/archive.test.js). The [integrated run](interaction-followup.md#final-checks) then passed all 61 tests with the availability emulator enabled. The date picker and revised confirmation labels also received focused reruns. The native date picker previously clipped December and hid the selected day number when today was selected. [The academic picker theme](../lib/widgets/common/academic_date_picker.dart) now preserves both on the enlarged-text phone.

The 38 entries above cover modal rendering, including isolated handlers. They do not establish complete gesture-to-backend coverage. Live permission checks, save and delete results, external links, real professor suggestions, web zip creation, OS file selection, parser accuracy, push notifications and real service health remain unverified. The fixture deliberately stops at destructive prompts. Service and settings fallbacks log unavailable dependencies in this environment. Deployment and live archives were outside the audit.

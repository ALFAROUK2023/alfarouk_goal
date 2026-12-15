# Local prebuild source review — 2026-12-15

Scope: current Swift sources, five root tabs, shared task/source navigation,
completion paths, plan references, notifications, persisted workspaces, export
and import format, Xcode metadata and existing regression test definitions.

Issues corrected in this review:

- Shared task links now open lecture preparation, academic work, course and
  Quran source workspaces. Quran records retain access to full editing.
- Home exposes all tasks, beyond its truncated attention preview.
- The old task editor now uses persisted hub focus sessions, rather than a
  second timer. Status completion uses the common completion/reward operation.
- Lecture preparation uses one notification scheduler. Completed preparation
  and reviewed lectures do not schedule redundant reminders.
- A review completed through focus refreshes the open lecture draft without
  overwriting unrelated unsaved edits.
- Changing study-plan inputs invalidates the preview before approval.
- Postponement preserves lecture duration and recalculates the ending time.
- Source learning checkboxes use the same prerequisite validation as the studio.
- Period attendance includes generated ended occurrences, not only stored rows.
- Active-term projections exclude schedules of courses outside that term.
- Legacy club tasks are excluded from task lists and unified progress.
- Recitation is an available editor type, distinct from revision/memorization.

Static results are recorded in VALIDATION.json: Swift grammar, Xcode object/file
references, plist, scheme and assets passed. Additional checks found no duplicate
top-level type names or malformed UTF-8. XCTest definitions are present but were
NOT executed in this Windows environment. No Swift compiler or Apple SDK is
available here; grammar success does not establish type correctness or runtime
correctness. No GitHub workflow or build was started.

Required next validation: compile app and tests with Xcode; execute regression
and UI tests; then physical-device testing of import/export, cross-tab completion,
semester changes, Quran daily generation and recall ratings, focus pause/relaunch,
notification deep links with app lock, and Arabic layout. Confirm backup restore
with the user's real data on a retained copy before relying on the new version.

Known behavioral limits: Quran plan cursors advance forward and do not rewind
automatically after source deletion/undo. Generation occurs when the app opens.
Flexible plans allocate daily minutes rather than exact clock times. Historical
plan completion uses current source state, with that limitation labelled in UI.
Recall/mastery are self-assessments. Widgets, Live Activities, speech grading and
automatic weekly coaching are not implemented. These are not claimed as tested
or included capabilities. Earlier university/home/Quran upgrade notes also apply.


Update 0.5.1: completing or undoing a plan source now recalculates its cursor from contiguous completed verse ranges. An unfinished earlier range blocks later coverage from skipping it. Undoing a finished plan reactivates it; an intentionally paused unfinished plan remains paused. Source deletion still does not automatically reconcile progress.

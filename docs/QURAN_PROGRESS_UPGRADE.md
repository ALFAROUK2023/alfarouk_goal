# Local Quran and progress upgrade — 0.5.0

Quran plans select an exact ordered verse range, daily quantity, type and weekdays.
Opening home or reactivating the app prepares the day's source in quran_records;
its existing task projection supplies home, focus and analytics without copying a
second activity. Unfinished plan work blocks another daily range. Completion from
home, focus or the Quran source advances the same plan atomically and only once.
Completed plans stop. Existing imported records remain available unchanged.

Recitation records are excluded from memorization/revision summaries. Verse-level
self-testing, explicit ratings, errors, similarities, notes and bookmarks live in
quranWorkspaceV1. A revealed verse and nonzero rating are required to record a
test. Saving notes does not change recall ratings. Review intervals are explicit
1/1/3/7/14/30 days; due reviews appear on home with source links and notifications.
The Madinah reader resumes the saved page. No automatic speech recognition or
claim of objectively verified memorization is provided.

Progress derives separate source metrics for tasks, attendance, preparation,
study, learning and Quran. Week/month filters use scheduled dates for work and
finish dates for focus sessions. Current-state mastery and historical limitations
are labelled. Focus minutes are reported separately from completion. Daily plan
references do not create another achievement. Overdue sources link back to their
editors; reflections and plan approval reuse the existing home workflow.

Plan generation runs when the app is opened, not through an iOS background job.
Deleting or undoing a completed source does not automatically rewind its plan;
plan progress is forward-only. Completion of recitation is not a recall test.
No synthetic unified mastery percentage is shown. Missing or deleted sources do
not count as completed plan items. A complete historical snapshot engine and
automated weekly coaching are not included.

Windows validation covers Swift grammar, Xcode references, scheme/plist and assets.
Regression tests were added for range bounds, recall intervals, recitation
separation and cross-screen completion idempotency. They require Xcode to run;
this local change has not been compiled or tested on an iPhone. No GitHub build
or upload was requested or performed.


Update 0.5.1: completing or undoing a plan source now recalculates its cursor from contiguous completed verse ranges. An unfinished earlier range blocks later coverage from skipping it. Undoing a finished plan reactivates it; an intentionally paused unfinished plan remains paused. Source deletion still does not automatically reconcile progress.

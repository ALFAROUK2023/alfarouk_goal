# Local home and learning upgrade — 0.4.0

The home dashboard projects tasks, lecture preparation/review, exam study blocks,
learning units and review cards from their existing sources. A daily plan stores
activity references and minute budgets, never duplicate tasks or lessons.

Learning uses stable item IDs through the original hierarchy. Moving a lesson
within its collection retains its progress; deleting it cannot complete another
lesson that occupies its former array index. Linked specialization materials
reuse the original course lessons and their completion state.

Reading completion updates the original independentLearning data. Understanding,
application, self-testing and confidence remain explicit self-assessments.
Goals derive progress from the same units. Cards use manual recall ratings with
1/3/7/14/30-day intervals. Notes, application evidence and shared files are linked
to their source lesson. Session time does not grant mastery or attendance.

Focus sessions persist their timer and notes. Completion and session history are
committed together; retrying cannot add a second completed session. Deleted
sources can still have their focus history saved without completing a substitute.
Preparation checklists and card recall ratings require their own source UI.

Plans preview the flexible work that fits the user's available minutes. Fixed
appointments retain their dates. This is a daily minute budget, not an automatic
time-of-day scheduling engine. Reflections and session history share the same
dashboard. Notification links open the source activity after the app lock.

Validation on Windows checks Swift grammar, project references, plist, scheme
and assets. Regression XCTest cases are included but have not been executed for
this upgrade. Swift type checking, simulator behavior and physical iPhone testing
remain unverified until a macOS/Xcode build. No GitHub build or upload was made.
No widget or Live Activity extension is included.

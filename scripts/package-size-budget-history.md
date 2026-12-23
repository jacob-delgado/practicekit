# Package-size budget history

One row per change to `scripts/package-size-budgets.txt`: what moved, from
what to what, and why. The budgets file says why each number is that number
now; this file says how it got there.

| Date | Directory | Change | Why |
| --- | --- | --- | --- |
| 2026-12-03 | App/UITests | default 12 → 30 cohesive | The tuner made it 13: one UI test file per screen, as App/CLAUDE.md asks, plus the shared helpers. A cohesive ceiling, since every file has the same job. |
| 2026-12-09 | Packages/PracticeKit/Tests/JournalTests | default 12 → 13 | The practice week's tests left the journal day's suite for one of their own, as the package keeps one suite per type. Every file tests one of the journal's types. |
| 2026-12-13 | App/UITests | 30 → 32 cohesive | The test case every suite is (UITestCase.swift), which keeps a failed test's window now that XCTest's own screenshots are off, made it 31 after the waits (Waits.swift) made it 30. Both are shared helpers like the launch fixture and the audit; the ceiling keeps the one file of room it had for the next screen. |
| 2026-12-15 | Packages/PracticeKit/Tests/JournalTests | 13 → default 12 | Backup and restore went before 1.0, and the journal archive's suite with them, leaving 12 files: within the default, so the entry goes. |
| 2026-12-21 | Packages/PracticeKit/Tests/LibraryTests/Problems | default 12 → 13 | How an alert clears only the problem it said (`Optional.dismiss(_:)`, beside the other problems in Sources/Library/Problems) got a suite of its own, as the package keeps one per type or behavior. Every file tests how a problem is said or put right. |
| 2026-12-22 | Packages/PracticeKit/Tests/LibraryTests/Problems | 13 → 14 | What failed in the journal, forgotten as it closes on a failed save and opens again while what failed beside a song stays, got a suite of its own, as the package keeps one per type or behavior. Every file tests how a problem is said or put right. |
| 2026-12-22 | Packages/PracticeKit/Tests/ReportsTests | default 12 → 13 | The days a report counts each session for (the day it began where it began) got a suite of its own, as the package keeps one per type or behavior. Every file tests the report itself, made and as a review reads it; replies and the review window keep their own folders. |
| 2026-12-22 | Packages/PracticeKit/Tests/CoachingTests | default 12 → 13 | Getting better's spans and a goal's practice moved from the app into Coaching, each read by session day, with a suite each, as the package keeps one per type or behavior. Every file tests what Coaching reads of the journal. |
| 2026-12-23 | Packages/PracticeKit/Tests/LibraryTests/Problems | 14 → 15 | A read that waits, unsaid, while the journal updates what it derives (`JournalFailure.updating`) got a suite of its own, as the package keeps one per type or behavior, and JournalProblems' had no room left under the type-length cap. Every file tests how a problem is said or put right. |
| 2026-12-23 | Packages/PracticeKit/Tests/CoachingTests | 13 → 14 | What a session's start reads of its song from the day summaries (where it was left off, how far past full speed it is, a passing step's ladder) got a suite of its own, against what every session before says, as the package keeps one per type or behavior. Every file tests what Coaching reads of the journal. |
| 2026-12-23 | App/Sources/Testing | default 12 → 13 | A helper window that takes key over a field as it begins typing, as AutoFill's suggestions do now and then (`UITestFieldHelper`), got a hook of its own, as each hook the app reads at launch has. Every file is a UI-test hook. |
| 2026-12-23 | App/Sources/Testing | 13 → 14 | Holding an export's mix in hand (UITestExport.swift), for the UI test of Quit meeting an export running, made it 14. Every file is a hook for a part of the app a UI test seeds or holds, so it is one job, one part wider. |

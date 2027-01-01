---
name: ui-tests-local
description: Run PracticeKit's UI tests on this Mac without taking it over - only the touched suites or single tests, one run at a time on the Mac, never on a locked screen, and reading the result bundle before calling a failure flaky. Use before pushing a change a person can see, or when chasing a UI test failure.
---

# UI tests on this Mac

The UI suite holds the screen, keyboard and much of the CPU while it runs,
and the whole suite takes over an hour and a half. CI runs it nightly and on
a `ui-tests`-labeled pull request. Here, run only what the change needs.

## What to run

- **Before a push:** the suites holding new or changed tests, and the
  suites of the screens whose views the branch changed. Not the neighbors,
  and not `AccessibilityAuditUITests` or `LayoutUITests` unless the branch
  changed them or a window's size. A change to the UI tests' shared harness
  (`App/UITests/UITestCase.swift` and its helpers) touches every suite: say
  so and ask before running them all.
- **Chasing a failure:** the single test, as often as each run settles
  something.
- **Anything wider** (a whole suite, neighbors, repeated experiments) is a
  question to the maintainer first, with the reason and the screen time it
  costs.
- Never while an agent is building in the same worktree; and never if the
  person at the Mac hasn't said it is free for UI runs.

## How to run

```sh
just test-ui-only LearnUITests PlanUITests
just test-ui-only TodayUITests/testThePickersDoneWaitsForASongOrSection
```

The recipe builds first, outside the lock, then waits its turn: one UI run
at a time on the Mac, from any clone or worktree (`scripts/with-ui-lock.sh`,
the lock in `/tmp/practicekit-ui-<user id>`), saying whose run it waits for.
It refuses a locked screen (exit 3), keeps the Mac awake, checks the app
settles after launch, and keeps the result bundle in
`tmp/ui-results/<start time>.xcresult`, printed as it starts. A person who
needs the screen for a while runs `just hold-screen`, which holds the lock
until they press Return, or for 45 minutes.

Render previews and run snippets only while no UI run holds the lock
(`scripts/with-ui-lock.sh --status` exits 0): a preview host's crash
dialog over the screen fails the run's tests falsely.

Two runs from one worktree share its build: the second's build replaces
the app and tests the first, still waiting, will run. Start one UI run at
a time from a worktree.

## Reading the result

- Report "passed, failed and skipped of N, in these suites", read from the
  bundle: `xcrun xcresulttool get test-results summary --path <bundle>`.
  Give each skip's reason (some tests skip on CI's 1024-point display, some
  on the date).
- Before calling a failure flaky or the Mac's fault, read the bundle: the
  failure's message and crash log, and the window shots a test named
  (`App/CLAUDE.md`, *When a UI test fails*). A failure whose window shot
  shows a crash dialog over the app is false; ask the person to dismiss
  it, never dismiss it yourself.
- **Open only window shots a test named** (`app.windows.firstMatch
  .screenshot()` or an element's). XCTest's own failure screenshots and
  screen recordings capture the whole screen, other apps and chats
  included: delete an export's other files unopened. Nothing from a local
  bundle is committed.
- "Failed to activate application (current state: Running Background)"
  means the screen locked during the run. A permission dialog over the run:
  read its text and ask the person; never click it.
- Before blaming the environment, measure: `top -l 1 -o cpu`, and `sample`
  the app if it stalls. A stray app over the run is traced with `log show`
  and `ps -o lstart` before suspecting an agent.
- For a focus or key-order bug, log the order with `NSLog` and run the
  single test before redesigning the view.
- For a query that finds nothing, put the window's element tree in the
  failure (`XCTFail(app.windows.firstMatch.debugDescription)`; `print`
  isn't kept) before guessing at the query.
- Local and CI differ (macOS 27.0.x's SwiftData, the 1024-point display,
  slower keys while a song plays, a release-candidate toolchain that
  diagnoses more, so a local green build doesn't prove CI's):
  `App/CLAUDE.md`, *Writing one*, and the journal's guide
  (`Packages/PracticeKit/Sources/Journal/CLAUDE.md`) say how to write a
  test that holds on both. A local pass is not CI's; CI's run is the judge.

## Cleanup

Delete a result bundle once read, and check `df -h /` before a long run:
bundles and fixture libraries fill a disk fast.

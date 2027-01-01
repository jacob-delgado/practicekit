---
name: nightly-red
description: Fix a red nightly run on PracticeKit's main - find the failing tests, read the result bundle's pictures and logs before calling anything flaky, reproduce with one UI run, fix red first, and merge naming the run. Use when main's nightly CI run failed, before merging anything else.
---

# Fix a red nightly

Root CLAUDE.md: a red nightly run is fixed before anything else merges.
A retry that also failed is a failure; one that passed is a warning in
the run's summary, worth reading but not a red run.

## 1. Find what failed

```sh
gh run list --event schedule --limit 3          # the runs, newest first
gh run view <run> --json jobs --jq '.jobs[] | select(.conclusion=="failure") | .name'
gh run view <run> --log-failed | grep -A3 -E 'Failing tests:|failureText'
```

Note the commit it ran on and the last green nightly's; `git log
<green>..<red> --oneline` lists what came in between.

## 2. Read the evidence before naming a cause

Download the run's artifacts into a new folder under `tmp/`:
`gh run download <run> --dir tmp/nightly-<date>/`. In the result bundle:

- the failure's screenshots (open only window shots; a full-screen
  capture holds the person's desktop);
- the activity log around the failing step, with timestamps;
- hang samples (the `ui-hang-samples-<shard>-attempt-<n>` artifact).

"Flaky" is a conclusion the evidence has to support: what else was
happening at that moment (the app's own logs, AppKit's, the window
server's)? CI's runners run an older macOS than a developer's Mac, on a
1024-point, 1x display; `App/CLAUDE.md` names the differences where they
matter.

## 3. Reproduce, then fix red first

- A branch from `main` in its own worktree (skill `land-batch`).
- Reproduce with the one test, through the UI lock (skill
  `ui-tests-local`): `just test-ui-only <Suite>/<test>`. Where the cause
  is timing, move the test to the moment the evidence shows (a pause,
  never committed) and watch it fail the same way.
- Fix whichever is wrong, the app or the test. A test-only fix says in its
  commit why the app is right.
- Run the test's suite and the suites sharing its helpers, then the gate.

## 4. Merge

One small pull request, reviewed like any other. Merge it when green and
current; later merges pass the red run with `NIGHTLY_CAUSE_FIXED=<run id>`
(skill `land-batch`), naming the fixing commit. The next nightly confirms.

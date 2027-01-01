---
name: land-batch
description: Take a batch of PracticeKit work from plan to merged - worktrees and what may run in parallel, the notes a session resumes from, the gate at the tip, one pull request or a gh stack, watching CI, and merging by rebase only when green and current. Use when starting a batch of issues, opening or updating a pull request, or landing one.
---

# Land a batch

A batch is the work of one or more issues that lands as **one pull
request**, with small logical commits inside it. Root `CLAUDE.md` holds the
rules (branch names, Conventional Commits, never on `main`, releases are the
maintainer's); this is the procedure.

## 1. Plan

- File the plan as issues before building (skill `issues`).
- Write the batch table in `tmp/notes-<issue>/batches.md`: batch, issues,
  what it starts after, the files it will change.
- **Parallel only when disjoint.** Two branches that touch the same file,
  or the same section of a shared doc (ARCHITECTURE.md, docs/design.md),
  run one after the other: the one further along merges first, the other
  rebases and resumes. Check with `git diff --name-only origin/main...HEAD`
  in each worktree and the files each plan names; a running batch keeps
  the other unmerged batches' files in `tmp/notes-<issue>/avoid.md`.
- **At most two heavy jobs at once** on one Mac (a full gate, a Release
  build, a UI run): more and each runs slower than in turn.
- Start every piece of work that doesn't depend on an open question before
  asking it, and say which item waits on the answer.

## 2. Notes a session resumes from

Keep them in `tmp/notes-<issue>/` (gitignored), never only in the session
scratchpad, which a restart wipes:

- `RESUME.md`: dated "Now" bullets, newest first: what is running, where,
  what is next, what waits on whom. Update it at every change of state.
- `progress.md`: one line per commit, and each decision with its reason.
- `reviews/` and `fix-list-<round>.md` (skill `review-panel`).

A plan, a decision or a large finding also goes in its issue: notes are a
working copy.

## 3. Worktree

```sh
git worktree add tmp/wt-<slug> -b <type>/<slug> origin/main
cd tmp/wt-<slug> && mise trust && mise install
```

Open it in Xcode's MCP with `XcodeOpenWorkspace` and the worktree's absolute
`PracticeKit.xcodeproj`. For code intelligence in `App/` (the `swift-lsp`
plugin), where `xcode-build-server` is installed: `xcode-build-server config
-project PracticeKit.xcodeproj -scheme PracticeKit`, then one `BuildProject`
through the MCP, whose log it reads.

## 4. Build

- One logical change per commit, red first (root `CLAUDE.md`, *Testing*):
  the failing test, watched failing for the right reason, then the fix.
- Per commit: the red run, the touched unit suites green, the commit hooks.
- **The full gate once, at the batch's tip:** `CI=true just check` (lint,
  unit tests with coverage, the Release build, the scripts' tests), and for
  anything a person can see, the touched screens' UI suites (skill
  `ui-tests-local`). A fault the tip finds is fixed in the commit it belongs
  to.
- **Fold a fix into an earlier commit** without `fixup!` (the commit-msg
  gate refuses it): mark the commit `edit` in `git rebase -i <base>`, where
  `<base>` is `git merge-base HEAD origin/main`, so a fold never also moves
  the branch onto a newer `main` (`GIT_SEQUENCE_EDITOR` with a `sed` that matches the Mac's: `sed -i ''`
  for BSD), change it, `git commit --amend --no-edit`, `GIT_EDITOR=true git
  rebase --continue`. For many fixes: a temporary commit per group, a
  written todo of `pick` and `fixup <temp>` lines, `GIT_SEQUENCE_EDITOR="cp
  <todo>" git rebase -i <base>`, then check `git diff <old head> HEAD`
  is empty. Check each temporary commit happened: a failed one leaves its
  files staged for the next.
- Then the reviews, before the first push (skill `review-panel`).

## 5. Pull request

- Rebase on `origin/main` and gate again if `main` moved.
- If the pre-push hook fails in a worktree with SwiftPM's "unable to read
  tree" (the hook's `GIT_DIR` reaches SwiftPM's own git), resolve the
  packages outside the hook first (`swift package resolve --package-path
  Packages/PracticeKit`, and `Packages/LAME`), then push again.
- **Up to 100 commits, one pull request** (GitHub refuses a rebase merge
  past 100). Past that, or for batches built on unmerged ones, a stack:
  each batch its own pull request, linked bottom to top with `gh stack link
  <pr> <pr> …` (the pinned `gh stack` extension, `just setup`), the top
  labeled `full-ci` (`.claude/rules/ci-cd.md`). Don't add to a stack that
  is about to merge.
- Label it `ui-tests` as it opens only when its screens may differ on CI's
  macOS 27.0.x (`.claude/rules/ci-cd.md`): the journal's rollbacks, or a
  layout near CI's 1024-point window. Say why in the description; never
  out of habit.
- The description says what changed and why, which UI suites ran here with
  their counts (passed, failed, skipped of N), the review rounds, and
  anything left, each with its issue. No `#N` in commit messages; the
  description may link issues.
- A small CI change rides in the next pull request as its own commits,
  unless something must land before it.

## 6. Watch CI

After every push, start a watcher in the background and report each event
as it comes:

```sh
just watch-pr <pr>
```

It watches `ci.yml`'s run of the pull request's head and returns on its
first failed job while the run goes on (exit 11), a new run or attempt
(12), or the run's end (0 green, 10 not, naming the jobs that failed);
13 means ten hours passed with nothing new, 14 that gh failed five
looks in a row (restart it). The other workflows' checks (CodeQL's
workflow scan, dependency review) show in `gh pr checks <pr>`, which
merging reads too. For a failed job, read `gh run view <run>
--log-failed`; for a UI part, the result bundle's crash log and named
window shots before calling it flaky (`App/CLAUDE.md`, *When a UI test
fails*). Fix, push, watch again.

## 7. Merge

Only when the maintainer lets Claude merge, and never a release pull
request (root `CLAUDE.md`, *Releases are the maintainer's*), which the
script refuses:

```sh
just merge-when-green <pr> <full head sha>
```

It merges by rebase once the newest `ci.yml` run at that commit is green
with no check pending, the branch is current with `main` (`behind_by`
must be 0: a stale green once broke `main`) and main's last finished
nightly run allows it; what it checks, passes over and refuses is in its
header. A red nightly whose root cause is fixed on `main` is passed with
`NIGHTLY_CAUSE_FIXED=<run id>`, naming the fixing commit in the report.

Never run it on a stack's pull request; it refuses every one: the bottom is
the base of another open one, and each above it merges into the branch
below. A stack lands whole with `gh stack merge <stack> --rebase`, which
checks none of the above. First check its top is current (`gh api
repos/<owner>/<repo>/compare/main...<top sha> --jq .behind_by` is 0), every
pull request's newest `ci-gate` is green with nothing pending, and the
nightly run allows it. Then watch `main`'s run: `gh run watch <run>
--exit-status`.

While a release waits on the maintainer, the next batches go up as a stack
and merge together after it is published.

## 8. After the merge

- A dated Done/Left comment on each issue the batch worked on, and its box
  on the release's tracker (skill `issues`).
- Remove the worktree: first `XcodeCloseWorkspace` on its project (removing
  a folder Xcode's server still holds hangs the server), then `git worktree
  remove tmp/wt-<slug>`, then Xcode's DerivedData folder for it (the one
  whose `info.plist` `WorkspacePath` names the worktree). If a fresh
  workspace then answers "Missing package product" while older ones build,
  the server is hung: `xcrun mcp-server stop` when no agent is mid-call, and
  reopen.

## Process changes are trials

A change to this procedure to go faster gets a baseline from past runs, a
metric and a decision rule written before it starts, and is kept or dropped
on the numbers. Which reviews a change gets is the maintainer's to change
(skill `review-panel`).

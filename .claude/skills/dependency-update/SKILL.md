---
name: dependency-update
description: Land a dependency update in PracticeKit - Renovate's monthly pull request or a hand bump of a Swift package, an action pin or a mise tool. NOTICE and the bundled licenses follow the pins, spikes keep theirs, the 7-day age rule, what a person must check by hand. Use when a Renovate pull request opens or fails, or before bumping any pin.
---

# Land a dependency update

CONTRIBUTING.md, *Dependencies*, holds the rules: approval for anything new,
the 7-day age and what dates it, a vulnerability fix skipping the wait.
This is the procedure for an update to something already approved.

## 1. Read what moved

`gh pr diff <n>` and `gh pr view <n> --json files`. Sort the pins into:

- **Swift packages** (`Packages/PracticeKit/Package.swift` and
  `Package.resolved`): these ship in the app;
- **action pins** (`.github/`): a commit SHA each, so a moved tag can't
  change them;
- **mise tools** (`mise.toml`) and the mise version CI installs.

Renovate never moves the Xcode pin (`.xcode-version`) or the macOS
runners; both change by hand, in a change of their own.

## 2. Make the tree agree with the pins

- **NOTICE names each shipped package at its pinned version**, and
  `scripts/check-notice.sh` holds it there (`just lint` runs it).
  Renovate doesn't edit NOTICE, so its pull request fails lint until a
  `build(deps):` commit on its branch does.
- **The license copy the app ships follows the new version**
  (`Packages/PracticeKit/ThirdParty/licenses/<package>/LICENSE`). Diff it
  against the tag's own (`gh api repos/<owner>/<repo>/contents/LICENSE?ref=<tag>`).
  A new license, or new bundled code under another one, is a new
  dependency: stop and ask.
- **Spikes keep their pins.** A spike is a frozen record of what was
  measured; restore any `spikes/**` file the update touched
  (`git checkout origin/main -- spikes/...`), as its own commit.
- The branch is Renovate's: add commits, rebase onto `main` when it falls
  behind, never rewrite Renovate's own commit.

## 3. Date each version

`scripts/release-date.sh <owner/repo> <tag>` for each Swift package and
action: exit 0 is an immutable release whose date counts, exit 3 is a date
GitHub can't vouch for, so the 7 days run from the push that first showed
the commit here. Tags may carry a `v` the pin leaves out
(`gh api repos/<owner>/<repo>/tags`). Put the dates in the pull request's
body. The maintainer may decide to merge sooner; record that decision in
the body and in the issue it lands for.

## 4. Say what only a person can check

Unit tests don't run the separation model, play audio or install an
update. For a package a person would notice, add hand checks to the
release's hand-check issue (named in the milestone's tracker):

- **swift-vocal-isolation** (separation): import a song you know; the four
  stems sound as before; the model's first download still asks once.
- **Sparkle** (updates): Check for Updates finds and installs the next
  release.
- **LAME**, **Signalsmith Stretch**: export a mix; slow a song down.

## 5. Land it

CI as usual (skill `land-batch`): green `ci-gate`, current with `main`,
merged by rebase. A vulnerability fix names its advisory in the pull
request's body.

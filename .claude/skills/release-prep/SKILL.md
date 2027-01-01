---
name: release-prep
description: Prepare a PracticeKit release for the maintainer to publish - the release's tracker and milestone, a minor release's follow-ups and nits fixed in its patch, the hand checks, the release pull request's full UI run, and release notes. Use when planning what a release holds, when work or a finding lands on a release, and when a release pull request is getting ready. Claude prepares; the maintainer ships.
---

# Prepare a release

## The boundary

From root `CLAUDE.md`, verbatim:

> **Releases are the maintainer's to publish. Claude prepares, never ships.**
> Claude may write commits that feed a release, but must not, without an
> instruction naming that exact action in the moment, merge a release PR,
> push a `v*` tag or run a release workflow. Claude never creates, reads,
> prints or sets a signing key (the Sparkle EdDSA key, a Developer ID
> certificate) and never approves a release environment.

`just merge-when-green` refuses the release pull request (release-please's
branch, or the `autorelease: pending` label), and the project settings
deny the commands that publish, tag, run a release workflow, or make,
read or set a signing key (CONTRIBUTING.md, *Working with Claude Code*):
a guardrail, not the rule itself. A release pull request's workflow runs
wait for the maintainer's "Approve workflows to run"
(`.claude/rules/ci-cd.md`). Approving them is the same kind of step:
only under an instruction naming that pull request, and only on its
final head, since its full UI run takes over an hour and a half.

## Trackers and milestones

- Each release has a GitHub milestone and a tracker issue labeled
  `area: release`: what it holds as checkboxes, and a *Before it is
  released* list. GitHub's milestones are the source of truth for which
  release holds what; never copy a version number from notes or memory.
- A new issue gets its milestone and a line on that release's tracker as it
  is filed. Tick a box as its pull request merges.
- Before 1.0, a feature that changes stored data goes in a release before
  1.0 and is a breaking change (root `CLAUDE.md`, *Stored data decides what
  comes before 1.0*); a minor release that should carry a number other than
  release-please's gets a `Release-As:` footer on its last commit
  (CONTRIBUTING.md, *Releasing*).

## A minor release's patch

Root `CLAUDE.md`, *A minor release's follow-ups ship in its patch*, is the
rule; this is how to keep it:

- While 0.x.0 is built, each follow-up issue goes in 0.x.1's milestone and
  each nit in a dated comment on 0.x.1's tracker, with `file:line` and the
  fix (skill `review-panel`, *Routing by severity*).
- During the patch, fix every one of them, and any nit the patch's own
  reviews raise, before it ships. A follow-up that would change stored data
  moves to the next minor release's milestone; raise it in the item's
  design before writing code.
- Before the patch's release pull request, sweep: every issue in the
  milestone closed or merged, every nit on the tracker fixed (name the
  commit), nothing deferred without its own issue.

## Before the release pull request merges

- **Hand checks:** each check only a person can make (a keyboard setting,
  a sound on earbuds, a device) goes on the release's tracker as it is
  found, with the steps; the maintainer makes them with Claude on the
  release build before the patch's release pull request merges. A path that
  needs hardware no one has checked is named unverified in the pull
  request.
- **The full UI suite passes** on the release pull request (CI runs it
  there as if labeled `ui-tests`).
- **The nightly run** is green, or its root cause is fixed on `main`.
- **Release notes:** the generated changes list commits; anything a person
  must know (a journal that starts fresh, mixes to make again, a setting
  that moved) is written for them. What someone updating must do first goes
  in `scripts/release/before-you-update/<version>.md`, in the maintainer's
  words: draft it for them to approve.
- **Issues closed by the release:** release-please marks every issue a
  commit message names as closed by the release (why commit messages name
  none: CONTRIBUTING.md, *Commit messages*). After the maintainer
  publishes, reopen any issue the release closed whose work isn't
  finished, with a comment saying what is left.

## Then

Tell the maintainer the release pull request is ready: what it holds, the
hand checks done and left, the UI run's counts, and the notes. The merge,
the tag, the release run and the environment's approval are theirs.

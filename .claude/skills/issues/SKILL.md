---
name: issues
description: Keep PracticeKit's plans, findings and leftovers in GitHub issues - a plan filed as an umbrella with an issue per section, features found filed as enhancement issues, deferred work moved to a new linked issue, and dated Done/Left status comments read before starting and posted after each pull request. Use when a plan forms, when a review or report turns up a feature or leftover, and before and after working on an issue.
---

# Issues

Plans and findings kept only in chat, notes or a scratchpad get lost. The
repository's issues are where the project's state lives.

## Plans

- When a plan forms, file it at once, before its details are settled, and
  fill them in as they come. A big plan is an umbrella issue with one issue
  per section, each linked from the umbrella.
- Draft follow-ups are filed when drafted, not held for a pull request.
- A large finding (an audit, a review's list) goes in the issue's body or
  a comment, not only in a notes file.
- Each new issue gets its milestone and a line on that release's tracker
  (skill `release-prep`).

## Before starting an issue

Read its newest status comment (`gh issue view <N> --comments`) and work
from its *Left* and *Partly done* lists, not the original body. An issue
stays open until a release closes it, so its state says nothing about
progress.

A batch of older findings is triaged against `main` first, each item one of:
fixed (name the commit), obsolete (say what changed), kept (its current
`file:line`), moved to the next minor release (it changes stored data), or
moved into the issue of a screen about to be redesigned.

## After a pull request merges

Post a dated status comment on each issue it worked on, checked against the
code: *Done* (what this pull request did), *Partly done*, *Left*, *Decided
otherwise*.

## What else becomes an issue

- **A feature** anyone suggests, a reviewer or an agent's report included,
  gets its own issue labeled `enhancement`: who suggested it, from which
  review or pull request, and that it waits for the maintainer's go. If an
  open issue already holds it, link that instead.
- **Deferred work:** when a pull request leaves part of what an issue asked
  for, or a decision moves work out, file a new issue holding exactly what's
  left, with the original's labels and a "Deferred from #N" line, and
  comment on the original: `Deferred, <date>: … moved to #M`. A pull
  request's description links the new issue, never "the next pull request".
  Work the maintainer declined gets no issue.
- Small findings in code the branch touches are fixed in the branch, not
  deferred (skill `review-panel`).

## References

Name issues in a pull request's description, never in a commit message:
`scripts/check-commit-message.sh` refuses `#N`, since release-please would
close every issue a commit names (CONTRIBUTING.md, *Commit messages*).

---
name: review-panel
description: Run the adversarial reviews a PracticeKit branch gets before its first push - which reviewer agents review what, how to brief a round, how to weigh and route what they find, and the one check round after the fixes. Use when a branch is built and gated and about to be pushed, when a fix round is done, or when a design, schema or roadmap needs a decision panel.
---

# Review panel

Every pull request is reviewed adversarially **before its first push**, on
the local branch at its gated tip, so CI normally runs once. Every lens
that applies reviews the whole change once; after that, only the fixes are
checked, in one more round at most. Repeated full rounds found less each
time at the cost of a whole panel (the maintainer's decision, 2027-01-01).

## Who reviews what

Each lens is an agent in `.claude/agents/`, named `review-<lens>`. Start
one agent per lens, each fresh, in parallel. Agreement inside one agent
playing several roles is one vote, not several.

| The change | The panel |
| --- | --- |
| anything a person can see | `review-code`, and on its rendered screens `review-hig` and `review-student`; `review-teacher` when it changes how practice is planned, run, marked or measured (steps, goals, the coach, streaks, progress, reports); `review-music` when it changes what the app says, plays or stores musically (notes, chords, keys, scales, tempo and speed, count-ins, tuning, fingerings, theory, mixes for other players), not merely a screen that shows the bar's tempo and key unchanged |
| a refactor with no visible change | `review-code`, `review-cold-start`, and `review-audio` for audio code or `review-code` briefed on data safety for library writes |
| a `fix:` a person can see, inside a refactor | the refactor's panel, plus `review-hig`; plus `review-teacher` and `review-music` by the triggers in the first row |
| the journal's stored shape, or its reads | add `review-data-engineer` and `review-dba` |
| audio, the click, the tuner, export rendering | add `review-audio` |
| a file format, a big design, the roadmap's order | `review-architect` and `review-code` as the principal engineer, independently |
| docs, instruction files, module boundaries | add `review-cold-start` |

A large branch splits `review-code` by commit ranges, run in parallel, so it
is reviewed as closely as a small one.

## Before briefing

- Gate the tip first (`CI=true just check`, the touched UI suites: skill
  `ui-tests-local`). A reviewer judging a red branch wastes a round.
- Render every changed screen at the tip with Xcode's `RenderPreview`: light
  and dark, with the yellow and graphite accents where color carries
  meaning, at each width a decision names (the smallest window, a narrow
  pane, CI's 1024-point display). Save them in
  `tmp/notes-<issue>/renders/<round>/` with an `index.md` saying what each
  shows and what changed.

## The brief

One brief file per round, `tmp/notes-<issue>/reviews/<round>-brief.md`,
shared by every lens. Each agent already knows its questions and
`reviewer-rules.md` (severity, format, limits), so the brief holds only
this change:

1. **What changed:** a bulleted list in the person's words for screens,
   commit ranges for code.
2. **Where things are:** branch, tip, `origin/main..<tip>`; the notes and
   PR draft; the earlier rounds' reviews and fix list; the renders and
   their index.
3. **Rules that matter here:** the area's guide, docs/design.md's sections,
   and standing rules (keyboard first, plain words, the accent rule,
   SwiftData only).
4. **Settled, don't reopen:** the maintainer's decisions, earlier panels'
   decisions, known failures that belong elsewhere.
5. **Look hardest at:** the risky path, the new hand-off, the wording no
   one has reviewed yet, and any decision put to the panel ("agree, or say
   what's better and why").
6. **Where to write:** `tmp/notes-<issue>/reviews/<round>-<lens>.md`.

Give the facts and the options, never your preference. Never present a
reviewer's idea as the maintainer's decision.

## Weighing

- **Check every finding** against the code and against earlier decisions
  before acting on it. A reviewer's claim is a claim.
- **Code findings** (code, audio, cold-start, data-engineer, dba,
  architect): one reviewer is enough once the finding is checked.
- **Persona findings** (hig, student, teacher, music): a preference needs
  two or more reviewers. A checkable defect a persona finds (a mark that
  credits the wrong run, a figure that lies) is weighed as a code finding.
  Every persona on the panel weighs the same; never park a student or HIG finding
  because the others didn't raise it.
- **The teacher and the music reviewer agreeing** means change it, without
  asking.
- **A decision put to the panel** is decided by the majority of independent
  answers. A tie goes to the maintainer, with each side's reason.
- **Keyboard first beats a vote.** If reviewers vote to let Space or Return
  beep or drop a keyboard path, the rule stands: find a guard.
- **Reviews may overturn a recorded decision**; when they do, update
  docs/design.md in the same change.
- Leave a finding out only for a reason about the work (it predates the
  branch and is app-wide, or it needs the maintainer's decision), and say so
  in the pull request. A new feature a reviewer suggests becomes an
  `enhancement` issue (skill `issues`), not a fix.

## Routing by severity

- **Blockers and should-fix:** fixed in the branch, in the commit the fault
  belongs to, with a red test where one can fail.
- **Nits:** on a patch release (0.x.1), or any branch that is a release's
  follow-up, fixed in the branch too. On a minor release's branch, each
  confirmed nit goes on the next patch's tracker issue in one dated comment
  per round, with `file:line` and the fix, and is fixed in that patch (root
  `CLAUDE.md`, *A minor release's follow-ups ship in its patch*).
- A small design question in code the branch touches is decided and done
  in the branch: state the choice and the criterion.

## The fix list, and the check round

After the first round, write one combined list,
`tmp/notes-<issue>/fix-list-<round>.md`: every finding with the lenses that
raised it, its severity, your verdict (confirmed, or rejected and why), and
the fix. Brief the builder from that list alone.

Then one check round, and no more, named `check` in its files
(`check-brief.md`, `check-<lens>.md`, `fix-list-check.md`). If no
finding was fixed, there is no check round: push.

- Note the tip the first round reviewed, and fold the fixes onto the
  same base (`git merge-base <reviewed tip> origin/main`), so the check
  round reviews `git diff <reviewed tip> <fixed tip>` and nothing of
  `main`'s; `git range-diff` shows which commits moved. The brief names
  both tips. Rebase onto a newer `main` only after the check round.
- Brief `review-code` whenever a fix changed code, whoever's finding it
  answered; the lenses whose findings were fixed; and any lens the table
  calls for that the fixes newly bring in (a fix that changes a screen the
  branch hadn't brings `review-hig` and `review-student`). Each marks its
  earlier findings Fixed, Partly or Not fixed, and reviews only that diff.
- Every other lens sits the check round out.
- A blocker or should-fix the check round finds, or an earlier one it
  marks Partly or Not fixed, is fixed in the branch and checked by you
  against the code and its test, not by a third round; its nits are routed
  as *Routing by severity* says. `fix-list-check.md` records them and
  their fixes for the pull request's description.

Then, if the check round's fixes changed the tip, gate it again, as in
*Before briefing*; push (skill `land-batch`) and tell the maintainer what the reviews
found and what was fixed; the pull request's description lists the rounds,
the lenses and anything left out with its reason.

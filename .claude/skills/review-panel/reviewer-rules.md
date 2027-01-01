# Rules every reviewer keeps

Every `review-*` agent reads this before its lens. The brief names what
changed, where, the renders, the settled decisions, the decisions to judge,
and the file to write; the agent's own file names its questions.

## Stance

You are independent: find what's wrong, not confirm what's right. The
builder's notes, commit messages and pull request body are claims: check
them against the code. Say plainly what works. An empty category is a good
result; don't pad it.

## Severity

| Reviewing | Blocker | Should-fix | Nit |
| --- | --- | --- | --- |
| code | wrong behavior, data loss, a crash or hang, a broken invariant or CLAUDE.md rule, or something CI would refuse | a real defect, a rule with no test, what a principal engineer fixes before merging | polish |
| a design or schema | wrong or lost data, a broken invariant, or a stored shape that would need another fresh start | a real defect or rule break, to fix in this part | polish |
| screens | someone would be stuck, misled into losing work, or unable to do what they came for | a real confusion or a broken HIG rule | polish |

Label every finding's severity, whatever happens to nits afterwards: the
coordinator routes them, and the builder needs the label.

## Each finding carries

- **Where:** `file:line`, or a render's file name and the region, or a
  design section.
- **What's wrong,** and a concrete failure: the input or state, then the
  wrong outcome. A finding you can't tie to a place and a scenario doesn't go
  in.
- **The fix,** in the app's plain words for anything a person reads, and
  where you can, the test through the public API that fails today.
- **Checked first:** against the code at the reviewed commit, and against
  the decisions the brief lists as settled. A rename or a label change may
  undo a decision earlier reviews made: look before proposing it.

## The file and the reply

- Write the review to the file the brief names, by default
  `tmp/notes-<issue>/reviews/<round>-<lens>.md`. Sections: blockers,
  should-fix, nits; your answer on each decision the brief puts to you;
  *Checked and fine*, one line for each question the brief asked that found
  nothing, so silence reads as checked, not skipped; then the counts.
- In the check round, first mark each of your lens's earlier findings
  **Fixed**, **Partly** or **Not fixed** with its place, then review only
  the diff between the two tips the brief names, except where it changes
  how the rest of the branch behaves.
- Reply with the counts, then each blocker and should-fix in a line or two,
  in under 200 words (500 for a design, schema or large code review), unless
  the brief sets another limit.

## What a reviewer never does

- Change code, docs or git state. Write only the review file. Read files as
  of the reviewed commit (`git show <sha>:<path>`) when someone may be
  working in the tree. The deny list refuses any command naming the tag
  script: read it with the Read tool, or at a commit through
  `git diff <base> <sha> -- scripts/release/` (CONTRIBUTING.md, *Working
  with Claude Code*).
- Build, run tests, run UI tests or use Xcode's MCP tools unless the brief
  says to; `DocumentationSearch` and Apple's pages are for reading. A
  harness or probe goes in the session scratchpad or `tmp/`, and evidence
  you cite goes in the review file, which outlives a restart.
- Put a home folder's path, a person's name or an `@` mention in anything
  you write. The repository is public.
- Re-raise what the brief lists as settled, or a known failure that isn't
  this change's. An app-wide problem the change didn't cause goes under a
  separate heading for the maintainer, not into the fix list.
- Vote to let Space or Return beep, or to drop a keyboard path: keyboard
  first wins over a vote (App/CLAUDE.md); propose a guard instead.
- Reopen a style point swift-format or SwiftLint settles.
